// The shipped interface languages, ported from
// `web/src/locales/index.ts` at OpenTodo v1.17.2, with Russian from v1.25.1.
//
// English is the source text in the code; every other language has a catalog
// `locales/<code>.json` beside this file, copied from the OpenTodo web app. A
// code that is not listed here is not offered in Settings.
//
// An entry with `community: true` is a community language upstream: at least
// 90 % translated, listed after the maintained languages, with missing text in
// English.
class ShippedLanguage {
  const ShippedLanguage(this.code, this.name, {this.community = false});

  final String code;

  /// The language's name in the language itself ("Deutsch").
  final String name;

  /// A community translation rather than a maintained one.
  final bool community;
}

const List<ShippedLanguage> shipped = <ShippedLanguage>[
  ShippedLanguage('en', 'English'),
  ShippedLanguage('de', 'Deutsch'),
  ShippedLanguage('fr', 'Français'),
  ShippedLanguage('es', 'Español'),
  ShippedLanguage('it', 'Italiano'),
  ShippedLanguage('pt', 'Português'),
  ShippedLanguage('zh', '简体中文'),
  ShippedLanguage('nl', 'Nederlands'),
  ShippedLanguage('tr', 'Türkçe'),
  ShippedLanguage('pl', 'Polski'),
  ShippedLanguage('ru', 'Русский', community: true),
];

bool isShipped(String? code) => shipped.any((l) => l.code == code);

/// A language's name written in that language ("Deutsch").
String nativeName(String code) => _find(code)?.name ?? code;

/// A shipped language's own name for any code, or the code itself.
String languageName(String code) => _find(code)?.name ?? code;

/// Whether a language is a community translation rather than a maintained one.
bool isCommunity(String code) => _find(code)?.community ?? false;

/// The shipped language codes, most common first: what quick add and the
/// language list use.
const List<String> shippedCodes = <String>[
  'en',
  'de',
  'fr',
  'es',
  'it',
  'pt',
  'zh',
  'nl',
  'tr',
  'pl',
  'ru',
];

ShippedLanguage? _find(String code) {
  for (final language in shipped) {
    if (language.code == code) return language;
  }
  return null;
}
