// Simplified Chinese quick-add segmentation, following OpenTodo v1.25.1
// web/src/lib/nlp/zh.ts. Each normalized token points to its original phrase
// so highlighting, quoting and dismissal use the unmodified UTF-16 offsets.
import 'tokenize.dart';
import 'vocab/index.dart';

const _n = r'(\d{1,4}|[零〇一二两三四五六七八九]?十[零〇一二两三四五六七八九]?|[零〇一二两三四五六七八九])';
const _week = '(?:周|星期|礼拜)';
const _day = '[一二三四五六日天]';
const _days = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
  'sunday',
];
const _units = {
  '天': 'day',
  '日': 'day',
  '周': 'week',
  '星期': 'week',
  '礼拜': 'week',
  '月': 'month',
  '年': 'year',
  '小时': 'hour',
  '钟头': 'hour',
  '分钟': 'minute',
};
final _cjk = RegExp(r'[\u3400-\u9fff\uf900-\ufaff]');
final _before = RegExp('(?:之|以)?前');
final _digits = RegExp('[０-９：]');

int _number(String s) {
  final arabic = int.tryParse(s);
  if (arabic != null) return arabic;
  int digit(String c) => c == '两'
      ? 2
      : c == '〇'
      ? 0
      : '零一二三四五六七八九'.indexOf(c);
  final ten = s.indexOf('十');
  if (ten < 0) return digit(s);
  final tens = ten == 0 ? 1 : digit(s[0]);
  return tens * 10 + (ten == s.length - 1 ? 0 : digit(s[ten + 1]));
}

String _weekday(String c) => _days['一二三四五六日天'.indexOf(c)];
String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
String _pad(int n) => n.toString().padLeft(2, '0');

class _Rule {
  _Rule(String expression, this.read, {this.date = false})
    : pattern = RegExp(expression);
  final RegExp pattern;
  final bool date;
  final String? Function(Match, DateTime) read;
}

_Rule _words(String source, String words, {bool date = false}) =>
    _Rule(source, (_, _) => words, date: date);

String? _interval(Match m, String prefix) {
  final n = _number(m[1]!);
  final unit = _units[m[2]]!;
  return n < 1 ? null : '$prefix $n $unit${n == 1 ? '' : 's'}';
}

