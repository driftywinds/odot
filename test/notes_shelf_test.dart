import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'the Notes list hides shelved notes but still opens one by id',
    () async {
      final db = await OdotDb.open(path: inMemoryDatabasePath);
      final clock = await HybridClock.load(db);
      final engine = SyncEngine(
        db: db,
        client: ApiClient(
          baseUrl: Uri.parse('https://test.invalid'),
          jar: CookieJar(),
        ),
        clock: clock,
      );
      await engine.open();
      final repo = Repo(db: db, clock: clock, engine: engine);

      await db.putField('note', 'n-live', 'title', 'On the page', 1, 'a');
      await db.putField('note', 'n-live', 'deleted_at', null, 1, 'a');

      await db.putField('note', 'n-shelved', 'title', 'Shelved', 2, 'a');
      await db.putField('note', 'n-shelved', 'deleted_at', null, 2, 'a');
      await db.putField('note', 'n-shelved', 'shelved_at', 1234, 2, 'a');

      await db.putField('note', 'n-trash', 'title', 'Trashed', 3, 'a');
      await db.putField('note', 'n-trash', 'deleted_at', 1234, 3, 'a');

      expect((await repo.notes()).map((n) => n.id), ['n-live']);
      // Upstream search still finds a shelved note; opening it is not an error.
      expect((await repo.note('n-shelved'))?.title, 'Shelved');
      expect(await repo.note('n-trash'), isNull);

      await db.close();
    },
  );
}
