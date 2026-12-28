// Subtasks follow their parent in Anytime; the vectors are OpenTodo's.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/held_back.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/data/start_clock.dart';
import 'package:odot/src/data/views.dart';

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/held_back.vectors.json').readAsStringSync(),
  ) as List).cast<Map<String, dynamic>>();
  for (final c in cases) {
    test(c['name'] as String, () {
      final tasks = [
        Task('blocker', {}),
        for (final raw in (c['tasks'] as List).cast<Map<String, dynamic>>())
          Task(raw['id'] as String, {
            ...raw,
            if (raw['blocked'] == true) 'blocked_by': ['blocker'],
          }),
      ];
      final task = tasks.firstWhere((t) => t.id == c['task']);
      expect(HeldBack(tasks).holds(task, c['today'] as String), c['held']);
    });
  }

  test('a finished blocker and a loop do not block', () {
    final held = HeldBack([
      Task('done', {'completed_at': 1}),
      Task('a', {
        'blocked_by': ['done', 'gone'],
      }),
      Task('b', {
        'blocked_by': ['c'],
      }),
      Task('c', {
        'blocked_by': ['b'],
      }),
    ]);
    for (final id in ['a', 'b', 'c']) {
      final raw = {
        'a': ['done', 'gone'],
        'b': ['c'],
        'c': ['b'],
      }[id];
      expect(held.isBlocked(Task(id, {'blocked_by': raw})), isFalse);
    }
  });

  test('waiting for start times keeps a task out until then', () {
    addTearDown(() => advanceStartClock(const [], DateTime.now()));
    const today = '2026-12-28';
    final task = <String, Object?>{
      'due': {'date': today},
      'start': today,
      'start_time': '15:00',
    };
    advanceStartClock(const [], DateTime(2026, 12, 28, 9));
    expect(inToday(task, today), isTrue);
    expect(inToday(task, today, hold: true), isFalse);
    expect(
      inToday(
        {
          ...task,
          'due': {'date': '2026-12-27'},
        },
        today,
        hold: true,
      ),
      isTrue,
    );
    advanceStartClock(const [], DateTime(2026, 12, 28, 15));
    expect(inToday(task, today, hold: true), isTrue);
  });
}
