import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/reminders/planner.dart';
import 'package:odot/src/reminders/service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  test(
    'only an explicit off switches away from the existing Android channel',
    () {
      expect(ReminderService.soundEnabled(const {}), isTrue);
      for (final value in [null, 'on', '', 'unknown', false]) {
        expect(ReminderService.soundEnabled({'reminder_sound': value}), isTrue);
      }
      final sound = ReminderService.soundEnabled({'reminder_sound': 'off'});
      expect(sound, isFalse);
      final quiet = ReminderService.reminderDetails(sound: sound).android!;
      final normal = ReminderService.reminderDetails(sound: true).android!;
      expect(normal.channelId, 'reminders');
      expect(normal.playSound, isTrue);
      expect(quiet.channelId, isNot(normal.channelId));
      expect(quiet.playSound, isFalse);
      expect(quiet.enableVibration, normal.enableVibration);
      expect(quiet.actions!.map((a) => a.id), normal.actions!.map((a) => a.id));
    },
  );

  test('the same alarm is rescheduled when sound changes', () {
    final item = PlannedReminder(
      id: 17,
      taskId: 't',
      day: '2026-12-21',
      at: tz.TZDateTime.utc(2026, 12, 21, 9),
      title: 'Test',
      body: 'Today',
    );
    expect(
      ReminderService.scheduleSignature(item, sound: true),
      isNot(ReminderService.scheduleSignature(item, sound: false)),
    );
  });
}
