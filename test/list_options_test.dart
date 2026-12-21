import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/list_options.dart';
import 'package:odot/src/data/models.dart';

void main() {
  Task task(String id, Map<String, Object?> raw) =>
      Task(id, {'id': id, ...raw});

  test('only existing archived sections fold, and only in their project', () {
    final archived = archivedSections([
      {'id': 'a', 'project_id': 'p', 'archived_at': 123},
      {'id': 'b', 'project_id': 'p', 'archived_at': null},
      {'id': 'c', 'project_id': 'p', 'archived_at': 123, 'deleted_at': 456},
    ]);
    final live = task('live', {'project_id': 'p', 'section_id': 'b'});
    final moved = task('moved', {'project_id': 'q', 'section_id': 'a'});
    final old = task('old', {'project_id': 'p', 'section_id': 'a'});
    final rows = splitArchivedSections([live, old, moved], archived);
    expect(archived, {('p', 'a')});
    expect(rows.active, [live, moved]);
    expect(rows.archived, [old]);
    expect(old.isDeleted, isFalse);
  });

  test('sub-projects are opt-in and traverse only live descendants once', () {
    final projects = [
      Project('p', {'parent_id': 'leaf'}),
      Project('child', {'parent_id': 'p'}),
      Project('leaf', {'parent_id': 'child'}),
      Project('hidden', {'parent_id': 'p', 'archived': true}),
      Project('below-hidden', {'parent_id': 'hidden'}),
      Project('deleted', {'parent_id': 'p', 'deleted_at': 42}),
      Project('other', {}),
    ];
    expect(projectListIds('p', projects, null), {'p'});
    expect(projectListIds('p', projects, {'sub_projects': 'true'}), {'p'});
    expect(projectListIds('p', projects, {'sub_projects': true}), {
      'p',
      'child',
      'leaf',
    });
  });

  test('undated-first applies to date orders and deadline groups only', () {
    final due = task('a', {
      'due': {'date': '2026-12-20'},
    });
    final deadline = task('b', {'deadline': '2026-12-21'});
    final none = task('c', {});
    final rows = [due, deadline, none];
    expect(projectUndatedOrder(rows, null), same(rows));
    expect(projectUndatedOrder(rows, {'undated': 'first'}), same(rows));
    expect(
      projectUndatedOrder(rows, {'undated': 'last', 'sort_by': 'due'}),
      same(rows),
    );
    expect(projectUndatedOrder(rows, {'undated': 'first', 'sort_by': 'due'}), [
      deadline,
      none,
      due,
    ]);
    expect(
      projectUndatedOrder(rows, {'undated': 'first', 'group_by': 'deadline'}),
      [due, none, deadline],
    );
    expect(
      compareDeadlineBuckets(
        'No deadline',
        'Earlier',
        '2026-12-21',
        undatedFirst: true,
      ),
      lessThan(0),
    );
    expect(
      compareDeadlineBuckets('No deadline', 'Earlier', '2026-12-21'),
      greaterThan(0),
    );
  });

  test(
    'an empty quick-filter preference reads as every filter in default order',
    () {
      expect(quickFilterLayout(null).map((e) => e.kind), quickFilterDefaults);
      expect(quickFilterLayout('').every((e) => e.shown), isTrue);
    },
  );

  test(
    'order, hidden entries and missing entries follow the upstream layout',
    () {
      final layout = quickFilterLayout('under30,-quick');
      expect(layout.map((e) => e.kind), [
        QuickFilterKind.under30,
        QuickFilterKind.quick,
        QuickFilterKind.over60,
        QuickFilterKind.unestimated,
      ]);
      expect(layout.first.shown, isTrue);
      expect(layout[1].shown, isFalse);
    },
  );

  test('unknown ids are ignored on read but preserved on write', () {
    final layout = quickFilterLayout('quick,-future');
    expect(layout.length, 4);
    final encoded = encodeQuickFilters(layout, 'quick,-future');
    expect(encoded, 'quick,under30,over60,unestimated,-future');
  });

  test('duration predicates match the upstream bounds', () {
    expect(
      QuickFilterKind.quick.matches(task('a', {'estimate_minutes': 15})),
      isTrue,
    );
    expect(
      QuickFilterKind.quick.matches(task('b', {'estimate_minutes': 16})),
      isFalse,
    );
    expect(
      QuickFilterKind.under30.matches(task('c', {'estimate_minutes': 29})),
      isTrue,
    );
    expect(
      QuickFilterKind.under30.matches(task('d', {'estimate_minutes': 30})),
      isFalse,
    );
    expect(
      QuickFilterKind.over60.matches(task('e', {'estimate_minutes': 61})),
      isTrue,
    );
    expect(QuickFilterKind.unestimated.matches(task('f', {})), isTrue);
    expect(
      QuickFilterKind.unestimated.matches(task('g', {'estimate_minutes': 1})),
      isFalse,
    );
  });

  test('tomorrow follows the calendar at clock changes', () {
    for (final (today, next) in [
      ('2026-03-08', '2026-03-09'),
      ('2026-11-01', '2026-11-02'),
    ]) {
      expect(deadlineBucket(task('t', {'deadline': next}), today), 'Tomorrow');
    }
  });

  test(
    'deadline buckets order Earlier, Today, Tomorrow, dates and No deadline',
    () {
      const today = '2026-12-02';
      final labels = [
        deadlineBucket(task('a', {'deadline': '2026-12-04'}), today),
        deadlineBucket(task('b', {'deadline': '2026-12-02'}), today),
        deadlineBucket(task('c', {'deadline': '2026-12-01'}), today),
        deadlineBucket(task('d', {'deadline': '2026-12-03'}), today),
        deadlineBucket(task('e', {}), today),
      ]..sort((a, b) => compareDeadlineBuckets(a, b, today));
      expect(labels, [
        'Earlier',
        'Today',
        'Tomorrow',
        '2026-12-04',
        'No deadline',
      ]);
    },
  );
}
