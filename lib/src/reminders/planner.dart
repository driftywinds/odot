import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../data/occurrences.dart';
import '../data/series.dart' show repeatsAfterCompletion;
import '../i18n/catalog.dart' as l10n;

/// One reminder the OS should hold: a single occurrence of a task.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.taskId,
    required this.day,
    required this.at,
    required this.title,
    required this.body,
    this.payloadDay,
  });

  /// Stable across re-plans: the same occurrence replaces the same alarm.
  final int id;
  final String taskId;
  final String day;
  final tz.TZDateTime at;
  final String title;
  final String body;

  /// The occurrence day actions use, when it differs from the day this fire
  /// lands on (a repeating reminder crossing midnight belongs to its occurrence).
  final String? payloadDay;

  String get payload => '$taskId|${payloadDay ?? day}';
}

/// The reminder time for a task that has a date but no time.
const defaultReminderTime = '09:00';

/// 31-bit stable id of an occurrence (the blueprint's `hash31(taskId + day)`).
int reminderId(String taskId, String day) {
  var hash = 0;
  for (final unit in '$taskId|$day'.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}

/// The reminders to arm: every open occurrence in [window] that still lies ahead.
///
/// Pure: no plugin, no clock, no repository. A task with the date but no time uses
/// [defaultTime], and the wall-clock time is built in [zone] so a 9:00 reminder
/// stays 9:00 across a daylight-saving change.
///
/// A relative reminder with `repeat_minutes` (15..1440) fires again every that
/// many minutes after its current occurrence's reminder time while the task is
/// open (repeating-reminders D2). Odot has no server push, so the chain is
/// armed ahead within [window] and bounded by [maxCount]; occurrence reminders
/// are placed first and repeat fires fill what is left.
List<PlannedReminder> planReminders(
  Iterable<Task> tasks, {
  required DateTime now,
  required tz.Location zone,
  Duration window = const Duration(days: 14),
  int maxCount = 400,
  String defaultTime = defaultReminderTime,
  Map<String, String> projectNames = const {},
  Map<String, tz.TZDateTime> snoozedUntil = const {},
  Map<String, int> offsets = const {},
  Map<String, int> repeats = const {},
}) {
  final today = _iso(now);
  final to = _iso(now.add(window));
  // A snooze can outlive the day it was set on: "10 min" at 23:55 fires at 00:05, when the
  // occurrence's own day is already yesterday. Look back as far as the oldest snoozed day, or that
  // reminder is silently dropped and never fires.
  var from = today;
  final snoozedDays = <String>{};
  for (final entry in snoozedUntil.entries) {
    if (!entry.value.isAfter(now)) continue;
    final day = entry.key.substring(entry.key.lastIndexOf('|') + 1);
    snoozedDays.add(day);
    if (day.compareTo(from) < 0) from = day;
  }
  // A date a finished (done or skipped) record stands for is not coming up any more. Without this a
  // completed occurrence other than the series' current one was still armed.
  final finished = <String>{
    for (final task in tasks)
      if (!task.isDeleted && task.isCompleted && task.raw['series_id'] != null)
        '${task.raw['series_id']}|${task.raw['occurrence_date']}',
  };
  final candidates = tasks
      .where(
        (task) =>
            !task.isDeleted &&
            !task.isCompleted &&
            task.raw['series_id'] ==
                null && // a finished occurrence is history, not a reminder
            task.dueDate != null,
      )
      .toList();

  // Except where a completion-relative series still stands: that one is open.
  finished.removeAll([
    for (final task in candidates)
      if (repeatsAfterCompletion(task)) '${task.id}|${task.dueDate}',
  ]);

  final bases = <PlannedReminder>[];
  // The occurrence reminders of each task, so a repeat fire never doubles one.
  final baseTimesByTask = <String, Set<int>>{};
  for (final (day, task) in occurrencesBetween(candidates, from, to)) {
    final time = task.dueTime ?? defaultTime;
    final parts = time.split(':');
    final hour = int.tryParse(parts.first) ?? 9;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final date = DateTime.parse(day);
    // Days before today are only here for their snooze; an unsnoozed one is history.
    if (day.compareTo(today) < 0 && !snoozedDays.contains(day)) continue;

    if (finished.contains('${task.id}|$day')) continue;

    final snoozeKey = '${task.id}|$day';
    final base = tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
    final at =
        snoozedUntil[snoozeKey] ??
        base.subtract(Duration(minutes: offsets[task.id] ?? 0));
    baseTimesByTask
        .putIfAbsent(task.id, () => <int>{})
        .add(at.millisecondsSinceEpoch);
    if (!at.isAfter(now)) continue;

    bases.add(
      PlannedReminder(
        id: reminderId(task.id, day),
        taskId: task.id,
        day: day,
        at: at,
        title: task.title.isEmpty ? 'Task' : task.title,
        body: _body(task, day, today, time, projectNames),
      ),
    );
  }
  bases.sort((a, b) => a.at.compareTo(b.at));
  final planned = bases.take(maxCount).toList();
  final remaining = maxCount - planned.length;
  if (remaining > 0 && repeats.isNotEmpty) {
    final extras = <PlannedReminder>[];
    final windowEnd = now.add(window).millisecondsSinceEpoch;
    for (final task in candidates) {
      final every = repeats[task.id];
      if (every == null || every < 15 || every > 1440) continue;
      final anchorDay = task.dueDate;
      if (anchorDay == null) continue;
      final time = task.dueTime ?? defaultTime;
      final parts = time.split(':');
      final hour = int.tryParse(parts.first) ?? 9;
      final minute = parts.length > 1 ? int.tryParse(parts.last) ?? 0 : 0;
      final date = DateTime.tryParse(anchorDay);
      if (date == null) continue;
      // The current occurrence's reminder; its snooze wins over its due time.
      var anchorAt =
          snoozedUntil['${task.id}|$anchorDay'] ??
          tz.TZDateTime(
            zone,
            date.year,
            date.month,
            date.day,
            hour,
            minute,
          ).subtract(Duration(minutes: offsets[task.id] ?? 0));
      if (finished.contains('${task.id}|$anchorDay')) {
        // That occurrence is done; the next remaining occurrence's reminder
        // starts the chain instead.
        PlannedReminder? first;
        for (final base in bases) {
          if (base.taskId == task.id) {
            first = base;
            break;
          }
        }
        if (first == null) continue;
        anchorAt = first.at;
      }
      final step = every * 60000;
      final fromMs = anchorAt.millisecondsSinceEpoch;
      final ahead = now.millisecondsSinceEpoch - fromMs;
      var slot = fromMs + ((ahead <= 0 ? 0 : ahead ~/ step) + 1) * step;
      if (slot <= fromMs) slot = fromMs + step;
      final times = baseTimesByTask[task.id] ?? const <int>{};
      final title = task.title.isEmpty ? 'Task' : task.title;
      var emitted = 0;
      while (slot < windowEnd && emitted < maxCount) {
        if (!times.contains(slot)) {
          final at = tz.TZDateTime.from(
            DateTime.fromMillisecondsSinceEpoch(slot, isUtc: true),
            zone,
          );
          extras.add(
            PlannedReminder(
              id: reminderId(task.id, '$anchorDay@$slot'),
              taskId: task.id,
              day: _iso(at),
              payloadDay: anchorDay,
              at: at,
              title: title,
              body: _body(task, _iso(at), today, _clockOf(at), projectNames),
            ),
          );
          emitted++;
        }
        slot += step;
      }
    }
    extras.sort((a, b) => a.at.compareTo(b.at));
    planned.addAll(extras.take(remaining));
    planned.sort((a, b) => a.at.compareTo(b.at));
  }
  return planned;
}

String _clockOf(tz.TZDateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// `Project · Today 9:00` — the project when there is one, then the day and time.
String _body(
  Task task,
  String day,
  String today,
  String time,
  Map<String, String> projectNames,
) {
  final project = projectNames[task.projectId ?? ''];
  final when = day == today ? l10n.t('Today') : _shortDay(day);
  final clock = time;
  return [
    if (project != null && project.isNotEmpty) project,
    '$when $clock',
  ].join(' · ');
}

String _shortDay(String day) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final date = DateTime.tryParse(day);
  if (date == null) return day;
  return '${date.day} ${months[date.month - 1]}';
}

String _iso(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
