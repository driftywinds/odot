import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/quick_add_app.dart';
import 'package:odot/src/ui/new_task_sheet.dart';

class _RecordingRepo extends Fake implements Repo {
  final saved = <String>[];

  @override
  Future<List<Project>> projects() async => [
    Project('p', {'name': 'Work'}),
  ];

  @override
  Future<Task> createTask(
    String title, {
    String? projectId,
    Map<String, Object?> extra = const {},
  }) async {
    saved.add('$projectId/$title');
    return Task('id', {'title': title, ...extra});
  }

  @override
  Future<List<Task>> tasks() async => [];
}

void main() {
  test('widget plus cannot route a launch to a finishing composer', () {
    const main = 'android/app/src/main';
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    final activity = manifest
        .split('android:name=".QuickAddActivity"')[1]
        .split('/>')
        .first;
    expect(activity, contains('android:launchMode="standard"'));
    expect(activity, contains('android:excludeFromRecents="true"'));
    final receiver = File(
      '$main/kotlin/com/dw/otda/widget/TasksWidgetReceiver.kt',
    ).readAsStringSync();
    final launch = receiver
        .split('Intent(context, QuickAddActivity::class.java)')[1]
        .split('return PendingIntent')
        .first;
    expect(launch, contains('Intent.FLAG_ACTIVITY_NEW_TASK'));
    expect(launch, contains('Intent.FLAG_ACTIVITY_MULTIPLE_TASK'));
    expect(launch, contains('QuickAddActivity.EXTRA_PROJECT'));
    expect(launch, contains('odot-widget://add/v2/'));
    final popup = File('$main/kotlin/com/dw/otda/QuickAddActivity.kt')
        .readAsStringSync();
    expect(popup, isNot(contains('moveTaskToBack')));
    expect(popup, contains('finishAndRemoveTask()'));
    expect(
      popup,
      contains('shouldDestroyEngineWithHost(): Boolean = !refreshing'),
    );
  });

  testWidgets('a failed replica open keeps the draft for a retry', (
    tester,
  ) async {
    final repo = _RecordingRepo();
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showWidgetComposer(
                context,
                projectId: null,
                openRepo: () async {
                  if (++attempts == 1) throw StateError('busy');
                  return repo;
                },
                release: () async {},
                refresh: (_) async {},
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Press Add to retry'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Keep draft');
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    expect(repo.saved, ['null/Keep draft']);
    expect(attempts, 2);
  });

  testWidgets(
    'Done removes the old field before release and a rapid plus accepts input while busy',
    (tester) async {
      final repo = _RecordingRepo();
      final refresh = Completer<void>();
      final opening = Completer<Repo>();
      final released = <int>[];
      final sessions = <Future<void>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  final tap = sessions.length;
                  sessions.add(
                    showWidgetComposer(
                      context,
                      projectId: tap == 0 ? null : 'p',
                      openRepo: () =>
                          tap == 0 ? Future.value(repo) : opening.future,
                      release: () async {
                        expect(
                          find.byType(NewTaskSheet, skipOffstage: false),
                          findsNothing,
                        );
                        released.add(tap);
                      },
                      refresh: (_) async {
                        if (tap == 0) await refresh.future;
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      final plus = find.byIcon(Icons.add);
      final field = find.byType(TextField).first;
      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'First');
      await tester.tap(find.byTooltip('Add task'));
      await tester.pump();
      await tester.pump();
      expect(released, [0]);
      expect(repo.saved, ['null/First']);

      await tester.tap(plus);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('First', skipOffstage: false), findsNothing);
      await tester.enterText(field, 'Second');
      refresh.complete();
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, 'Second');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(repo.saved, ['null/First']);
      await tester.tap(find.byTooltip('Date'), warnIfMissed: false);
      await tester.pump();
      expect(ModalRoute.of(tester.element(field))!.isCurrent, isTrue);
      opening.complete(repo);
      await tester.pumpAndSettle();
      await Future.wait(sessions);
      expect(repo.saved, ['null/First', 'p/Second']);
      expect(released, [0, 1]);
    },
  );
}
