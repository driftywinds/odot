// Representative cases from OpenTodo v1.25.1 web/src/lib/nlp/zh.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/quickadd/quickadd.dart';
import 'package:odot/src/quickadd/tokenize.dart';

void main() {
  QuickAddResult read(
    String line, {
    String language = 'zh-CN',
    List<Span> dismissed = const [],
  }) => parseQuickAdd(
    line,
    today: '2026-10-09',
    now: '10:00',
    language: language,
    dismissed: dismissed,
  );

  test('unspaced phrases retain the original offsets and title', () {
    final r = read('明天下午3点开会');
    expect(r.title, '开会');
    expect(r.fields['due'], {'date': '2026-10-10', 'time': '15:00'});
    expect(r.chips.first.spans, [
      const Span(0, 2, '明天'),
      const Span(2, 6, '下午3点'),
    ]);
    expect(read('买明天牛奶').title, '买牛奶');
    expect(read('买下午3点牛奶').title, '买牛奶');
    expect(read('Buy明天milk').title, 'Buy milk');
    expect(read('明天开会', dismissed: const [Span(0, 2, '明天')]).title, '明天开会');
    expect(read('买牛奶p1').fields['priority'], 1);
  });
  test('dates, deadlines and repeat rules use the ordinary task schema', () {
    expect(read('十月二十号体检').fields['due'], {'date': '2026-10-20'});
    expect(read('下周一提交').fields['due'], {'date': '2026-10-12'});
    expect(read('３天后取快递').fields['due'], {'date': '2026-10-12'});
    expect(read('周五前交方案').fields['deadline'], '2026-10-16');
    expect(read('每天喝水').fields['recurrence'], 'every day');
    expect(
      read('每周一三五跑步').fields['recurrence'],
      'every monday, wednesday, friday',
    );
    expect(read('每两周打扫车库').fields['recurrence'], 'every 2 weeks');
    expect(read('有空的时候学吉他').fields['start'], 'someday');
  });
  test('ordinary, past, quoted and inactive language text stays literal', () {
    for (final line in ['上周一的会', '这周一提交', '早一点出门', '需要3小时']) {
      expect(read(line).title, line);
    }
    expect(read('"明天"这个词').title, '明天这个词');
    expect(read('明天开会', language: 'en').title, '明天开会');
    expect(read('明天开会', language: 'zh-Hant').title, '明天开会');
  });
}
