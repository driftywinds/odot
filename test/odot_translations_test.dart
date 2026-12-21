import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/i18n/i18n.dart';
import 'package:odot/src/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Catalog readMessages(String code) =>
    (jsonDecode(File('lib/src/i18n/odot/$code.json').readAsStringSync()) as Map)
        .cast<String, String>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    deviceLanguages = ['en-US'];
    await applyLanguagePreference('system');
    await applyInterfaceLocale();
  });

  test('Odot translations retain message IDs and placeholders', () {
    final source = readMessages('en');
    for (final language in shipped) {
      final messages = readMessages(language.code);
      for (final entry in messages.entries) {
        final key = entry.key;
        final where = '${language.code}: $key';
        expect(source[key], key, reason: where);
        expect(entry.value.trim(), isNotEmpty, reason: where);
        final before = messageShape(key);
        final after = messageShape(entry.value);
        expect(after.args.toSet(), before.args.toSet(), reason: where);
        expect(after.tags.toSet(), before.tags.toSet(), reason: where);
        expect(
          after.plurals.keys.toSet(),
          before.plurals.keys.toSet(),
          reason: where,
        );
      }
    }
  });

  test(
    'Your data has translated local and connected copy in every language',
    () async {
      for (final language in shipped.where((l) => l.code != 'en')) {
        final messages = await fetchCatalog(language.code);
        for (final key in [
          'Your data',
          'Back up local data',
          'Back up this device',
          'No server copy exists. Keep this file somewhere safe.',
          'A local JSON copy, separate from the server export',
          'Restore from backup',
          'Replaces the local replica with a backup file',
          'Export your account',
          'ZIP with attachments, or a JSON document',
          'Odot local backup',
          'Keep this file somewhere safe. It is not encrypted by Odot.',
          'Everything currently on this device will be replaced by the backup.',
          'Restore this backup?',
          'Backup created. Store it somewhere safe.',
          'Backup failed: {v0}',
          'Restore failed: {v0}',
          'Restored {v0} fields from the backup.',
          '{received} KB of {total} KB',
        ]) {
          expect(messages[key], isNotEmpty, reason: '${language.code}: $key');
          expect(messages[key], isNot(key), reason: '${language.code}: $key');
        }
      }
    },
  );

  test(
    'every language loads settings, task and navigation strings from assets',
    () async {
      for (final language in shipped.where((l) => l.code != 'en')) {
        final messages = await fetchCatalog(language.code);
        for (final key in [
          'Settings',
          'Language',
          'Experimental',
          'Today',
          'Task row',
          'Undo',
          'System ({language})',
        ]) {
          expect(messages[key], isNotEmpty, reason: '${language.code}: $key');
        }
        applyCatalog(language.code, language.code, messages);
        const title = 'My {v0} #1 <test>';
        expect(t('Completed “{v0}”', {'v0': title}), contains(title));
        expect(t('Unknown Odot label'), 'Unknown Odot label');
      }
    },
  );

  test('explicit selection survives a device language change and System follows it', () async {
    deviceLanguages = ['en-US'];
    await applyLanguagePreference('zh');
    expect(t('Task row'), '任务行');
    expect(currentLocale, 'zh');
    await updateDeviceLanguages(['fr-FR']);
    expect(currentLanguage, 'zh');
    expect(languageOptions()['system'], contains('Français'));
    await applyLanguagePreference('system');
    expect(currentLanguage, 'fr');
    await updateDeviceLanguages(['de-DE']);
    expect(currentLanguage, 'de');
    expect(t('Settings'), 'Einstellungen');
  });

  test(
    'Russian follows the device and can also be selected explicitly',
    () async {
      expect(shippedCodes, contains('ru'));
      expect(nativeName('ru'), 'Русский');
      deviceLanguages = ['ru-RU'];
      await applyLanguagePreference('system');
      expect(currentLanguage, 'ru');
      expect(t('Settings'), 'Настройки');
      expect(t('Your data'), 'Ваши данные');
      await updateDeviceLanguages(['en-US']);
      expect(t('Settings'), 'Settings');
      await applyLanguagePreference('ru');
      expect(t('Experimental'), 'Экспериментально');
      expect(
        t('{received} KB of {total} KB', {'received': 2, 'total': 5}),
        '2 КБ из 5 КБ',
      );
      expect(languageOptions()['system'], contains('English'));
    },
  );

  test('recovery and reply counts use complete translated messages', () async {
    for (final language in shipped.where((l) => l.code != 'en')) {
      await applyLanguagePreference(language.code);
      for (final key in [
        'Recovery codes remaining: {count}.',
        'Pending replies: {count}',
      ]) {
        for (final count in [0, 1, 2, 11, 21]) {
          final text = t(key, {'count': count});
          expect(text, contains('$count'));
          expect(text, isNot(contains(key.split(':').first)));
        }
      }
    }
  });

  testWidgets(
    'picker keeps Experimental and offers English independently of System',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      deviceLanguages = ['en-US'];
      await tester.runAsync(() => state.setLanguage('zh'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LanguageRow(state: state)),
        ),
      );
      expect(find.text('实验性'), findsOneWidget);
      await tester.tap(find.text('语言'));
      await tester.pumpAndSettle();
      expect(find.text('跟随系统（English）'), findsOneWidget);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(state.languageChoice, 'en');
      expect(find.text('Experimental'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(t('Task row'), 'Task row');
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );
}
