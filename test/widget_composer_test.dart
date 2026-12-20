import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/repo.dart';
import 'package:odot/src/ui/new_task_sheet.dart';

class _EmptyRepo extends Fake implements Repo {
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
  });

  testWidgets(
    'a second composer starts blank while the first is still mounted',
    (tester) async {
      final repo = _EmptyRepo();
      Widget composer(String id) => MaterialApp(
        key: ValueKey(id),
        home: Scaffold(
          body: NewTaskSheet(
            repo: repo,
            projects: [
              Project(id, {'name': id}),
            ],
            initialProjectId: id,
          ),
        ),
      );
      final first = composer('Work');
      await tester.pumpWidget(
        Stack(alignment: Alignment.topLeft, children: [first]),
      );
      await tester.enterText(find.byType(TextField).first, 'Old task tomorrow');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(
        Stack(
          alignment: Alignment.topLeft,
          children: [first, composer('Home')],
        ),
      );
      await tester.pump();
      final field = find
          .descendant(
            of: find.byKey(const ValueKey('Home')),
            matching: find.byType(TextField),
          )
          .first;
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Old task tomorrow'), findsOneWidget);
    },
  );
}
