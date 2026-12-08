import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';

/// The app uses the `material_ui` package, which has its own
/// `MaterialLocalizations` type. Flutter's `GlobalMaterialLocalizations`
/// provides the Flutter type, not this one, so a non-English locale left
/// `MaterialLocalizations.of(context)` null and every `TextField` threw.
///
/// Use the delegates that package ships, and keep the app's own strings first.
const List<LocalizationsDelegate<dynamic>> odotLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];

const List<Locale> odotSupportedLocales = AppLocalizations.supportedLocales;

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
