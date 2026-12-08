// Message formatter, ported from `web/src/lib/i18n/format.ts` at OpenTodo
// v1.17.2: the small subset of ICU MessageFormat the catalogs use, so the app
// needs no library of its own.
//
//   {name}                                  a placeholder (numbers as written: ports, years)
//   {n, number}                             a number with the language's digit grouping
//   {n, plural, =0 {none} one {# task} other {# tasks}}
//   {kind, select, task {Task} other {Item}}
//   <b>bold</b>                             a tag, rendered by the rich renderer
//
// Apostrophes quote only before a brace or `#` ("'{'" is a literal brace), so
// "don't" needs no escaping. Plural categories come from `intl` and `#` is
// written with the language's digit grouping.
import 'package:intl/intl.dart' as intl;

class MessageSyntaxError implements Exception {
  MessageSyntaxError(this.message);
  final String message;

  @override
  String toString() => 'MessageSyntaxError: $message';
}

sealed class Part {
  const Part();
}

class TextPart extends Part {
  const TextPart(this.text);
  final String text;
}

class ArgPart extends Part {
  const ArgPart(this.name, {this.number = false});
  final String name;
  final bool number;
}

class HashPart extends Part {
  const HashPart();
}

class PluralPart extends Part {
  const PluralPart(this.name, this.offset, this.options);
  final String name;
  final int offset;
  final Map<String, List<Part>> options;
}

class SelectPart extends Part {
  const SelectPart(this.name, this.options);
  final String name;
  final Map<String, List<Part>> options;
}

class TagPart extends Part {
  const TagPart(this.name, this.children);
  final String name;
  final List<Part> children;
}

final RegExp _identChars = RegExp(r'[\p{L}\p{N}_$.\-]', unicode: true);
final RegExp _tagOpen = RegExp(r'^<\/?[a-zA-Z][\w-]*>');
final RegExp _tagName = RegExp(r'^<([a-zA-Z][\w-]*)>');
final RegExp _tagClose = RegExp(r'^<\/([a-zA-Z][\w-]*)>');
final RegExp _offset = RegExp(r'^offset:\s*(\d+)');
final RegExp _whitespace = RegExp(r'\s');

/// Parses a message into parts; throws [MessageSyntaxError] on malformed input.
List<Part> parseMessage(String source) => _Parser(source).parts(false, 'end');

class _Parser {
  _Parser(this.source);

  final String source;
  int i = 0;

  Never fail(String why) =>
      throw MessageSyntaxError('$why at $i in "${_clip(source)}"');

  static String _clip(String text) =>
      text.length <= 80 ? text : '${text.substring(0, 80)}…';

  void skipWhitespace() {
    while (i < source.length && _whitespace.hasMatch(source[i])) {
      i++;
    }
  }

  String ident() {
    final start = i;
    while (i < source.length && _identChars.hasMatch(source[i])) {
      i++;
    }
    if (i == start) fail('expected a name');
    return source.substring(start, i);
  }

  /// inPlural: `#` is special; until: '}', 'end', or a closing tag like `</b>`.
  List<Part> parts(bool inPlural, String until) {
    final out = <Part>[];
    final text = StringBuffer();
    void flush() {
      if (text.isNotEmpty) {
        out.add(TextPart(text.toString()));
        text.clear();
      }
    }

    while (i < source.length) {
      final c = source[i];
      if (c == "'") {
        final n = i + 1 < source.length ? source[i + 1] : '';
        if (n == "'") {
          text.write("'");
          i += 2;
          continue;
        }
        if (n == '{' || n == '}' || (inPlural && n == '#') || n == '<') {
          final end = source.indexOf("'", i + 1);
          if (end < 0) {
            text.write(source.substring(i + 1));
            i = source.length;
            break;
          }
          text.write(source.substring(i + 1, end));
          i = end + 1;
          continue;
        }
        text.write(c);
        i++;
        continue;
      }
      if (c == '}') {
        if (until == '}') {
          flush();
          return out;
        }
        fail('unexpected "}"');
      }
      if (c == '#' && inPlural) {
        flush();
        out.add(const HashPart());
        i++;
        continue;
      }
      if (c == '<' && _tagOpen.hasMatch(source.substring(i))) {
        final rest = source.substring(i);
        if (rest.startsWith('</')) {
          final name = _tagClose.firstMatch(rest)!.group(1)!;
          if (until != '</$name>') fail('unexpected </$name>');
          i += name.length + 3;
          flush();
          return out;
        }
        final name = _tagName.firstMatch(rest)!.group(1)!;
        flush();
        i += name.length + 2;
        out.add(TagPart(name, parts(inPlural, '</$name>')));
        continue;
      }
      if (c == '{') {
        flush();
        i++;
        out.add(argument(inPlural));
        continue;
      }
      text.write(c);
      i++;
    }
    if (until != 'end') {
      fail(until == '}' ? 'missing "}"' : 'missing $until');
    }
    flush();
    return out;
  }

  Map<String, List<Part>> options(bool inPlural) {
    final opts = <String, List<Part>>{};
    skipWhitespace();
    while (i < source.length && source[i] != '}') {
      final String key;
      if (source[i] == '=') {
        i++;
        key = '=${ident()}';
      } else {
        key = ident();
      }
      skipWhitespace();
      if (i >= source.length || source[i] != '{') {
        fail('expected "{" after $key');
      }
      i++;
      opts[key] = parts(inPlural, '}');
      i++;
      skipWhitespace();
    }
    if (!opts.containsKey('other')) fail('missing "other"');
    return opts;
  }

