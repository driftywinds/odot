// Brings the interface language up before the first frame, for every entry
// point: the app itself and the four Android activities that start their own
// Flutter engine (quick add, the reminder sheet, the task sheet, the widget's
// check mark).
//
// The runtime is a port of OpenTodo's own (`lib/src/i18n`), so this file only
// reads the device preference it already mirrors and hands the platform's
// languages to it.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:intl/intl.dart' as intl;
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';

/// Reads the device languages, the mirrored preference and the catalog for it.
///
/// Called from every `main` before `runApp`. Failures leave the app in English:
/// a language must never stop the app from starting.
Future<void> bootInterfaceLanguage() async {
  final languages = <String>[
    for (final locale in PlatformDispatcher.instance.locales) locale.toString(),
  ];
  deviceLanguages = languages.isEmpty
      ? const <String>['en']
      : List<String>.unmodifiable(languages);
  try {
    final prefs = await SharedPreferences.getInstance();
    mirroredLanguagePreference = prefs.getString(languagePreferenceKey);
  } on Object {
    mirroredLanguagePreference = null;
  }
  await bootLanguage();
  _applyIntlLocale();
}

/// Intl's default locale, so the date and number formats that do not pass one
/// follow the interface language instead of `en_US`.
void _applyIntlLocale() {
  intl.Intl.defaultLocale = currentLocale;
}

/// Points Intl at the language just chosen. Called after a language change.
void applyInterfaceLocale() => _applyIntlLocale();
