import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/quickadd/parse.dart';
import 'package:odot/src/quickadd/vocab/types.dart';

/// A recurrence with an end date: "repeat daily till 26/11/2027". The rule is
/// canonical English, and the first occurrence is today when no start is given.
void main() {
  ParseResult parseLine(String line) => parse(
    line,
    const ParseContext(
      today: '2026-12-07',
      now: '10:00',
      languages: ['en'],
      dayMonthOrder: DayMonthOrder.dm,
    ),
  );

  group('repeat <period> till <date>', () {
    for (final (word, rule) in [
      ('daily', 'every day'),
      ('weekly', 'every week'),
      ('monthly', 'every month'),
      ('yearly', 'every year'),
    ]) {
      test(word, () {
        final r = parseLine('Water plants repeat $word till 26/11/2027');
        expect(r.title, 'Water plants');
        expect(r.recurrence, '$rule until 2027-11-26');
        expect(r.due?.date, '2026-12-07');
      });
    }

    test('until and till are the same', () {
      final r = parseLine('Water plants repeat daily until 26/11/2027');
      expect(r.recurrence, 'every day until 2027-11-26');
    });

    test('the article belongs to the date', () {
      final r = parseLine('Water plants repeat daily until the 26/11/2027');
      expect(r.title, 'Water plants');
      expect(r.recurrence, 'every day until 2027-11-26');
    });

    test('a sentence period after the date is not part of the title', () {
      final r = parseLine('Water plants repeat daily till 26/11/2027.');
      expect(r.title, 'Water plants');
      expect(r.recurrence, 'every day until 2027-11-26');
    });

    test('a start phrase and an end date can coexist', () {
      final r = parseLine(
        'Water plants repeat daily from tomorrow till 26/11/2027',
      );
      expect(r.title, 'Water plants');
      expect(r.recurrence, 'every day until 2027-11-26');
      expect(r.due?.date, '2026-12-08');
    });
  });

  test('a period word on its own still needs no repeat word', () {
    final r = parseLine('Water plants daily till 26/11/2027');
    expect(r.recurrence, 'every day until 2027-11-26');
  });

  group('a bare repeat with an end', () {
    test('till a date defaults to daily', () {
      final r = parseLine('Balls Repeat till 26/12/2026');
      expect(r.title, 'Balls');
      expect(r.recurrence, 'every day until 2026-12-26');
    });

    test('for a number of days defaults to daily occurrences', () {
      final r = parseLine('Balls Repeat for 25 days');
      expect(r.title, 'Balls');
      expect(r.recurrence, 'every day for 25 times');
    });

    test('a duration names its own period', () {
      final r = parseLine('Balls Repeat for 3 weeks');
      expect(r.recurrence, 'every week for 3 times');
    });
  });

  test('an explicit period also takes a unit duration', () {
    expect(
      parseLine('Balls repeat daily for 25 days').recurrence,
      'every day for 25 times',
    );
    expect(
      parseLine('Balls repeat weekly for 3 weeks').recurrence,
      'every week for 3 times',
    );
    expect(
      parseLine('Balls repeat monthly for 6 months').recurrence,
      'every month for 6 times',
    );
    expect(
      parseLine('Balls repeat yearly for 2 years').recurrence,
      'every year for 2 times',
    );
  });

  test('a title period is not eaten when the line has no date', () {
    final r = parseLine('Finish the report.');
    expect(r.title, 'Finish the report.');
    expect(r.due, isNull);
  });
}
