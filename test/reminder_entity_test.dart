import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/cookie_jar.dart';
import 'package:odot/src/data/clock.dart';
import 'package:odot/src/data/db.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/data/sync_engine.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'the repeat sheet stores a relative reminder as a synced reminder row',
    () async {
      final path = p.join(
        Directory.systemTemp.path,
        'otda_reminder_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final db = await OdotDb.open(path: path);
      final clock = await HybridClock.load(db);
      final repo = Repo(
        db: db,
        clock: clock,
        engine: SyncEngine(
          db: db,
          client: ApiClient(baseUrl: Uri.parse('http://x'), jar: CookieJar()),
          clock: clock,
        ),
      );
      final ts = await clock.next();
      await db.putField('task', 't', 'title', 'Call Sam', ts, 'device');

      expect(await repo.taskReminderOffset('t'), isNull);
      final task = (await repo.tasks()).single;
      await repo.setTaskReminderOffset(task, 30);

      expect(await repo.taskReminderOffset('t'), 30);
      final row = (await db.entities('reminder')).single;
      expect(row['kind'], 'relative');
      expect(
        row['offset_minutes'],
        -30,
        reason: 'OpenTodo counts negative minutes before the due time',
      );

      await repo.setTaskReminderOffset(task, 10);
      expect(await repo.taskReminderOffset('t'), 10);
      expect(
        await db.entities('reminder'),
        hasLength(1),
        reason: 'one reminder is updated, not duplicated',
      );

      await repo.setTaskReminderOffset(task, null);
      expect(await repo.taskReminderOffset('t'), isNull);
    },
  );

  test(
    'the repeat sheet stores repeat_minutes on the same reminder row',
    () async {
      final path = p.join(
        Directory.systemTemp.path,
        'otda_reminder_repeat_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final db = await OdotDb.open(path: path);
      addTearDown(db.close);
      final clock = await HybridClock.load(db);
      final repo = Repo(
        db: db,
        clock: clock,
        engine: SyncEngine(
          db: db,
          client: ApiClient(baseUrl: Uri.parse('http://x'), jar: CookieJar()),
          clock: clock,
        ),
      );
      final ts = await clock.next();
      await db.putField('task', 't', 'title', 'Call Sam', ts, 'device');
      final task = (await repo.tasks()).single;

      await repo.setTaskReminder(task, minutes: 30, repeatMinutes: 15);
      expect(await repo.taskReminderOffset('t'), 30);
      expect(await repo.taskReminderRepeat('t'), 15);
      var row = (await db.entities('reminder')).single;
      expect(row['repeat_minutes'], 15);

      await repo.setTaskReminder(task, minutes: 30, repeatMinutes: null);
      expect(await repo.taskReminderRepeat('t'), isNull);
      expect(
        await db.entities('reminder'),
        hasLength(1),
        reason: 'the reminder stays, only its repeat interval is cleared',
      );

      await repo.setTaskReminder(task, minutes: 20, repeatMinutes: 60);
      expect(await repo.taskReminderRepeat('t'), 60);
      expect(await repo.taskReminderOffset('t'), 20);
      row = (await db.entities('reminder')).single;
      expect(row['offset_minutes'], -20);

      await repo.setTaskReminder(task, minutes: null);
      expect(await repo.taskReminderOffset('t'), isNull);
      expect(await repo.taskReminderRepeat('t'), isNull);
    },
  );
}
