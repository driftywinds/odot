// The repeat sheet's "Reopen subtasks when it repeats" row: only on request
// (the task sheet), shown only while a rule is set, and returned on save.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/ui/repeat_sheet.dart';

void main() {
  testWidgets('the row is shown on request, toggles, and returns the value', (
    tester,
  ) async {
    RepeatSelection? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showRepeatSheet(
                  context,
                  today: '2026-11-24',
                  due: const {'date': '2026-11-24'},
                  recurrence: 'every week',
                  reminderMinutes: null,
                  reopenSubtasks: true,
                  showReopenSubtasks: true,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Reopen subtasks when it repeats'), findsOneWidget);
    expect(find.text('On'), findsOneWidget);

    await tester.tap(find.text('Reopen subtasks when it repeats'));
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);

    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(result?.reopenSubtasks, isFalse);
  });

  testWidgets('the composer does not show the row and returns the default', (
    tester,
  ) async {
    RepeatSelection? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showRepeatSheet(
                  context,
                  today: '2026-11-24',
                  due: const {'date': '2026-11-24'},
                  recurrence: 'every week',
                  reminderMinutes: null,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Reopen subtasks when it repeats'), findsNothing);

    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(result?.reopenSubtasks, isFalse);
  });
}
