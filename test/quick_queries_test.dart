import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/data/list_options.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/quick_queries.dart';
import 'package:odot/src/ui/list_options_sheet.dart';

void main() {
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
