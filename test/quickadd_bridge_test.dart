// What the composer's preview cards are made of: one card per attribute, and the
// due chip split into the date card and the time card it really is.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/i18n/catalog.dart' show deviceLanguages;
import 'package:odot/src/quickadd/tokenize.dart';
import 'package:odot/src/quickadd_bridge.dart';

void main() {
  // A fixed today and now, so the resolved values are the ones the parser's own
  // examples use.
  ParsedLine line(String text, {List<Span> dismissed = const []}) =>
      parseLine(text, today: '2026-12-13', now: '10:00', dismissed: dismissed);

  test('a due chip becomes a date card and a time card', () {
    expect(line('call Sam tomorrow 3pm').chips, const [
      ParsedChip('date', '2026-12-14'),
      ParsedChip('time', '15:00'),
    ]);
  });

  test(
    'explicit language takes precedence and the default follows the device',
    () {
      final previous = deviceLanguages;
      addTearDown(() => deviceLanguages = previous);
      deviceLanguages = ['en'];
      const text = '明天开会';
      expect(line(text).title, text);
      expect(
        parseLine(text, language: 'zh-CN', today: '2026-12-13').title,
        '开会',
      );
      deviceLanguages = ['zh_Hans_CN'];
      expect(line(text).chips, const [ParsedChip('date', '2026-12-14')]);
      expect(parseLine(text, language: 'en').title, text);
      expect(line('Call tomorrow').title, 'Call');
    },
  );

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

  test('a dismissed span drops its card but keeps the words', () {
    final parsed = line(
      'call Sam tomorrow 3pm',
      dismissed: const [Span(9, 17, 'tomorrow')],
    );
    expect(parsed.chips, const [ParsedChip('time', '15:00')]);
    expect(parsed.title, 'call Sam tomorrow');
  });
}
