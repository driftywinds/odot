// Rescheduling a late repeat moves only that occurrence (OpenTodo #3650): the
// series keeps its dates, and the moved one is an open task of its own that is
// ticked, reopened, skipped and reminded about by itself.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/occurrences.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/series.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:odot/src/ui/completion_queue.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final now = DateTime.now();
  final today =
      '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  final late = addDays(today, -5);
  late OdotDb db;
  late Repo repo;

  setUp(() async {
    db = await OdotDb.open(path: inMemoryDatabasePath);
    final clock = await HybridClock.load(db);
    final engine = SyncEngine(
      db: db,
      client: ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:1'),
        jar: CookieJar(),
      ),
      clock: clock,
    );
    await engine.open();
    repo = Repo(db: db, clock: clock, engine: engine);
    // The queue asks for a widget refresh only when nothing else does.
    db.onWrite = () {};
  });
  tearDown(() => db.close());

  Future<Task> read(String id) async => (await repo.task(id))!;

  Future<Task> series(String rule, String due, [Map<String, Object?>? more]) =>
      repo.createTask(
        'Renew',
        extra: {
          'due': {'date': due, 'time': '10:00'},
          'recurrence': rule,
          ...?more,
        },
      );

  /// A yearly task five days late, its late occurrence moved to today.
  Future<(Task, Task, Reschedule)> moved([Map<String, Object?>? more]) async {
    final task = await series('every year', late, more);
    final result = await repo.reschedule(task, {
      'date': today,
      'time': '10:00',
    });
    return (task, await read(occurrenceIdOf(task.id, late)), result);
  }

  test('only the late occurrence moves', () async {
    final (task, record, result) = await moved({
      'deadline': addDays(late, 2),
      'assignee_id': 'me',
      'co_assignees': ['you'],
    });
    expect(result.movedAlone, isTrue);
    expect(record.dueDate, today);
    expect(record.occurrenceDate, late);
    expect(record.isCompleted, isFalse);
    expect(record.recurrence, isEmpty);
    expect(record.deadline, addDays(late, 2));
    expect(record.assignees, {'me', 'you'});
    final after = await read(task.id);
    expect(after.dueDate!.substring(5), late.substring(5));
    expect(after.dueDate!.compareTo(today), greaterThan(0));
    expect(after.deadline, addDays(after.dueDate!, 2));
  });

  test('its reminder goes with it, and undo takes both back', () async {
    final task = await series('every year', late);
    await repo.setTaskReminder(task, minutes: 30, repeatMinutes: 60);
    final result = await repo.reschedule(task, {
      'date': today,
      'time': '10:00',
    });
    final id = occurrenceIdOf(task.id, late);
    expect((await repo.reminderOffsets())[id], 30);
    expect((await repo.reminderRepeats())[id], 60);
    final copy = (await db.entities('reminder'))
        .singleWhere((row) => row['task_id'] == id);
    expect(
      copy['fire_at'],
      DateTime.parse('$today 09:30').millisecondsSinceEpoch,
    );

    await result.undo();
    expect((await read(id)).isDeleted, isTrue);
    expect((await repo.reminderOffsets()).containsKey(id), isFalse);
    expect((await read(task.id)).due, {'date': late, 'time': '10:00'});

    // The same row comes back when it is moved again.
    await repo.reschedule(await read(task.id), {'date': today});
    expect((await read(id)).isDeleted, isFalse);
  });

  test('ticking it leaves the series alone, and it can be reopened', () async {
    final (task, record, _) = await moved();
    final next = (await read(task.id)).dueDate;
    await CompletionQueue.of(repo).change(record, true, (_) {});
    expect((await read(record.id)).isCompleted, isTrue);
    expect((await read(task.id)).dueDate, next);
    expect((await read(task.id)).isCompleted, isFalse);

    await repo.setCompleted(await read(record.id), false);
    final open = await read(record.id);
    expect(open.isCompleted, isFalse);
    expect(open.isDeleted, isFalse);
    expect(open.dueDate, today);
    expect((await read(task.id)).dueDate, next);
  });

  test('deleting it skips it, or acts on the series', () async {
    final (task, record, _) = await moved();
    await repo.deleteSeries(record, SeriesScope.occurrence);
    expect((await read(record.id)).skipped, isTrue);
    expect((await read(task.id)).isCompleted, isFalse);

    final (other, open, _) = await moved();
    await repo.deleteSeries(open, SeriesScope.future);
    expect((await read(open.id)).recurrence, isEmpty);
    expect((await read(open.id)).skipped, isTrue);
    expect((await read(other.id)).isCompleted, isTrue);

    final (last, gone, _) = await moved();
    await repo.deleteSeries(gone, SeriesScope.all);
    expect((await read(gone.id)).isDeleted, isTrue);
    expect((await read(last.id)).isDeleted, isTrue);
  });

  test('a series that is not late moves as a whole', () async {
    final task = await series('every week', today, {
      'deadline': addDays(today, 1),
    });
    final result = await repo.reschedule(task, {'date': addDays(today, 2)});
    expect(result.movedAlone, isFalse);
    expect((await read(task.id)).dueDate, addDays(today, 2));
    expect((await read(task.id)).deadline, addDays(today, 3));
    await result.undo();
    expect((await read(task.id)).due, {'date': today, 'time': '10:00'});
    expect((await read(task.id)).deadline, addDays(today, 1));
  });

  test('so does one that repeats after completion', () async {
    final task = await series('every 3 days after completion', late);
    final result = await repo.reschedule(task, {'date': today});
    expect(result.movedAlone, isFalse);
    expect((await read(task.id)).dueDate, today);
  });

  test('the last occurrence moves the series, as nothing follows it', () async {
    final task = await series('every day until $late', late);
    final result = await repo.reschedule(task, {'date': today});
    expect(result.movedAlone, isFalse);
    expect((await read(task.id)).dueDate, today);
  });

  test('a series refuses a date it already used', () async {
    final task = await series('every day', today);
    await repo.setCompleted(task, true);
    final result = await repo.reschedule(await read(task.id), {'date': today});
    expect(result.isRefused, isTrue);
    expect((await read(task.id)).dueDate, addDays(today, 1));
  });

  test('the calendar shows a moved occurrence only on its new day', () {
    final rows = occurrencesBetween(
      [
        Task('s', {
          'due': {'date': '2026-11-01'},
          'recurrence': 'every day',
        }),
        Task('r', {
          'due': {'date': '2026-11-03'},
          'series_id': 's',
          'occurrence_date': '2026-11-02',
        }),
      ],
      '2026-11-01',
      '2026-11-03',
    );
    expect(rows.map((r) => '${r.$1} ${r.$2.id}').toSet(), {
      '2026-11-01 s',
      '2026-11-03 s',
      '2026-11-03 r',
    });
  });

  test('a finished task keeps only the time blocks that had started', () async {
    final past = {'date': late, 'time': '09:00', 'minutes': 30};
    final ahead = {'date': addDays(today, 3), 'time': '09:00', 'minutes': 30};
    final task = await repo.createTask(
      'Report',
      extra: {
        'time_blocks': [past, ahead],
      },
    );
    await repo.setCompleted(task, true);
    expect((await read(task.id)).raw['time_blocks'], [past]);
  });
}
