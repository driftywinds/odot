import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/ui/home/speed_dial.dart';

void main() {
  Widget host({
    required bool open,
    required List<String> log,
    VoidCallback? toggle,
  }) => MaterialApp(
    home: Scaffold(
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
