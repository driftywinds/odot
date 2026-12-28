/// Subtasks follow their parent in Anytime, ported from `heldBack.ts` (OpenTodo
/// 1.31): one leaves while an open task above it is parked in Someday, starts
/// later, is planned for a time sector that has not begun, or is blocked. Pinned
/// by `test/fixtures/held_back.vectors.json`.
library;

import '../quickadd/sectors.dart';
import 'models.dart';
import 'views.dart';

/// Reads one snapshot of the tasks, so a list builds it once.
class HeldBack {
  HeldBack(Iterable<Task> tasks)
    : _byId = {for (final task in tasks) task.id: task};

  final Map<String, Task> _byId;

  /// Whether an open task above [task] is not available on [today].
  bool holds(Task task, String today) {
    final seen = <String>{};
    var id = task.parentId ?? '';
    while (id.isNotEmpty && seen.add(id)) {
      final above = _byId[id];
      if (above == null) return false;
      if (_isOpen(above) &&
          (_unavailable(above.raw, today) || isBlocked(above)))
        return true;
      id = above.parentId ?? '';
    }
    return false;
  }

  static bool _isOpen(Task task) => !task.isCompleted && !task.isDeleted;

  static bool _unavailable(Map<String, Object?> above, String today) {
    final begins = start(above);
    if (begins == 'someday' || begins.compareTo(today) > 0) return true;
    final period = parseSector(sector(above));
    return period != null && periodStart(period).compareTo(today) > 0;
  }

  /// Whether [task] waits for an open task.
  ///
  /// shortcut: two devices can briefly make tasks wait for each other. The web
  /// drops the newest link of such a loop; the clocks are not on the row here, so
  /// no link inside a loop blocks.
  bool isBlocked(Task task) => _blockers(task).any((id) {
    final blocker = _byId[id];
    return blocker != null && _isOpen(blocker) && !_reaches(id, task.id);
  });

  static Iterable<String> _blockers(Task? task) {
    final ids = task?.raw['blocked_by'];
    return ids is List ? ids.map((id) => id.toString()) : const [];
  }

  bool _reaches(String from, String to) {
    final seen = <String>{};
    final stack = [from];
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      if (id == to) return true;
      if (seen.add(id)) stack.addAll(_blockers(_byId[id]));
    }
    return false;
  }
}
