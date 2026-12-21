import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/ui/home/speed_dial.dart';
import 'package:odot/src/ui/home/task_undo.dart';

void main() {
  Widget host({
    required bool open,
    required List<String> log,
    VoidCallback? toggle,
    Widget? navigation,
  }) => MaterialApp(
    theme: ThemeData(
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    ),
    home: Scaffold(
      bottomNavigationBar: navigation,
      floatingActionButton: SpeedDialFab(
        open: open,
        onToggle: toggle ?? () => log.add('toggle'),
        onNewTask: () => log.add('task'),
        onNewNote: () => log.add('note'),
        noteLabel: "Today's note",
        taskLabel: 'New task',
      ),
    ),
  );

  testWidgets('task Undo sits directly above navigation and remains tappable', (
    tester,
  ) async {
    final log = <String>[];
    const nav = Key('bottom navigation');
    await tester.pumpWidget(
      host(
        open: false,
        log: log,
        navigation: const SizedBox(key: nav, height: 72),
      ),
    );
    final messenger = tester.state<ScaffoldMessengerState>(
      find.byType(ScaffoldMessenger),
    );
    for (final message in [
      'Completed task',
      'Marked task not done',
      'Task moved to tomorrow',
    ]) {
      messenger.showSnackBar(taskUndoBar(message, () => log.add(message)));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(SnackBar));
      expect(bar.bottom, closeTo(tester.getTopLeft(find.byKey(nav)).dy, 1));
      expect(
        tester.getBottomRight(find.byIcon(Icons.add_rounded)).dy,
        lessThan(bar.top),
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(log.removeLast(), message);
      expect(find.byType(SnackBar), findsNothing);
    }
  });

  testWidgets('open fans out New note and New task', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(host(open: true, log: log));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Today's note"));
    await tester.tap(find.text('New task'));
    expect(log, ['note', 'task']);
  });

  testWidgets('keyboard traversal skips only the hidden actions', (
    tester,
  ) async {
    final log = <String>[];
    await tester.pumpWidget(host(open: false, log: log));

    Future<void> activateNext() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    await activateNext();
    expect(log, ['toggle']);

    await tester.pumpWidget(host(open: true, log: log));
    await tester.pumpAndSettle();
    await activateNext();
    await activateNext();
    expect(log, ['toggle', 'note', 'task']);
  });

  testWidgets('closed hides the actions from taps', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(host(open: false, log: log));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New task'), warnIfMissed: false);
    expect(log, isEmpty);
    await tester.tap(find.byIcon(Icons.add_rounded));
    expect(log, ['toggle']);
  });
}
