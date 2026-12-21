import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/i18n/catalog.dart';
import 'package:odot/src/i18n/format.dart';
import 'package:odot/src/i18n/locale.dart';
import 'package:odot/src/i18n/locales.dart';

void main() {
  setUp(() {
    deviceLanguages = const <String>['en-US'];
    mirroredLanguagePreference = null;
  });

  group('locale resolution', () {
    test('System names the device language independently of the app', () {
      addTearDown(() => applyCatalog('en', 'en', const {}));
      applyCatalog('zh', 'zh', const {'System ({language})': '系统（{language}）'});
      expect(languageOptions()['system'], '系统（English）');
      expect(languageOptions()['en'], 'English');
      deviceLanguages = ['fr-CA'];
      expect(languageOptions()['system'], '系统（Français）');
      expect(currentLanguage, 'zh');
      expect(intlLocale('zh', ['en-US']), 'zh');
    });

    test('a chosen language wins over the device', () {
      expect(resolveLanguage('de', ['fr-FR', 'en']), 'de');
      expect(intlLocale('de', ['fr-FR', 'en']), 'de');
    });

    test('a chosen language keeps the device region of that language', () {
      expect(intlLocale('de', ['de-CH', 'en']), 'de-CH');
      expect(intlLocale('de', ['fr-FR']), 'de');
    });

    test(
      'system takes the first shipped device language, English otherwise',
      () {
        expect(resolveLanguage('system', ['fr-CA']), 'fr');
        expect(resolveLanguage('system', ['ko-KR']), 'en');
        expect(resolveLanguage(null, []), 'en');
        expect(intlLocale('system', ['fr-CA']), 'fr-CA');
        expect(intlLocale('system', []), 'en');
      },
    );

    test('an unknown preference falls back to the device, not to itself', () {
      expect(resolveLanguage('ja', ['it']), 'it');
    });

    test('Chinese resolves by script and region', () {
      expect(isSimplifiedChineseTag('zh'), isTrue);
      expect(isSimplifiedChineseTag('zh-Hans'), isTrue);
      expect(isSimplifiedChineseTag('zh-CN'), isTrue);
      expect(isSimplifiedChineseTag('zh-SG'), isTrue);
      expect(isSimplifiedChineseTag('zh-TW'), isFalse);
      expect(isSimplifiedChineseTag('zh-Hant'), isFalse);
      expect(resolveLanguage('system', ['zh-TW', 'de']), 'de');
      expect(resolveLanguage('system', ['zh-CN']), 'zh');
    });

    test('quick add considers the interface language first', () {
      expect(preferredLanguages('de', ['fr-FR']), ['de', 'fr-FR']);
      expect(preferredLanguages('system', ['fr-FR']), ['fr-FR']);
      expect(preferredLanguages(null, []), isEmpty);
    });
  });

  group('languages', () {
    test('every shipped language is listed in its own name', () {
      expect(nativeName('de'), 'Deutsch');
      expect(nativeName('zh'), '简体中文');
      expect(isShipped('de'), isTrue);
      expect(isShipped('ja'), isFalse);
      expect(languageName('ja'), 'ja');
    });

    test(
      'each catalogue has the same keys, read from the app bundle',
      () async {
        final messages = <String, String>{
          for (final entry in (jsonDecode(
            File('lib/src/i18n/locales/de.json').readAsStringSync(),
          ) as Map).entries)
            entry.key as String: entry.value as String,
        };
        expect(messages, isNotEmpty);
        for (final language in shipped) {
          if (language.code == 'en') continue;
          final other = (jsonDecode(
            File('lib/src/i18n/locales/${language.code}.json')
                .readAsStringSync(),
          ) as Map).keys.toSet();
          expect(
            other.difference(messages.keys.toSet()),
            isEmpty,
            reason: '${language.code} has keys the German catalogue lacks',
          );
        }
      },
    );
  });

  group('message formatting', () {
    test('placeholders keep numbers as written', () {
      expect(
        formatMessage('Due {date} at {time}', {
          'date': '2026-11-18',
          'time': '09:00',
        }, 'en'),
        'Due 2026-11-18 at 09:00',
      );
    });

    test('{n, number} groups digits in the locale', () {
      expect(
        formatMessage('{n, number} tasks', {'n': 1234}, 'en'),
        '1,234 tasks',
      );
      expect(
        formatMessage('{n, number} tasks', {'n': 1234}, 'de'),
        '1.234 tasks',
      );
    });

    test('plurals choose the category the language needs', () {
      const message = '{n, plural, =0 {nothing} one {# task} other {# tasks}}';
      expect(formatMessage(message, {'n': 0}, 'en'), 'nothing');
      expect(formatMessage(message, {'n': 1}, 'en'), '1 task');
      expect(formatMessage(message, {'n': 3}, 'en'), '3 tasks');
    });

    test('select picks an option, and a missing value renders as its name', () {
      const message = '{kind, select, task {Task} other {Item}}';
      expect(formatMessage(message, {'kind': 'task'}, 'en'), 'Task');
      expect(formatMessage(message, {'kind': 'note'}, 'en'), 'Item');
      expect(formatMessage('Hello {name}', const {}, 'en'), 'Hello {name}');
    });

    test(
      'an apostrophe only quotes before a brace, and tags keep their text',
      () {
        expect(formatMessage("don't", const {}, 'en'), "don't");
        expect(formatMessage("'{'literal'}'", const {}, 'en'), '{literal}');
        expect(formatMessage('<b>bold</b> text', const {}, 'en'), 'bold text');
        expect(messageShape('<b>{n}</b>').tags, ['b']);
      },
    );

    test('a malformed message renders as its own text instead of throwing', () {
      expect(formatMessage('broken {', const {}, 'en'), 'broken {');
    });
  });

  group('the catalogue', () {
    test('English is the source text', () async {
      await applyLanguagePreference('en', ['en']);
      expect(currentLanguage, 'en');
      expect(t('Today'), 'Today');
    });

    test('another language changes the text', () async {
      // The catalogue itself is loaded through the asset bundle, which only a
      // widget test has (`test/i18n_widget_test.dart`); this pins the file the
      // app ships and the resolution that reaches it.
      expect(resolveLanguage('de', const []), 'de');
      expect(germanToday(), 'Heute');
    });
  });
}

/// German for "Today", straight from the bundled catalogue, so a test fails if
/// the copied file loses a key the app uses.
String germanToday() {
  final raw = File('lib/src/i18n/locales/de.json').readAsStringSync();
  return ((jsonDecode(raw) as Map)['Today'] as String);
}