  Part argument(bool inPlural) {
    skipWhitespace();
    final name = ident();
    skipWhitespace();
    if (i < source.length && source[i] == '}') {
      i++;
      return ArgPart(name);
    }
    if (i >= source.length || source[i] != ',') fail('expected "," or "}"');
    i++;
    skipWhitespace();
    final type = ident();
    skipWhitespace();
    if (type == 'number') {
      if (i >= source.length || source[i] != '}') fail('expected "}"');
      i++;
      return ArgPart(name, number: true);
    }
    if (i >= source.length || source[i] != ',') fail('expected ","');
    i++;
    skipWhitespace();
    if (type == 'plural') {
      var offset = 0;
      final match = _offset.firstMatch(source.substring(i));
      if (match != null) {
        offset = int.parse(match.group(1)!);
        i += match.group(0)!.length;
      }
      final opts = options(true);
      i++;
      return PluralPart(name, offset, opts);
    }
    if (type == 'select') {
      final opts = options(inPlural);
      i++;
      return SelectPart(name, opts);
    }
    fail('unknown type "$type"');
  }
}

final Map<String, List<Part>> _parsed = <String, List<Part>>{};

/// The parsed form, cached per message. A malformed message renders as its raw
/// text.
List<Part> compile(String message) => _parsed.putIfAbsent(message, () {
  try {
    return parseMessage(message);
  } on MessageSyntaxError {
    return <Part>[TextPart(message)];
  }
});

final Map<String, intl.NumberFormat> _numberFormats =
    <String, intl.NumberFormat>{};

/// A number with the locale's digit grouping.
String formatNumberIn(String locale, num n) => _numberFormats
    .putIfAbsent(locale, () => intl.NumberFormat.decimalPattern(locale))
    .format(n);

/// The CLDR plural category of [count] in [locale]. `intl` keeps the rules
/// behind `pluralLogic`, which is also what its own messages use.
String _pluralCategory(String locale, int count) {
  try {
    return intl.Intl.pluralLogic<String>(
      count,
      locale: locale,
      zero: 'zero',
      one: 'one',
      two: 'two',
      few: 'few',
      many: 'many',
      other: 'other',
    );
  } on Object {
    return 'other';
  }
}

typedef Values = Map<String, Object?>;
typedef TagFn<R> = R Function(List<R> children);

/// Formats parsed parts. `tags` renders a tagged stretch; without it a tag's
/// children are written as plain text. Values that are not strings or numbers
/// are passed through, so a rich message can carry widgets.
List<Object> render(
  List<Part> parts,
  Values values,
  String locale, {
  Map<String, TagFn<Object>>? tags,
  int? hash,
}) {
  final out = <Object>[];
  void push(Object v) {
    if (v is String && out.isNotEmpty && out.last is String) {
      out[out.length - 1] = (out.last as String) + v;
    } else {
      out.add(v);
    }
  }

  for (final part in parts) {
    switch (part) {
      case TextPart():
        push(part.text);
      case HashPart():
        push(hash == null ? '#' : formatNumberIn(locale, hash));
      case ArgPart():
        final value = values[part.name];
        if (value == null) {
          push('{${part.name}}');
        } else if (value is num) {
          push(part.number ? formatNumberIn(locale, value) : '$value');
        } else {
          push(value.toString());
        }
      case PluralPart():
        final n = (values[part.name] as num?)?.toInt() ?? 0;
        final count = n - part.offset;
        final chosen =
            part.options['=$n'] ??
            part.options[_pluralCategory(locale, count)] ??
            part.options['other']!;
        for (final v in render(
          chosen,
          values,
          locale,
          tags: tags,
          hash: count,
        )) {
          push(v);
        }
      case SelectPart():
        final chosen =
            part.options['${values[part.name]}'] ?? part.options['other']!;
        for (final v in render(
          chosen,
          values,
          locale,
          tags: tags,
          hash: hash,
        )) {
          push(v);
        }
      case TagPart():
        final inner = render(
          part.children,
          values,
          locale,
          tags: tags,
          hash: hash,
        );
        final fn = tags?[part.name];
        if (fn != null) {
          push(fn(inner));
        } else {
          for (final v in inner) {
            push(v);
          }
        }
    }
  }
  return out;
}

/// Formats a message to a string.
String formatMessage(String message, Values values, String locale) =>
    render(compile(message), values, locale).join();

/// The names a message uses: placeholders, plural and select arguments and
/// tags, for the catalog check.
({List<String> args, List<String> tags, Map<String, List<String>> plurals})
messageShape(String message) {
  final args = <String>{};
  final tags = <String>{};
  final plurals = <String, Set<String>>{};
  void walk(List<Part> parts) {
    for (final part in parts) {
      switch (part) {
        case ArgPart():
          args.add(part.name);
        case TagPart():
          tags.add(part.name);
          walk(part.children);
        case PluralPart():
          args.add(part.name);
          plurals
              .putIfAbsent(part.name, () => <String>{})
              .addAll(part.options.keys);
          for (final option in part.options.values) {
            walk(option);
          }
        case SelectPart():
          args.add(part.name);
          for (final option in part.options.values) {
            walk(option);
          }
        default:
          break;
      }
    }
  }

  walk(parseMessage(message));
  return (
    args: args.toList()..sort(),
    tags: tags.toList()..sort(),
    plurals: {
      for (final entry in plurals.entries)
        entry.key: entry.value.toList()..sort(),
    },
  );
}
