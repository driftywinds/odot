import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/ui/completion_queue.dart';
import 'package:odot/src/ui/widgets.dart';

void main() {
  test('closing a sheet waits for the last write but not the widget', () async {
    final storage = Completer<void>();
    final widget = Completer<void>();
    final queue = CompletionQueue(
      (_, _) => storage.future,
      () => widget.future,
    );
    final write = queue.change(Task('id', {}), true, (_) {});
    var closed = false;
    final close = queue.settled.then((_) => closed = true);
    await Future<void>.delayed(Duration.zero);
    expect(closed, isFalse);
    storage.complete();
    await write;
    await close;
    expect(closed, isTrue);
    expect(widget.isCompleted, isFalse);
    widget.complete();
  });

  testWidgets(
    'check and reopen render before storage and widget refresh finish',
    (tester) async {
      final save = Completer<void>();
      final refresh = Completer<void>();
      final writes = <bool>[];
      final queue = CompletionQueue((task, done) async {
        writes.add(done);
        await save.future;
      }, () => refresh.future);
      final original = Task('id', {'title': 'Report', 'priority': 2});
      var row = original;
      final results = <Future<bool>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => TaskCheck(
              done: row.isCompleted,
              priority: row.priority,
              onChanged: () {
                results.add(
                  queue.change(
                    row,
                    !row.isCompleted,
                    (next) => update(() => row = next),
                  ),
                );
              },
            ),
          ),
        ),
      );
      final check = find.byType(TaskCheck);
      final oldRead = queue.revision;
      await tester.tap(check);
      await tester.pump();
      expect(tester.widget<TaskCheck>(check).done, isTrue);
      expect(row.title, original.title);
      expect(original.isCompleted, isFalse);
      expect(queue.revision, isNot(oldRead));
      await tester.tap(check);
      await tester.pump();
      expect(tester.widget<TaskCheck>(check).done, isFalse);
      expect(writes, [true]);
      save.complete();
      await tester.pump();
      expect(await Future.wait(results), [false, true]);
      expect(writes, [true, false]);
      await tester.tap(check);
      await tester.pump();
      expect(writes, [true, false, true]);
      expect(refresh.isCompleted, isFalse);
      refresh.complete();
      await tester.pumpAndSettle();
    },
  );

  test(
    'a failed write reaches the caller without blocking a queued undo',
    () async {
      final writes = <bool>[];
      final queue = CompletionQueue((task, done) async {
        writes.add(done);
        if (done) throw StateError('storage');
      }, () async {});
      var row = Task('id', {});
      final failed = queue.change(row, true, (next) => row = next);
      final undo = queue.change(row, false, (next) => row = next);
      await expectLater(failed, throwsStateError);
      expect(await undo, isTrue);
      await queue.settled;
      expect(row.isCompleted, isFalse);
      expect(writes, [true, false]);
    },
  );

  test('separate rows keep their own result and share one refresh', () async {
    var refreshes = 0;
    final queue = CompletionQueue((task, done) async {}, () async {
      refreshes++;
      throw StateError('widget');
    });
    final results = await Future.wait([
      for (final id in ['a', 'b']) queue.change(Task(id, {}), true, (_) {}),
    ]);
    expect(results, [true, true]);
    expect(refreshes, 1);
  });
}
