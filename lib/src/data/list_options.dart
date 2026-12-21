import '../i18n/catalog.dart' as l10n;
import 'models.dart';
import 'series.dart' show addDays;

/// Pass only the projects of the active workspace. Follow live edges once,
/// even if a malformed parent link points back to an ancestor.
Set<String> projectListIds(
  String root,
  Iterable<Project> projects,
  Map<String, Object?>? preferences,
) {
  final ids = {root};
  if (preferences?['sub_projects'] != true) return ids;
  final children = <String, List<String>>{};
  for (final project in projects) {
    final parent = project.parentId;
    if (parent != null && !project.isDeleted && !project.isArchived) {
      children.putIfAbsent(parent, () => []).add(project.id);
    }
  }
  final pending = [root];
  while (pending.isNotEmpty) {
    for (final child in children[pending.removeLast()] ?? const <String>[]) {
      if (ids.add(child)) pending.add(child);
    }
  }
  return ids;
}

/// Key by project as well as section so a moved task never inherits a stale
/// archive flag from its previous project.
Set<(String, String)> archivedSections(List<Map<String, Object?>> rows) => {
  for (final row in rows)
    if (row['deleted_at'] == null &&
        row['archived_at'] is num &&
        row['project_id'] is String &&
        row['id'] is String)
      (row['project_id'] as String, row['id'] as String),
};

({List<Task> active, List<Task> archived}) splitArchivedSections(
  List<Task> tasks,
  Set<(String, String)> archived,
) {
  final active = <Task>[];
  final folded = <Task>[];
  for (final task in tasks) {
    (archived.contains((task.projectId, task.sectionId)) ? folded : active).add(
      task,
    );
  }
  return (active: active, archived: folded);
}

/// One duration quick filter, matching OpenTodo's ids and predicates.
enum QuickFilterKind { quick, under30, over60, unestimated }

extension QuickFilterKindInfo on QuickFilterKind {
  String get id => name;

  String get label => switch (this) {
    QuickFilterKind.quick => l10n.t('Quick wins'),
    QuickFilterKind.under30 => l10n.t('Under 30 min'),
    QuickFilterKind.over60 => l10n.t('Over 1 h'),
    QuickFilterKind.unestimated => l10n.t('Unestimated'),
  };

  String get description => switch (this) {
    QuickFilterKind.quick => l10n.t('Estimated at 15 minutes or less'),
    QuickFilterKind.under30 => l10n.t('Estimated at less than 30 minutes'),
    QuickFilterKind.over60 => l10n.t('Estimated at more than one hour'),
    QuickFilterKind.unestimated => l10n.t('No estimate yet'),
  };

  bool matches(Task task) {
    final minutes = task.estimateMinutes;
    return switch (this) {
      QuickFilterKind.quick => minutes != null && minutes <= 15,
      QuickFilterKind.under30 => minutes != null && minutes < 30,
      QuickFilterKind.over60 => minutes != null && minutes > 60,
      QuickFilterKind.unestimated => minutes == null,
    };
  }
}

const quickFilterDefaults = [
  QuickFilterKind.quick,
  QuickFilterKind.under30,
  QuickFilterKind.over60,
  QuickFilterKind.unestimated,
];

class QuickFilterEntry {
  const QuickFilterEntry(this.kind, {this.shown = true});

  final QuickFilterKind kind;
  final bool shown;
}

QuickFilterKind? quickFilterFromId(String? id) {
  for (final kind in QuickFilterKind.values) {
    if (kind.id == id) return kind;
  }
  return null;
}

/// OpenTodo stores the layout as one comma-separated string: ids in order, a
/// hidden one prefixed with `-`. Missing ids append shown; unknown ids are
/// ignored here and preserved by [encodeQuickFilters].
List<QuickFilterEntry> quickFilterLayout(String? raw) {
  final seen = <QuickFilterKind>{};
  final out = <QuickFilterEntry>[];
  for (final token
      in (raw ?? '')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)) {
    final hidden = token.startsWith('-');
    final id = hidden ? token.substring(1) : token;
    final kind = quickFilterFromId(id);
    if (kind == null || !seen.add(kind)) continue;
    out.add(QuickFilterEntry(kind, shown: !hidden));
  }
  for (final kind in quickFilterDefaults) {
    if (seen.add(kind)) out.add(QuickFilterEntry(kind));
  }
  return out;
}

String encodeQuickFilters(List<QuickFilterEntry> entries, String? originalRaw) {
  final known = <String>{for (final kind in QuickFilterKind.values) kind.id};
  final unknown = <String>[];
  for (final token
      in (originalRaw ?? '')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)) {
    final id = token.startsWith('-') ? token.substring(1) : token;
    if (!known.contains(id)) unknown.add(token);
  }
  final encoded = [
    for (final entry in entries)
      entry.shown ? entry.kind.id : '-${entry.kind.id}',
    ...unknown,
  ];
  return encoded.join(',');
}

/// The label for a task's deadline bucket. Dates after tomorrow return their
/// ISO date; the UI formats those for display.
String deadlineBucket(Task task, String today) {
  final deadline = task.deadline;
  if (deadline == null || deadline.isEmpty) return 'No deadline';
  if (deadline.compareTo(today) < 0) return 'Earlier';
  if (deadline == today) return 'Today';
  if (deadline == addDays(today, 1)) return 'Tomorrow';
  return deadline;
}

/// Order for [deadlineBucket] labels: Earlier, today, tomorrow, later dates,
/// then undated tasks.
int compareDeadlineBuckets(
  String a,
  String b,
  String today, {
  bool undatedFirst = false,
}) {
  int rank(String label) {
    if (label == 'Earlier') return 0;
    if (label == 'Today') return 1;
    if (label == 'Tomorrow') return 2;
    if (label == 'No deadline') return undatedFirst ? -1 : 4;
    return 3;
  }

  final byRank = rank(a).compareTo(rank(b));
  if (byRank != 0) return byRank;
  if (rank(a) == 3) return a.compareTo(b);
  return 0;
}

/// Leave manual ordering alone unless the synced date display explicitly
/// places undated rows first. Preserve the incoming order within both parts.
List<Task> projectUndatedOrder(List<Task> tasks, Map<String, Object?>? prefs) {
  if (prefs == null || prefs['undated'] != 'first') return tasks;
  const supported = {'due', 'deadline'};
  final field = supported.contains(prefs['group_by'])
      ? prefs['group_by']
      : prefs['sort_by'];
  if (!supported.contains(field)) return tasks;
  bool missing(Task t) =>
      (field == 'due' ? t.dueDate : t.deadline)?.isNotEmpty != true;
  return [...tasks.where(missing), ...tasks.where((task) => !missing(task))];
}
