// What the composer's preview cards are made of: one card per attribute, and the
// due chip split into the date card and the time card it really is.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/quickadd_bridge.dart';

void main() {
  // A fixed today and now, so the resolved values are the ones the parser's own
  // examples use.
  ParsedLine line(String text) =>
      parseLine(text, today: '2026-12-13', now: '10:00');

  test('a due chip becomes a date card and a time card', () {
    expect(line('call Sam tomorrow 3pm').chips, const [
      ParsedChip('date', '2026-12-14'),
      ParsedChip('time', '15:00'),
    ]);
  });

  test('the cards follow the order the words were typed', () {
    expect(line('call Sam 3pm tomorrow').chips, const [
      ParsedChip('time', '15:00'),
      ParsedChip('date', '2026-12-14'),
    ]);
  });

  test('a date with no time stays one card', () {
    expect(line('call Sam tomorrow').chips, const [
      ParsedChip('date', '2026-12-14'),
    ]);
  });

  test('every other attribute keeps one card and its kind', () {
    final chips = line('write report p2 @call +45m').chips;
    expect(
      [for (final chip in chips) chip.kind],
      ['priority', 'label', 'estimate'],
    );
    expect([for (final chip in chips) chip.label], ['p2', '@call', '45m']);
  });

  test('a phrase that matched nothing is not a card', () {
    final parsed = line('write report #nosuch');
    expect(parsed.chips, isEmpty);
    expect(parsed.unmatched, ['#nosuch']);
  });
}
