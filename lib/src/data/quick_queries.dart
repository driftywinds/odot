import 'dart:convert';

import 'list_options.dart';
import 'models.dart';
import 'series.dart' show addDays;
import 'server_version.dart' show supportsServerVersion;

typedef QuickQuery = ({String name, String query});
typedef TaskMatch = bool Function(Task);

bool canEditQueries(String? version, Object? raw) {
  if (!supportsServerVersion(version, 1, 24, 0)) return false;
  if (raw == null || raw == '') return true;
  if (raw is! String) return false;
  try {
    final rows = jsonDecode(raw);
    return rows is List && rows.length == quickQueries(raw).length;
  } on FormatException {
    return false;
  }
}

/// Compare the raw version the editor saw against a fresh local read. Never
/// rebuild the whole preference from projection rows: preserve future keys.
String changeQuery({
  required String? version,
  required Object? expected,
  required Object? current,
  required QuickQuery? original,
  required QuickQuery? replacement,
}) {
  if (current != expected || !canEditQueries(version, current)) {
    throw const FormatException('Filters changed. Reopen View options.');
  }
  final rows = current == null || current == ''
      ? <dynamic>[]
      : jsonDecode(current as String) as List;
  final choices = quickQueries(current);
  final index = original == null ? -1 : choices.indexOf(original);
  if (original != null && index < 0)
    throw const FormatException('Filter not found.');
  if (replacement == null) {
    if (index < 0) throw const FormatException('Filter not found.');
    rows.removeAt(index);
  } else {
    final name = replacement.name.trim();
    final query = replacement.query.trim();
    if (name.isEmpty || query.isEmpty)
      throw const FormatException('Enter a name and query.');
    if (choices.any(
      (q) => q != original && q.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const FormatException('Choose a different filter name.');
    }
    if (index < 0) {
      rows.add({'name': name, 'query': query});
    } else {
      rows[index]['name'] = name;
      rows[index]['query'] = query;
    }
  }
  return rows.isEmpty ? '' : jsonEncode(rows);
}

/// Project names and queries for display. Edits preserve extra keys in [changeQuery].
List<QuickQuery> quickQueries(Object? raw) {
  if (raw is! String || raw.isEmpty) return const [];
  try {
    final items = jsonDecode(raw);
    if (items is! List) return const [];
    final results = <QuickQuery>{};
    for (final item in items) {
      if (item case {'name': String name, 'query': String query}) {
        if (name.trim().isNotEmpty && query.trim().isNotEmpty) {
          results.add((name: name.trim(), query: query.trim()));
        }
      }
    }
    return results.toList();
  } on FormatException {
    return const [];
  }
}

/// Compile the task-list subset of OpenTodo filters. Decline the entire
/// expression on an unknown term, even in a negated or disjunctive branch.
TaskMatch? compileQuickQuery(
  String query, {
  required String today,
  required List<Project> projects,
  required List<Label> labels,
  required String? userId,
}) {
  if (query.length > 4096) return null;
  try {
    final parser = _Parser(today, projects, labels, userId);
    final tokens = RegExp(
      r'\s+|"(?:\\.|[^"\\])*"|##|[@#()!&|:]|[<>]=?|=|[^\s"@#()!&|:<>=]+',
    );
    var end = 0;
    for (final match in tokens.allMatches(query)) {
      if (match.start != end) return null;
      end = match.end;
      final token = match[0]!.trim();
      if (token.isEmpty) {
        // Spaces may follow a prefix colon, but may not split the prefix
        // itself or separate a project/label marker from its name.
        if (const {'@', '#', '##'}.contains(parser.tokens.lastOrNull) ||
            (end < query.length && query[end] == ':'))
          return null;
        continue;
      }
      parser.tokens.add(token.toLowerCase());
      if (parser.tokens.length > 256) return null;
    }
    if (end != query.length) return null;
    final result = parser.or();
    if (parser.index != parser.tokens.length) return null;
    final openOnly = !parser.mentionsState;
    return (task) =>
        !task.isDeleted &&
        !task.skipped &&
        (!openOnly || !task.isCompleted) &&
        result(task);
  } on FormatException {
    return null;
  }
}

class _Parser {
  _Parser(this.today, this.projects, this.labels, this.userId);
  final String today;
  final List<Project> projects;
  final List<Label> labels;
  final String? userId;
  final tokens = <String>[];
  int index = 0;
  int depth = 0;
  bool mentionsState = false;
  String get next => index < tokens.length ? tokens[index] : '';
  bool take(String value) {
    if (next != value) return false;
    index++;
    return true;
  }

  String word() {
    if (next.isEmpty) throw const FormatException();
    final token = tokens[index++];
    if (token.startsWith('"')) {
      final value = jsonDecode(token) as String;
      if (value.isEmpty) throw const FormatException();
      return value;
    }
    if ('()!&|:@#<>='.contains(token) || token == '<=' || token == '>=')
      throw const FormatException();
    return token;
  }

  TaskMatch or() {
    final tests = [and()];
    while (take('|')) {
      tests.add(and());
    }
    return tests.length == 1
        ? tests.first
        : (task) => tests.any((test) => test(task));
  }

  TaskMatch and() {
    final tests = [factor()];
    while (take('&')) {
      tests.add(factor());
    }
    return tests.length == 1
        ? tests.first
        : (task) => tests.every((test) => test(task));
  }

  TaskMatch factor() {
    if (depth >= 64 && (next == '!' || next == '('))
      throw const FormatException();
    if (take('!')) {
      depth++;
      final test = factor();
      depth--;
      return (task) => !test(task);
    }
    if (take('(')) {
      depth++;
      final test = or();
      depth--;
      if (!take(')')) throw const FormatException();
      return test;
    }
    if (take('@')) {
      final name = word();
      final ids = {
        for (final l in labels)
          if (!l.isDeleted && l.name.toLowerCase() == name) l.id,
      };
      if (ids.isEmpty) throw const FormatException();
      return (t) => t.labels.any(ids.contains);
    }
    final nested = take('##');
    if (nested || take('#')) {
      final name = word();
      final ids = <String>{};
      for (final p in projects) {
        if (p.isDeleted || p.name.toLowerCase() != name) continue;
        ids.addAll(projectListIds(p.id, projects, {'sub_projects': nested}));
      }
      if (ids.isEmpty) throw const FormatException();
      return (t) => ids.contains(t.projectId);
    }
    if (next.startsWith('"')) throw const FormatException();
    final key = take('no') ? 'no ${word()}' : word();
    // Inspect terms rather than text, including inside ! and parentheses.
    if (key == 'open' || key == 'completed') mentionsState = true;
    if (RegExp(r'^p[1-4]$').hasMatch(key)) {
      final priority = int.parse(key[1]);
      return (t) => t.priority == priority;
    }
    if (take(':')) {
      final value = word();
      if (key == 'search')
        return (t) =>
            t.title.toLowerCase().contains(value) || notes(t).contains(value);
      if (key == 'notes') return (t) => notes(t).contains(value);
      if (key == 'energy' && const {'low', 'medium', 'deep'}.contains(value))
        return (t) => t.raw['energy'] == value;
      if (key == 'assigned' && value == 'me' && userId?.isNotEmpty == true)
        return (t) => t.raw['assignee_id'] == userId;
      throw const FormatException();
    }
    if (const {
          'due',
          'start',
          'deadline',
          'created',
          'completed',
        }.contains(key) &&
        const {'=', '<', '>', '<=', '>=', 'before', 'after'}.contains(next)) {
      final operator = tokens[index++];
      final target = date(word());
      return (task) {
        final day = switch (key) {
          'due' => task.dueDate,
          'start' => task.startDate,
          'created' => localDay(task.createdAt),
          'completed' => localDay(task.completedAt),
          _ => task.deadline,
        };
        if (day == null || day.isEmpty) return false;
        final order = day.compareTo(target);
        return switch (operator) {
          '<' || 'before' => order < 0,
          '>' || 'after' => order > 0,
          '<=' => order <= 0,
          '>=' => order >= 0,
          _ => order == 0,
        };
      };
    }
    final tomorrow = addDays(today, 1);
    return switch (key) {
      'open' => (t) => !t.isCompleted,
      'completed' => (t) => t.isCompleted,
      'overdue' => (t) => t.dueDate != null && t.dueDate!.compareTo(today) < 0,
      'today' => (t) => t.dueDate == today,
      'tomorrow' => (t) => t.dueDate == tomorrow,
      'no date' => (t) => t.dueDate == null,
      'no time' => (t) => t.dueDate != null && t.dueTime == null,
      'no project' => (t) => t.projectId == null,
      'no labels' => (t) => t.labels.isEmpty,
      'no deadline' => (t) => t.deadline == null,
      'no start' => (t) => t.startDate == null && !t.isSomeday,
      'no section' => (t) => t.sectionId == null,
      'someday' => (t) => t.isSomeday,
      'deferred' => (
        t,
      ) => t.startDate != null && t.startDate!.compareTo(today) > 0,
      'evening' => (t) => t.isEvening,
      'recurring' => (t) => t.recurrence.isNotEmpty,
      'subtask' => (t) => t.parentId != null,
      'notes' => (t) => notes(t).trim().isNotEmpty,
      'no notes' => (t) => notes(t).trim().isEmpty,
      'assigned' => (t) => t.raw['assignee_id'] != null,
      'unassigned' => (t) => t.raw['assignee_id'] == null,
      _ => throw const FormatException(),
    };
  }

  String date(String token) {
    if (token == 'today') return today;
    if (token == 'tomorrow') return addDays(today, 1);
    if (token == 'yesterday') return addDays(today, -1);
    if (RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(token) &&
        DateTime.tryParse(token)?.toIso8601String().startsWith(token) == true)
      return token;
    throw const FormatException();
  }

  static String? localDay(int? ms) => ms == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(ms)
            .toIso8601String()
            .split('T')
            .first;
  static String notes(Task task) =>
      task.raw['description']?.toString().toLowerCase() ?? '';
}
