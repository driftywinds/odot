// Shared recurrence vectors copied from OpenTodo v1.22.1
// `web/src/lib/recurrence.vectors.json` (also run by the Go suite). The
// `parse`, `next`, `first` and `compatible` sections must agree entry for entry.
// `preview`, `deadline` and `latest` are skipped: Odot does not port those APIs
// (no preview panel helper, no deadline shift, no latestOccurrence).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/series.dart' show followingOccurrence;
import 'package:odot/src/quickadd/rule.dart';

void main() {
  final data = jsonDecode(
    File('test/fixtures/recurrence.vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('recurrence parse vectors', () {
    for (final item in (data['parse'] as List).cast<Map<String, dynamic>>()) {
      final input = item['input'] as String;
      final parsed = parseRule(input);
      if (item['error'] == true) {
        expect(parsed.ok, isFalse, reason: '$input should not parse');
      } else {
        expect(parsed.ok, isTrue, reason: '$input: ${parsed.error}');
        expect(parsed.canonical, item['canonical'], reason: input);
      }
    }
  });

  test('following occurrence vectors', () {
    for (final item in (data['next'] as List).cast<Map<String, dynamic>>()) {
      final today = item['today'] as String;
      final got = followingOccurrence(
        item['rule'] as String,
        item['due'] as String?,
        today,
        item['completedOn'] as String? ?? today,
        (item['done'] as num?)?.toInt() ?? 0,
      );
      expect(got, item['expected'], reason: item['name'] as String);
    }
  });

  test('first occurrence vectors', () {
    for (final item in (data['first'] as List).cast<Map<String, dynamic>>()) {
      expect(
        firstOccurrence(item['rule'] as String, item['from'] as String),
        item['expected'],
        reason: item['rule'] as String,
      );
    }
  });

  test('compatible rule vectors', () {
    for (final item
        in (data['compatible'] as List).cast<Map<String, dynamic>>()) {
      expect(
        compatibleRule(item['rule'] as String, item['due'] as String?),
        item['expected'],
        reason: item['name'] as String,
      );
    }
  });
}
