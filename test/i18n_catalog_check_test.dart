import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/i18n/format.dart';

/// The check OpenTodo runs on its own catalogues, against the copies Odot
/// ships: every translated message must parse with the same placeholders, tags
/// and plural arguments as the English source text, and keep every plural
/// category the language needs.
void main() {
  // English is the source text, so a message's English is its key: the checks
  // compare each translation against that key, as OpenTodo's i18n-check does.
  final languages = <String>[
    'de',
    'es',
    'fr',
    'it',
    'nl',
    'pl',
    'pt',
    'ru',
    'tr',
    'zh',
  ];

  test('every translated message parses', () {
    final broken = <String>[];
    for (final language in languages) {
      final catalog = _load(language);
      for (final entry in catalog.entries) {
        try {
          messageShape(entry.value);
        } on MessageSyntaxError {
          broken.add('$language: ${entry.value}');
        }
      }
    }
    expect(broken, isEmpty, reason: broken.take(5).join('\n'));
  });

  test('translations keep their placeholders and plural arguments', () {
    final mismatched = <String>[];
    for (final language in languages) {
      final catalog = _load(language);
      for (final entry in catalog.entries) {
        final source = messageShape(entry.key);
        final translated = messageShape(entry.value);
        if (!_sameList(source.args, translated.args)) {
          mismatched.add('$language arg ${entry.key}');
        }
        if (!_sameList(source.tags, translated.tags)) {
          mismatched.add('$language tag ${entry.key}');
        }
        for (final plural in source.plurals.keys) {
          if (!translated.plurals.containsKey(plural)) {
            mismatched.add('$language plural $plural in ${entry.key}');
          }
        }
      }
    }
    expect(mismatched, isEmpty, reason: mismatched.take(5).join('\n'));
  });

  test('a plural translation keeps an "other" branch', () {
    final missing = <String>[];
    for (final language in languages) {
      final catalog = _load(language);
      for (final entry in catalog.entries) {
        final shape = messageShape(entry.value);
        for (final categories in shape.plurals.values) {
          if (!categories.contains('other')) {
            missing.add('$language: ${entry.value}');
          }
        }
      }
    }
    expect(missing, isEmpty, reason: missing.take(5).join('\n'));
  });

  test('the messages the app itself uses are translated', () {
    const used = <String>[
      'Today',
      'Tomorrow',
      'Yesterday',
      'Inbox',
      'Upcoming',
      'Search',
      'Add task',
      'Settings',
      'Your tasks, your server.',
    ];
    for (final language in languages) {
      final catalog = _load(language);
      for (final message in used) {
        expect(
          catalog[message],
          isNotNull,
          reason: '$language is missing "$message"',
        );
      }
    }
    expect(_load('de')['Today'], 'Heute');
  });
}

Map<String, String> _load(String code) => (jsonDecode(
  File('lib/src/i18n/locales/$code.json').readAsStringSync(),
) as Map).cast<String, String>();

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
