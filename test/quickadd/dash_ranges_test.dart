import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/quickadd/quickadd.dart';
import 'package:odot/src/quickadd/vocab/types.dart';

void main() {
  QuickAddResult parse(String line, {DayMonthOrder order = DayMonthOrder.md}) =>
      parseQuickAdd(
        line,
        today: '2026-01-01',
        now: '10:00',
        language: 'en',
        dayMonthOrder: order,
      );

  group('month-first dashed ranges', () {
    test('a clock range sets the time and estimate from one source span', () {
      for (final (phrase, time, length) in [
        ('6:25 pm - 9 PM', '18:25', 155),
        ('15:00-16:30', '15:00', 90),
        ('15-16', '15:00', 60),
        ('9:30–11', '09:30', 90),
        ('3-4pm', '15:00', 60),
        ('11-1pm', '11:00', 120),
        ('at 3-4', '03:00', 60),
      ]) {
        final result = parse('Exam $phrase');
        expect(result.title, 'Exam', reason: phrase);
        expect(result.fields['due'], {'date': '2026-01-01', 'time': time});
        expect(result.fields['estimate_minutes'], length);
        expect(result.chips.map((c) => c.spans.single.text), [phrase, phrase]);
      }
    });
    test(
      'duration overrides a range and invalid or quoted ranges stay literal',
      () {
        for (final line in ['Call +30m 15:00-16:30', 'Call 15:00-16:30 +30m']) {
          expect(parse(line).fields['estimate_minutes'], 30);
        }
        for (final phrase in [
          '22:00-02:00',
          '9:70-11',
          '24:00-25:00',
          '"3-4pm"',
        ]) {
          expect(
            parse('Call $phrase').fields.containsKey('estimate_minutes'),
            isFalse,
          );
        }
      },
    );
    test('a bare dashed pair stays a quantity range', () {
      final result = parse('Buy 3-4 tomatoes');
      expect(result.title, 'Buy 3-4 tomatoes');
      expect(result.fields.containsKey('due'), isFalse);
    });

    test('a dashed day and month that cannot be a range stays text', () {
      final result = parse('Party 25-12');
      expect(result.title, 'Party 25-12');
      expect(result.fields.containsKey('due'), isFalse);
    });

    test('a slash is still a date', () {
      final result = parse('Buy 3/4');
      expect(result.title, 'Buy');
      expect(result.fields['due'], {'date': '2026-03-04'});
    });

    test('a year makes a dashed date unambiguous', () {
      final result = parse('Buy 3-4-2027');
      expect(result.title, 'Buy');
      expect(result.fields['due'], {'date': '2027-03-04'});
    });

    test('on and by introduce a dashed date', () {
      final on = parse('Buy on 25-12');
      expect(on.fields['due'], {'date': '2026-12-25'});
      final by = parse('Buy by 4-15');
      expect(by.fields['deadline'], '2026-04-15');
    });

    test('day-first locales still read 3-4 as a date', () {
      final result = parse('Buy 3-4', order: DayMonthOrder.dm);
      expect(result.title, 'Buy');
      expect(result.fields['due'], {'date': '2026-04-03'});
    });
  });
}
