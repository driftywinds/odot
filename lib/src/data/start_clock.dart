/// The clock a timed start is read against (OpenTodo v1.21.1 start-time D2).
///
/// A task with a start date and a start time is deferred on its start day until
/// that wall time. The clock is one value, `YYYY-MM-DDTHH:MM` in the device's
/// local time, that moves only in [advanceStartClock]: lists worked out from the
/// rows a write changed then see the same answer for a row before and after it.
/// When the clock passes a timed start, the caller works the lists out again in
/// full.
library;

String _pad2(int n) => n.toString().padLeft(2, '0');

/// A local wall minute `YYYY-MM-DDTHH:MM`.
String wallMinute([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${_pad2(d.month)}-'
      '${_pad2(d.day)}T${_pad2(d.hour)}:${_pad2(d.minute)}';
}

String _clock = wallMinute();

/// The clock timed starts are read against (`views.dart`'s rules read it).
String get startClock => _clock;

/// A task's timed start as `YYYY-MM-DDTHH:MM`, or null without a start date and
/// time.
String? startMoment(Map<String, Object?> task) {
  final start = task['start']?.toString() ?? '';
  if (start.isEmpty || start == 'someday') return null;
  final time = task['start_time']?.toString() ?? '';
  if (time.isEmpty) return null;
  return '${start}T$time';
}

/// Moves the clock to [now] and says whether it passed a timed start of [tasks]
/// (one after the old clock, at or before the new one): only then do the lists
/// change.
bool advanceStartClock(Iterable<Map<String, Object?>> tasks, [DateTime? now]) {
  final was = _clock;
  final next = wallMinute(now);
  if (next == was) return false;
  _clock = next;
  final forward = was.compareTo(next) <= 0;
  final lo = forward ? was : next;
  final hi = forward ? next : was;
  for (final task in tasks) {
    final at = startMoment(task);
    if (at != null && at.compareTo(lo) > 0 && at.compareTo(hi) <= 0) {
      return true;
    }
  }
  return false;
}