final _rules = [
  // Keep past references whole, so "last Monday" never becomes next Monday.
  _words('上个?$_week$_day?|上个?月|去年|昨天|前天', ''),
  _words('每个?工作日|工作日', 'every weekday'),
  _Rule('每$_week($_day(?:[、,，和及与]?$_week?$_day)*)', (m, _) {
    final names = RegExp(_day)
        .allMatches(m[1]!)
        .map((day) => _weekday(day[0]!));
    return 'every ${names.join(' and ')}';
  }),
  _Rule('每个?月$_n[日号]', (m, _) {
    final n = _number(m[1]!);
    if (n < 1 || n > 31) return null;
    final suffix = n >= 11 && n <= 13
        ? 'th'
        : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th';
    return 'every $n$suffix';
  }),
  _Rule('每隔?$_n个?(天|日|周|星期|礼拜|月|年)', (m, _) => _interval(m, 'every')),
  _Rule('每(?:一)?个?(天|日|周|星期|礼拜|月|年)', (m, _) => 'every ${_units[m[1]]}'),
  _Rule(r'(?:(\d{4})年)?'
      '$_n月$_n[日号]', (m, today) {
    final month = _number(m[2]!);
    final day = _number(m[3]!);
    var year = int.tryParse(m[1] ?? '') ?? today.year;
    if (m[1] == null &&
        (month < today.month || (month == today.month && day < today.day)))
      year++;
    final d = DateTime.utc(year, month, day);
    if (d.month != month || d.day != day) return null;
    return _iso(d);
  }, date: true),
  _Rule('(下下|下个?|这个?|本)?$_week($_day)', (m, today) {
    final day = _weekday(m[2]!);
    if (m[1] == null) return day;
    final weeks = m[1] == '下下'
        ? 2
        : m[1]!.startsWith('下')
        ? 1
        : 0;
    final delta = weeks * 7 + _days.indexOf(day) + 1 - today.weekday;
    return delta < 0 ? '' : _iso(today.add(Duration(days: delta)));
  }, date: true),
  _words('今晚|今天晚上|今夜', 'tonight'),
  _words('(?:今早|今天(?:上午|早上|早晨))(?!$_n)', 'this morning'),
  _words('今天下午(?!$_n)', 'this afternoon'),
  _Rule(
    '大后天',
    (_, today) => _iso(today.add(const Duration(days: 3))),
    date: true,
  ),
  _words('后天', 'day after tomorrow', date: true),
  _words('明天|明日|明儿', 'tomorrow', date: true),
  _words('今天|今日', 'today', date: true),
  _words('下$_week', 'next week', date: true),
  _words('下个?月', 'next month', date: true),
  _words('(?:本|这个?)$_week', 'this week'),
  _words('(?:本|这个)月', 'this month'),
  _words('半个?(?:小时|钟头)(?:之|以)?后', 'in 30 minutes'),
  _Rule('$_n个?(天|周|星期|礼拜|月|小时|钟头|分钟)(?:之|以)?后', (m, _) => _interval(m, 'in')),
  _Rule('(上午|早上|早晨|中午|下午|晚上|傍晚|凌晨)?$_n(?:[点點时時]钟?(?:(半|一刻|三刻)|$_n分?)?|:'
      r'(\d{2}))', (m, _) {
    final part = m[1];
    // 一点 on its own usually means "a little".
    if (part == null &&
        m[2] == '一' &&
        m[3] == null &&
        m[4] == null &&
        m[5] == null)
      return null;
    var h = _number(m[2]!);
    final min =
        const {'半': 30, '一刻': 15, '三刻': 45}[m[3]] ??
        _number(m[4] ?? m[5] ?? '0');
    if ((const {'下午', '晚上', '傍晚'}.contains(part) && h < 12) ||
        (part == null && h >= 1 && h <= 6) ||
        (part == '中午' && h <= 3))
      h += 12;
    return h <= 23 && min <= 59 ? '${_pad(h)}:${_pad(min)}' : null;
  }),
  _words('中午', 'noon'),
  _words('上午|早上|早晨', 'morning'),
  _words('下午', 'afternoon'),
  _words('晚上|傍晚', 'evening'),
  _words('截止(?:日期|时间|到)?[:：]?', 'deadline'),
  _words('某天|改天|有空(?:的时候|时)?', 'someday'),
];

List<Token> segmentChinese(List<Token> tokens, String today) {
  final date = DateTime.parse('${today}T00:00:00Z');
  final out = <Token>[];
  for (final token in tokens) {
    if (token.quoted ||
        !_cjk.hasMatch(token.text) ||
        '#@&~'.contains(token.text[0])) {
      out.add(token);
      continue;
    }
    final text = token.text.replaceAllMapped(
      _digits,
      (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xfee0),
    );
    void emit(int start, int end, [String? phrase]) {
      final raw = token.text.substring(start, end);
      for (final norm in phrase?.split(' ') ?? [normalize(raw)]) {
        out.add(
          Token(
            text: raw,
            norm: norm,
            start: token.start + start,
            end: token.start + end,
            quoted: false,
          ),
        );
      }
    }

    var start = 0;
    var i = 0;
    while (i < text.length) {
      if (i > start && _cjk.hasMatch(text[i]) != _cjk.hasMatch(text[start])) {
        emit(start, i);
        start = i;
      }
      var next = i + 1;
      for (final rule in _rules) {
        final m = rule.pattern.matchAsPrefix(text, i);
        if (m == null) continue;
        final phrase = rule.read(m, date);
        if (phrase == null) continue;
        next = m.end;
        if (phrase.isEmpty) break;
        if (i > start) emit(start, i);
        final deadline = rule.date ? _before.matchAsPrefix(text, next) : null;
        next = deadline?.end ?? next;
        emit(i, next, deadline == null ? phrase : 'by $phrase');
        start = next;
        break;
      }
      i = next;
    }
    if (start < text.length) emit(start, text.length);
  }
  return out;
}
