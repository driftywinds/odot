import 'package:material_ui/material_ui.dart';

import 'i18n/catalog.dart';
import 'i18n/locales.dart' show shipped;

/// The locales the interface has: the languages OpenTodo ships and Odot reuses
/// (`lib/src/i18n/locales.dart`), so Material's own labels — the date picker,
/// the text selection toolbar, the back button tooltip — are in the same
/// language as the app's text.
///
/// The app's own strings do not go through `Localizations`: they come from
/// `t()` in `lib/src/i18n`, which is OpenTodo's runtime. This list only keeps
/// `material_ui` from answering in English inside a German screen.
///
/// The app uses the `material_ui` package, which has its own
/// `MaterialLocalizations` type. Flutter's `GlobalMaterialLocalizations`
/// provides the Flutter type, not this one, so a non-English locale left
/// `MaterialLocalizations.of(context)` null and every `TextField` threw. Use the
/// delegates that package ships.
const List<LocalizationsDelegate<dynamic>> odotLocalizationsDelegates =
    GlobalMaterialLocalizations.delegates;

final List<Locale> odotSupportedLocales = <Locale>[
  for (final language in shipped) Locale(language.code),
];

/// The locale `MaterialApp` builds in: the language `t()` answers in, which is
/// the language OpenTodo's resolution picked for this device.
Locale odotLocale() => Locale(currentLanguage);

/// Unsupported system languages fall back to English rather than to whichever
/// translation happens to be first in the list.
Locale odotResolveLocale(List<Locale>? locales, Iterable<Locale> supported) {
  final wanted = locales ?? const <Locale>[];
  for (final locale in wanted) {
    for (final candidate in supported) {
      if (candidate.languageCode == locale.languageCode) return candidate;
    }
  }
  return const Locale('en');
}
