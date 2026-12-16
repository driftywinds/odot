// Start time (OpenTodo v1.21.1, start-time): the quick-add "start" keyword,
// the wall-minute deferral into Today, and start_time staying honest when the
// date is cleared or parked.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/start_clock.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:odot/src/data/views.dart';
import 'package:odot/src/quickadd/quickadd.dart';
import 'package:odot/src/quickadd_bridge.dart';
import 'package:odot/src/ui/new_task_sheet.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  tearDown(() => advanceStartClock(const [], DateTime.now()));

  Future<Repo> buildRepo() async {
    final db = await OdotDb.open(path: inMemoryDatabasePath);
    addTearDown(db.close);
    final clock = await HybridClock.load(db);
    final client = ApiClient(
      baseUrl: Uri.parse('http://127.0.0.1:1'),
      jar: CookieJar(),
    );
    final engine = SyncEngine(db: db, client: client, clock: clock);
    await engine.open();
    return Repo(db: db, clock: clock, engine: engine);
  }

  Map<String, Object?> task(Map<String, Object?> fields) => {
    'completed_at': null,
    ...fields,
  };

  test('a start time defers a task on its start day until that minute', () {
    advanceStartClock(const [], DateTime(2026, 10, 21, 8, 30));
    final t = task({'start': '2026-10-21', 'start_time': '09:00'});
    expect(isDeferred(t, '2026-10-21'), isTrue);
    expect(isStarted(t, '2026-10-21'), isFalse);
    expect(inToday(t, '2026-10-21'), isFalse);

    // The clock crossing 09:00 is the moment the lists change.
    expect(advanceStartClock([t], DateTime(2026, 10, 21, 9, 0)), isTrue);
    expect(isDeferred(t, '2026-10-21'), isFalse);
    expect(isStarted(t, '2026-10-21'), isTrue);
    expect(inToday(t, '2026-10-21'), isTrue);
    expect(advanceStartClock([t], DateTime(2026, 10, 21, 9, 1)), isFalse);

    // A future date defers regardless of its time; a past day has come; a
    // Someday task is parked; a start without a time behaves as before.
    expect(
      isDeferred(
        task({'start': '2026-10-22', 'start_time': '00:00'}),
        '2026-10-21',
      ),
      isTrue,
    );
    expect(
      isStarted(
        task({'start': '2026-10-20', 'start_time': '23:59'}),
        '2026-10-21',
      ),
      isTrue,
    );
    expect(
      inToday(task({'start': 'someday', 'start_time': '09:00'}), '2026-10-21'),
      isFalse,
    );
    expect(isStarted(task({'start': '2026-10-21'}), '2026-10-21'), isTrue);
  });

  test(
    'setStart keeps the time on a date move and clears it on clear/Someday',
    () async {
      final repo = await buildRepo();
      final created = await repo.createTask('Report');
      Future<Map<String, Object?>> row() async =>
          (await repo.db.entity('task', created.id))!;

      await repo.setField('task', created.id, 'start', '2026-12-01');
      await repo.setField('task', created.id, 'start_time', '09:00');

      await repo.setStart(created, '2026-12-02');
      expect((await row())['start'], '2026-12-02');
      expect((await row())['start_time'], '09:00');

      await repo.setStart(created, 'someday');
      expect((await row())['start'], 'someday');
      expect((await row())['start_time'], isNull);

      await repo.setStart(created, '2026-12-05');
      await repo.setField('task', created.id, 'start_time', '10:30');
      await repo.setStart(created, null);
      expect((await row())['start'], isNull);
      expect((await row())['start_time'], isNull);
    },
  );

  test(
    'quick add reads start <date> [time] into the fields, chip and composer',
    () {
      final parsed = parseQuickAdd(
        'Write report start friday 9am',
        today: '2026-10-14',
        now: '10:00',
      );
      expect(parsed.title, 'Write report');
      expect(parsed.fields['start'], '2026-10-16');
      expect(parsed.fields['start_time'], '09:00');

      final chip = parsed.chips.firstWhere((c) => c.kind == 'start');
      expect(chipLabel(chip), 'Starts 2026-10-16 09:00');

      // The composer keeps what the line set, in the shape createTask takes.
      final fields = composeTaskFields(
        parsed: ParsedLine(title: parsed.title, fields: parsed.fields),
        priority: 4,
      );
      expect(fields['start'], '2026-10-16');
      expect(fields['start_time'], '09:00');
    },
  );
}
