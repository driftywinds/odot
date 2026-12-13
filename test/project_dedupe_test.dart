// One project per workspace and name: the duplicate rows that appeared in the
// composer's picker and in the workspaces list.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Project project(
  String id, {
  String name = 'Work',
  String? workspace,
  int created = 0,
  bool deleted = false,
}) => Project(id, {
  'id': id,
  'name': name,
  'workspace_id': ?workspace,
  'created_at': created,
  if (deleted) 'deleted_at': 1,
});

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Repo> buildRepo() async {
    final db = await OdotDb.open(path: inMemoryDatabasePath);
    // sqflite keeps one instance per path, and `:memory:` is a path: close it so
    // the next test starts from an empty replica instead of this one's projects.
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

  group('onePerName', () {
    test('collapses two rows with the same name and workspace', () {
      final one = Repo.onePerName([
        project('a', created: 10),
        project('b', created: 20),
      ]);
      expect(one.map((p) => p.id), ['a']);
    });

    test('keeps the same name in a different workspace', () {
      final one = Repo.onePerName([
        project('a'),
        project('b', workspace: 'ws2'),
      ]);
      expect(one.map((p) => p.id), ['a', 'b']);
    });

    test('folds case and surrounding space', () {
      final one = Repo.onePerName([
        project('a', name: 'Work'),
        project('b', name: '  work '),
      ]);
      expect(one, hasLength(1));
    });

    test('a live row wins over a tombstone of the same name', () {
      final one = Repo.onePerName([
        project('dead', created: 1, deleted: true),
        project('live', created: 9),
      ]);
      expect(one.single.id, 'live');
    });
  });

  group('the replica', () {
    test('creating the same name twice returns the first project', () async {
      final repo = await buildRepo();
      final first = await repo.createProject('Work');
      final second = await repo.createProject('  work ');

      expect(second.id, first.id);
      expect(await repo.projects(), hasLength(1));
    });

    test('the same name in another workspace is a separate project', () async {
      final repo = await buildRepo();
      final first = await repo.createProject('Work');
      final second = await repo.createProject('Work', workspaceId: 'ws2');

      expect(second.id, isNot(first.id));
      expect(await repo.projects(), hasLength(2));
    });

    test('a duplicate row from elsewhere is hidden by the read', () async {
      final repo = await buildRepo();
      await repo.createProject('Work');
      // A copy under a second id, as the picker used to show.
      await repo.db.putFields(
        'project',
        'intruder',
        {'name': 'Work', 'created_at': 999},
        999,
        'other-device',
      );

      expect(
        (await repo.allProjects()).where((p) => p.name == 'Work'),
        hasLength(1),
      );
    });

    test('the diagnostics dump still lists both rows', () async {
      final repo = await buildRepo();
      await repo.createProject('Work');
      await repo.db.putFields(
        'project',
        'intruder',
        {'name': 'Work', 'created_at': 999},
        999,
        'other-device',
      );

      final dump = await repo.debugProjectRows();
      expect(dump, contains('rows: 2'));
      expect(dump, contains('distinct names: 1'));
      expect(dump, contains('id=intruder'));
      expect(dump, contains('pending ops:'));
    });
  });
}
