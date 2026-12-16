import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/e2ee/fields.dart';
import 'package:odot/src/e2ee/scope.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'a note comment or attachment follows its note into a shared project',
    () async {
      final db = await OdotDb.open(path: inMemoryDatabasePath);
      await _seed(db);
      final scope = await E2eeScope.load(db);

      // A note in a shared project: its comments and files are shared too.
      expect(await scope.personal('note', 'n-shared'), isFalse);
      expect(await scope.personal('comment', 'c-note-shared'), isFalse);
      expect(await scope.personal('attachment', 'a-note-shared'), isFalse);

      // A note without a project stays personal, with everything on it.
      expect(await scope.personal('note', 'n-personal'), isTrue);
      expect(await scope.personal('comment', 'c-note-personal'), isTrue);

      // Task comments and time entries keep following the task.
      expect(await scope.personal('comment', 'c-task'), isFalse);
      expect(await scope.personal('time_entry', 'te-task'), isFalse);
      expect(await scope.personal('time_entry', 'te-orphan'), isTrue);

      // Orphans cannot prove a shared scope, so they stay personal.
      expect(await scope.personal('comment', 'c-orphan'), isTrue);
      expect(await scope.personal('attachment', 'a-orphan'), isTrue);

      await db.close();
    },
  );

  test('comment anchor is content; ids and the shelf stamp are not', () {
    expect(isContentField('comment', 'body'), isTrue);
    expect(isContentField('comment', 'anchor'), isTrue);
    expect(isContentField('comment', 'note_id'), isFalse);
    expect(isContentField('comment', 'resolved_at'), isFalse);
    expect(isContentField('note', 'shelved_at'), isFalse);
  });

  test('a project form follows its project', () async {
    final db = await OdotDb.open(path: inMemoryDatabasePath);
    await _seed(db);
    await db.putField('form', 'form-shared', 'project_id', 'p-shared', 1, 'a');
    await db.putField(
      'form',
      'form-personal',
      'project_id',
      'p-personal',
      1,
      'a',
    );
    await db.putField('form', 'form-orphan', 'name', 'Contact', 1, 'a');
    final scope = await E2eeScope.load(db);

    expect(await scope.personal('form', 'form-shared'), isFalse);
    expect(await scope.personal('form', 'form-personal'), isTrue);
    expect(await scope.personal('form', 'form-orphan'), isTrue);

    await db.close();
  });
}

Future<void> _seed(OdotDb db) async {
  // p-shared has two members; p-personal is not in the membership cache.
  await db.setMeta(
    'sync.memberships',
    jsonEncode([
      {
        'projectId': 'p-shared',
        'members': [
          {'userId': 'u1', 'role': 'owner'},
          {'userId': 'u2', 'role': 'editor'},
        ],
      },
    ]),
  );

  await db.putField('note', 'n-shared', 'project_id', 'p-shared', 1, 'a');
  await db.putField('note', 'n-personal', 'project_id', 'p-personal', 1, 'a');

  // v1.20 note comments carry note_id and an empty task_id.
  await db.putField('comment', 'c-note-shared', 'task_id', '', 1, 'a');
  await db.putField('comment', 'c-note-shared', 'note_id', 'n-shared', 1, 'a');
  await db.putField('comment', 'c-note-shared', 'body', 'A passage', 1, 'a');
  await db.putField(
    'comment',
    'c-note-personal',
    'note_id',
    'n-personal',
    1,
    'a',
  );
  await db.putField('comment', 'c-note-personal', 'body', 'Mine', 1, 'a');

  // A note attachment may omit task_id entirely.
  await db.putField(
    'attachment',
    'a-note-shared',
    'note_id',
    'n-shared',
    1,
    'a',
  );
  await db.putField(
    'attachment',
    'a-note-shared',
    'name',
    'voice.webm',
    1,
    'a',
  );
  await db.putField('attachment', 'a-orphan', 'name', 'orphan.bin', 1, 'a');

  // Task-scoped entities still follow the task's project.
  await db.putField('task', 't-shared', 'project_id', 'p-shared', 1, 'a');
  await db.putField('comment', 'c-task', 'task_id', 't-shared', 1, 'a');
  await db.putField('time_entry', 'te-task', 'task_id', 't-shared', 1, 'a');
  await db.putField('time_entry', 'te-orphan', 'note', 'no task', 1, 'a');
}
