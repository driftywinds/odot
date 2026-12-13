// The replica's entity read: concurrent first reads of one entity must not each
// append their result to the same cached list.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<OdotDb> openDb() async {
    final db = await OdotDb.open(path: inMemoryDatabasePath);
    addTearDown(db.close);
    return db;
  }

  test('concurrent first reads do not duplicate an entity', () async {
    final db = await openDb();
    await db.putFields('project', 'p1', {'name': 'Work'}, 1, 'dev');

    // Every reader sees an empty cache in the same microtask, as the app's
    // parallel `_load()` reads do.
    final results = await Future.wait([
      db.entities('project'),
      db.entities('project'),
      db.entities('project'),
      db.entities('project'),
    ]);

    for (final rows in results) {
      expect(rows, hasLength(1), reason: 'a concurrent read appended twice');
    }
    expect(await db.entities('project'), hasLength(1));
  });

  test('a read during a write does not double an entity', () async {
    final db = await openDb();
    await db.putFields('project', 'p1', {'name': 'Work'}, 1, 'dev');

    final readers = Future.wait([
      db.entities('project'),
      db.entities('project'),
    ]);
    await db.putFields('project', 'p2', {'name': 'Home'}, 2, 'dev');
    await readers;

    final rows = await db.entities('project');
    expect(rows.map((row) => row['id']).toSet(), hasLength(rows.length));
  });
}
