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

import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:intl/intl.dart' as intl;
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';

/// Reads the device languages, the mirrored preference and the catalog for it.
///
/// Called from every `main` before `runApp`. Failures leave the app in English:
/// a language must never stop the app from starting.
Future<void> bootInterfaceLanguage() async {
  // Only the configured languages, not every locale in the world: the app
  // formats dates with one of them and English.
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
  await initializeDateFormattingIn(currentLocale);
  _applyIntlLocale();
}

final Set<String> _datesReady = <String>{};

Future<void> updateDeviceLanguages(List<String> tags) async {
  deviceLanguages = tags.isEmpty ? const ['en'] : List.unmodifiable(tags);
  final version = languageVersion.value;
  await applyLanguagePreference(currentPreference);
  await applyInterfaceLocale();
  if (languageVersion.value == version) languageVersion.value++;
}

/// Loads `intl`'s date symbols for [locale] once, so a `DateFormat` in that
/// locale does not throw `LocaleDataException`.
Future<void> initializeDateFormattingIn(String locale) async {
  if (!_datesReady.add(locale)) return;
  try {
    await initializeDateFormatting(locale);
  } on Object {
    // A missing symbol set only means English month names.
  }
}

/// Intl's default locale, so the date and number formats that do not pass one
/// follow the interface language instead of `en_US`.
void _applyIntlLocale() {
  intl.Intl.defaultLocale = currentLocale;
}

/// Points Intl at the language just chosen, and loads its date symbols. Called
/// after a language change.
Future<void> applyInterfaceLocale() async {
  await initializeDateFormattingIn(currentLocale);
  _applyIntlLocale();
}
