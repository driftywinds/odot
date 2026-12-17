// The replica's entity read: concurrent first reads of one entity must not each
// append their result to the same cached list.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/db.dart';
import 'package:path/path.dart' as p;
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

  test('a write through another replica instance reaches a warm cache', () async {
    final dir = await Directory.systemTemp.createTemp('odot_replica_cache_');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'replica.db');
    final app = await OdotDb.open(path: path);
    addTearDown(app.close);
    final widget = await OdotDb.open(path: path);
    addTearDown(widget.close);
    await app.putFields('project', 'p1', {'name': 'Work'}, 1, 'dev');
    // Warm the app's cache. The widget popup runs in another Flutter engine and
    // writes through its own OdotDb object, so the app is never told directly.
    expect(await app.entities('task'), isEmpty);

    await widget.putFields(
      'task',
      't1',
      {'title': 'Added on the widget'},
      2,
      'dev',
    );

    final rows = await app.entities('task');
    expect(rows.map((row) => row['id']), contains('t1'));
  });
}
