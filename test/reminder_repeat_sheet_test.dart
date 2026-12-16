// The repeat sheet's "Remind again" row: only for an explicit reminder, the
// upstream interval choices plus Off, and clearing when the reminder is Default.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/ui/repeat_sheet.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    required int? reminderMinutes,
    int? repeatMinutes,
    required void Function(RepeatSelection?) onResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                onResult(
                  await showRepeatSheet(
                    context,
                    today: '2026-11-24',
                    due: const {'date': '2026-11-24'},
                    recurrence: '',
                    reminderMinutes: reminderMinutes,
                    repeatMinutes: repeatMinutes,
                  ),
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
  }

  testWidgets('the row offers the upstream intervals and returns the choice', (
    tester,
  ) async {
    RepeatSelection? result;
    await open(
      tester,
      reminderMinutes: 30,
      repeatMinutes: 120,
      onResult: (value) => result = value,
    );
    expect(find.text('Remind again'), findsOneWidget);
    expect(find.text('Every 2 hours'), findsOneWidget);

    await tester.tap(find.text('Remind again'));
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Every 15 minutes'), findsOneWidget);
    expect(find.text('Every 30 minutes'), findsOneWidget);
    expect(find.text('Every hour'), findsOneWidget);
    expect(find.text('Every 4 hours'), findsOneWidget);

    await tester.tap(find.text('Every 15 minutes'));
    await tester.pumpAndSettle();
    expect(find.text('Every 15 minutes'), findsOneWidget);
    expect(find.text('Every 2 hours'), findsNothing);

    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(result?.reminderMinutes, 30);
    expect(result?.repeatMinutes, 15);
  });

  testWidgets('Default hides the row and clears an existing interval', (
    tester,
  ) async {
    RepeatSelection? result;
    await open(
      tester,
      reminderMinutes: 30,
      repeatMinutes: 60,
      onResult: (value) => result = value,
    );
    expect(find.text('Remind again'), findsOneWidget);
    expect(find.text('Every hour'), findsOneWidget);

    await tester.tap(find.text('Reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Default'));
    await tester.pumpAndSettle();
    expect(find.text('Remind again'), findsNothing);

    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(result?.reminderMinutes, isNull);
    expect(result?.repeatMinutes, isNull);
  });

  testWidgets('a stored interval outside the choices is kept as its own row', (
    tester,
  ) async {
    await open(
      tester,
      reminderMinutes: 30,
      repeatMinutes: 45,
      onResult: (_) {},
    );
    expect(find.text('Every 45 minutes'), findsOneWidget);
    await tester.tap(find.text('Remind again'));
    await tester.pumpAndSettle();
    expect(find.text('Every 45 minutes'), findsNWidgets(2));
  });
}
