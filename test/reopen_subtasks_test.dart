// A recurring checklist (recurring-checklists D1): a repeating task whose
// completed subtasks reopen when it moves to its next occurrence.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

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

  Future<Task> load(Repo repo, String id) async =>
      (await repo.tasks()).firstWhere((task) => task.id == id);

  Future<Task> checklist(Repo repo, {required bool reopen}) async {
    final series = await repo.createTask('Weekly review');
    await repo.setField('task', series.id, 'due', {'date': '2026-11-02'});
    await repo.setField('task', series.id, 'recurrence', 'every week');
    if (reopen) {
      await repo.setField('task', series.id, 'reopen_subtasks', true);
    }
    return series;
  }

  Future<Map<String, Map<String, Object?>>> rows(Repo repo) async => {
    for (final row in await repo.db.entities('task', includeDeleted: true))
      row['id'] as String: row,
  };

  test('a recurring checklist reopens completed subtasks except deleted ones and those with a rule', () async {
    final repo = await buildRepo();
    final series = await checklist(repo, reopen: true);

    final open = await repo.createSubtask(series, 'Empty the inbox');
    final done = await repo.createSubtask(series, 'Plan the week');
    final ownRule = await repo.createSubtask(series, 'Water the plants');
    final gone = await repo.createSubtask(series, 'Old step');
    final grandchild = await repo.createSubtask(open, 'Check mail');

    await repo.setField('task', done.id, 'completed_at', 1);
    await repo.setField('task', ownRule.id, 'recurrence', 'every 3 days');
    await repo.setField('task', ownRule.id, 'completed_at', 1);
    await repo.setField('task', gone.id, 'completed_at', 1);
    await repo.trash(gone);
    await repo.setField('task', grandchild.id, 'completed_at', 1);

    await repo.setCompleted(await load(repo, series.id), true);

    final after = await rows(repo);
    expect(after[series.id]!['completed_at'], isNull);
    expect(
      (after[series.id]!['due'] as Map)['date'],
      isNot('2026-11-02'),
      reason: 'the series rolled to its next occurrence',
    );
    expect(after[open.id]!['completed_at'], isNull);
    expect(after[done.id]!['completed_at'], isNull);
    expect(after[grandchild.id]!['completed_at'], isNull);
    expect(after[ownRule.id]!['completed_at'], isNotNull);
    expect(after[gone.id]!['deleted_at'], isNotNull);
    expect(after[gone.id]!['completed_at'], isNotNull);
  });

  test('without the option the subtasks stay completed', () async {
    final repo = await buildRepo();
    final series = await checklist(repo, reopen: false);
    final done = await repo.createSubtask(series, 'Plan the week');
    await repo.setField('task', done.id, 'completed_at', 1);

    await repo.setCompleted(await load(repo, series.id), true);

    final after = await rows(repo);
    expect(after[series.id]!['completed_at'], isNull);
    expect(after[done.id]!['completed_at'], isNotNull);
  });

  test('skipping an occurrence does not reopen subtasks', () async {
    final repo = await buildRepo();
    final series = await checklist(repo, reopen: true);
    final done = await repo.createSubtask(series, 'Plan the week');
    await repo.setField('task', done.id, 'completed_at', 1);

    await repo.deleteSeries(
      await load(repo, series.id),
      SeriesScope.occurrence,
    );

    final after = await rows(repo);
    expect(after[done.id]!['completed_at'], isNotNull);
  });
}
