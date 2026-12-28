import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/data/list_options.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/quick_queries.dart';
import 'package:odot/src/ui/list_options_sheet.dart';

void main() {
  test(
    'only supported servers with a valid editable snapshot allow writes',
    () {
      for (final version in [null, '', 'dev', '1.23.1', '1.24.0-dev']) {
        expect(canEditQueries(version, null), isFalse);
      }
      expect(canEditQueries('v1.24.0', ''), isTrue);
      expect(canEditQueries('v1.25.1', null), isTrue);
      for (final raw in [
        'enc:v1:opaque',
        'broken',
        '[null]',
        '[{}]',
        '{}',
        42,
      ]) {
        expect(canEditQueries('1.25.1', raw), isFalse);
      }
    },
  );

  test('manage saved queries without losing future properties or replacing a fresher snapshot', () {
    const raw =
        '[{"name":"A","query":"p1","extra":{"keep":true}},{"name":"B","query":"today"}]';
    const first = (name: 'A', query: 'p1');
    const updated = (name: 'Soon', query: 'tomorrow');
    String change(
      String before,
      QuickQuery? original,
      QuickQuery? replacement, {
      String? current,
    }) => changeQuery(
      version: '1.24.0',
      expected: before,
      current: current ?? before,
      original: original,
      replacement: replacement,
    );
    final edited = change(raw, first, updated);
    expect((jsonDecode(edited) as List).first['extra'], {'keep': true});
    expect(quickQueries(edited).map((q) => q.name), ['Soon', 'B']);
    final added = change(edited, null, first);
    expect(quickQueries(added).map((q) => q.name), ['Soon', 'B', 'A']);
    expect(change(added, first, null), edited);
    expect(change(change('', null, first), first, null), '');
    expect(
      () => change(raw, first, null, current: edited),
      throwsFormatException,
    );
    expect(() => change(raw, null, first), throwsFormatException);
    expect(() => change('invalid', null, first), throwsFormatException);
  });

  testWidgets('the saved filter menu opens the editor and submits one query', (
    tester,
  ) async {
    final saved = <QuickQuery?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListOptionsSheet(
            groupByDeadline: false,
            canGroupByDeadline: false,
            activeFilter: null,
            layout: quickFilterLayout(null),
            rawLayout: '',
            showAssignedToOthers: false,
            showAssignment: false,
            onSaveQuery: (original, next) async {
              expect(original, isNull);
              saved.add(next);
            },
            onGroup: (_) async {},
            onAssignment: (_) async {},
            onLayout: (_, _) async {},
            onFilter: (_) async {},
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Manage saved filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add saved filter'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Soon');
    await tester.enterText(find.byType(TextField).last, 'tomorrow');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, [(name: 'Soon', query: 'tomorrow')]);
  });
  TaskMatch? compile(String query) => compileQuickQuery(
    query,
    today: '2026-12-31',
    userId: 'me',
    projects: [
      Project('p', {'name': 'Work'}),
      Project('c', {'name': 'Child', 'parent_id': 'p'}),
    ],
    labels: [
      Label('w', {'name': 'Follow up'}),
    ],
  );
  final sample = Task('1', {
    'title': 'Read mail',
    'priority': 2,
    'labels': ['w'],
    'project_id': 'c',
    'due': {'date': '2027-01-01'},
    'description': 'expense | review',
    'assignee_id': 'me',
  });
  test(
    'saved definitions preserve order and ignore invalid rows and duplicates',
    () {
      expect(quickQueries('not json'), isEmpty);
      expect(quickQueries('enc:v1:something'), isEmpty);
      expect(
        quickQueries(
          '[null, {}, {"name":" ","query":"today"}, {"name":"Work","query":"#Work","extra":true}, {"name":"Work","query":"#Work"}, {"name":"Soon","query":"today"}]',
        ),
        [(name: 'Work', query: '#Work'), (name: 'Soon', query: 'today')],
      );
    },
  );
  test('offline terms combine over task data, names and local days', () {
    expect(compile('p2 | p1 & today')!(sample), isTrue);
    expect(compile('(p2 | p1) & today')!(sample), isFalse);
    expect(
      compile('@"follow UP" & due<=tomorrow & !completed')!(sample),
      isTrue,
    );
    expect(compile('##work & !#work & assigned:me')!(sample), isTrue);
    expect(compile('notes:"expense | review" & search:mail')!(sample), isTrue);
    expect(compile('due after 2026-12-31 & no deadline')!(sample), isTrue);
    expect(compile('due=tomorrow')!(Task('blank', {})), isFalse);
  });
  test('assignment terms count everyone on the task', () {
    final shared = Task('s', {
      'assignee_id': 'a',
      'co_assignees': ['me', 'a'],
    });
    expect(shared.assignees, ['a', 'me']);
    expect(compile('assigned:me')!(shared), isTrue);
    final coOnly = Task('c', {
      'co_assignees': ['b'],
    });
    expect(compile('assigned')!(coOnly), isTrue);
    expect(compile('unassigned')!(coOnly), isFalse);
    expect(compile('assigned:me')!(coOnly), isFalse);
    expect(
      compile('unassigned')!(Task('n', {'co_assignees': <String>[]})),
      isTrue,
    );
    // Upstream's people.vectors.json, othersOnly.
    expect(shared.assignedToOthersOnly('me'), isFalse);
    expect(shared.assignedToOthersOnly('z'), isTrue);
    expect(coOnly.assignedToOthersOnly('me'), isTrue);
    expect(Task('n', {}).assignedToOthersOnly('me'), isFalse);
  });
  test(
    'queries default to open rows unless a term mentions completion state',
    () {
      final done = Task('done', {
        'title': 'completed',
        'priority': 1,
        'completed_at': DateTime(2026, 12, 31, 12).millisecondsSinceEpoch,
      });
      final skipped = Task('skipped', {...done.raw, 'skipped': true});
      final deleted = Task('deleted', {...done.raw, 'deleted_at': 1});
      expect(compile('p1')!(Task('open', {'priority': 1})), isTrue);
      expect(compile('p1')!(done), isFalse);
      expect(compile('search:completed')!(done), isFalse);
      for (final query in [
        'completed & p1',
        'completed = today',
        '!(open)',
        'open | p1',
      ]) {
        final matches = compile(query)!;
        expect(matches(done), isTrue, reason: query);
        expect(matches(skipped), isFalse, reason: query);
        expect(matches(deleted), isFalse, reason: query);
      }
    },
  );
  test('markers and nesting match the server client grammar', () {
    expect(compile('search: mail')!(sample), isTrue);
    expect(compile('search : mail'), isNull);
    expect(compile('@ "Follow up"'), isNull);
    expect(compile('# Child'), isNull);
    expect(compile('## Work'), isNull);
    expect(compile('${'!' * 64}p2')!(sample), isTrue);
    expect(compile('${'!' * 65}p2'), isNull);
    expect(compile('${'(' * 64}p2${')' * 64}')!(sample), isTrue);
    expect(compile('${'(' * 64}!p2${')' * 64}'), isNull);
    expect(compile('${'!' * 64}p2 | ${'!' * 64}p1'), isNotNull);
  });
  test('unsupported expressions do not activate partial filters', () {
    for (final query in [
      '',
      '!',
      '(p1',
      'bad | p2',
      '!@unknown',
      'due=2026-02-31',
      'p2 &',
      'search:"oops',
      '@Work p1',
      '!!unsupported',
      'p1 ' * 300,
    ]) {
      expect(compile(query), isNull, reason: query);
    }
  });
  testWidgets('landscape list options scroll to saved filters and assignment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const choice = (name: 'Soon', query: 'tomorrow');
    QuickQuery? active;
    var assigned = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListOptionsSheet(
            groupByDeadline: true,
            canGroupByDeadline: true,
            activeFilter: null,
            layout: quickFilterLayout(null),
            rawLayout: '',
            showAssignedToOthers: false,
            showAssignment: true,
            queries: {choice: compile(choice.query)},
            onQuery: (value) async {
              active = value;
            },
            onSaveQuery: (_, _) async {},
            onGroup: (_) async {},
            onAssignment: (value) async {
              assigned = value;
            },
            onLayout: (_, _) async {},
            onFilter: (_) async {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Deadline'), findsOneWidget);
    await tester.ensureVisible(find.text('Soon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soon'));
    await tester.pumpAndSettle();
    expect(active, choice);
    final assignment = find.text('Show tasks assigned to others');
    await tester.ensureVisible(assignment);
    await tester.pumpAndSettle();
    await tester.tap(assignment);
    await tester.pumpAndSettle();
    expect(assigned, isTrue);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'a synced query can be selected and cleared without editing preferences',
    (tester) async {
      const choice = (name: 'Soon', query: 'tomorrow');
      const unknown = (name: 'Future', query: 'unknown');
      QuickQuery? active;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListOptionsSheet(
              groupByDeadline: false,
              canGroupByDeadline: false,
              activeFilter: null,
              layout: quickFilterLayout(null),
              rawLayout: '',
              showAssignedToOthers: false,
              showAssignment: false,
              queries: {choice: compile(choice.query), unknown: null},
              onQuery: (value) async {
                active = value;
              },
              onGroup: (_) async {},
              onAssignment: (_) async {},
              onLayout: (_, _) async {
                fail('unexpected write');
              },
              onFilter: (_) async {
                active = null;
              },
            ),
          ),
        ),
      );
      expect(find.byTooltip('Manage saved filters'), findsNothing);
      await tester.tap(find.text('Soon'));
      await tester.pump();
      expect(active, choice);
      expect(find.text('Future (unavailable)'), findsOneWidget);
      await tester.tap(find.text('All'));
      await tester.pump();
      expect(active, isNull);
    },
  );
}
