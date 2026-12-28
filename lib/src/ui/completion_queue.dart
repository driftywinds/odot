import 'dart:async';

import '../data/models.dart';
import '../data/repo.dart';
import '../reminders/service.dart';
import '../util/log.dart';

/// Shared by the list and sheets for one replica. Only local writes must
/// finish in tap order. Widget and alarm updates have their own coalescing.
class CompletionQueue {
  CompletionQueue(this.save, this.refresh);

  static final _queues = Expando<CompletionQueue>();
  static CompletionQueue of(Repo repo) => _queues[repo] ??= CompletionQueue(
    (task, done) async {
      // Immediately rechecking a reopened occurrence must advance its
      // restored series, not just resurrect the old completion record. One that
      // is open on a day of its own is finished there; the series moved on.
      final series = task.seriesId;
      if (done &&
          series != null &&
          series.isNotEmpty &&
          (await repo.task(task.id))?.isDeleted != false) {
        final restored = await repo.task(series);
        if (restored != null) task = restored;
      }
      await repo.setCompleted(task, done);
    },
    () async {
      // AppState already schedules both on each local write. Only the
      // standalone sheet needs to request its own refresh.
      if (repo.db.onWrite == null) await refreshTaskSurfaces(repo);
    },
  );

  final Future<void> Function(Task, bool) save;
  final Future<void> Function() refresh;
  Future<void> _tail = Future.value();
  int _revision = 0;
  final _latest = <String, int>{};

  /// Capture before reading the replica. Ignore reads overtaken by another tap.
  int get revision => _revision;
  Future<void> get settled => _tail;

  Future<bool> change(Task task, bool done, void Function(Task) display) {
    final ticket = ++_revision;
    final key = task.seriesId ?? task.id;
    _latest[key] = ticket;
    display(
      Task(task.id, {
        ...task.raw,
        'completed_at': done ? DateTime.now().millisecondsSinceEpoch : null,
      }),
    );
    final result = _tail.then((_) async {
      try {
        await save(task, done);
        return _latest[key] == ticket;
      } finally {
        if (_latest[key] == ticket) _latest.remove(key);
        if (ticket == _revision) unawaited(_refresh());
      }
    });
    // One rejected write must not poison the next tap. The caller handles
    // the original error and reloads the authoritative local state.
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _refresh() async {
    try {
      await refresh();
    } on Object {
      odotLog('completion: widget or reminder refresh failed');
    }
  }
}
