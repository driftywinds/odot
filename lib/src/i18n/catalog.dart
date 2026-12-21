// The message layer, ported from `web/src/lib/i18n/catalog.ts` at OpenTodo
// v1.17.2.
//
// The English source text is the message id: `t('Snooze 10 min')`. English needs
// no catalog; every other shipped language is one JSON file in `locales/`,
// copied from the OpenTodo web app, that is loaded only when chosen. One
// catalog is kept in memory; an entry that is missing falls back to the English
// source text.
//
// The catalog is not a Flutter `InheritedWidget`, so code without a
// `BuildContext` (the widget snapshot, the reminder planner) can call [t] too.
// Widgets that must repaint on a language change sit under [AppLanguage].
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'errors.dart';
import 'format.dart';
import 'locale.dart';
import 'locales.dart';

typedef Catalog = Map<String, String>;

/// The device preference key, the same one `AppearanceController` reads.
const String languagePreferenceKey = 'ui.language';

String _preference = 'system';
String _language = 'en';
String _locale = 'en';
Catalog _catalog = const <String, String>{};
Future<void>? _pending;
int _request = 0;

/// The stored preference last applied on this device: 'system' or a shipped
/// code.
String get currentPreference => _preference;

/// The language whose catalog is active.
String get currentLanguage => _language;

/// The BCP 47 locale for Intl (the language with the device's region where it
/// matches).
String get currentLocale => _locale;

/// Bumped on every language change.
final ValueNotifier<int> languageVersion = ValueNotifier<int>(0);

/// The device's preferred languages, most preferred first. Set once at
/// start-up from the platform, and again by a widget test.
List<String> deviceLanguages = const <String>['en'];

/// System follows Android's language list even while a manual override is active.
Map<String, String> languageOptions() => {
  'system': t('System ({language})', {
    'language': nativeName(resolveLanguage('system', deviceLanguages)),
  }),
  for (final language in shipped) language.code: language.name,
};

/// The preference the last run applied, read from the device store before the
/// first frame so the booting language is the one that was chosen.
String? mirroredLanguagePreference;

/// Fetches a catalog without applying it. English resolves to the empty map.
Future<Catalog> fetchCatalog(String code) async {
  if (code == 'en') return const <String, String>{};
  if (!isShipped(code)) throw StateError('no catalog for $code');
  final files = await Future.wait([
    for (final folder in ['locales', 'odot'])
      rootBundle.loadString('lib/src/i18n/$folder/$code.json'),
  ]);
  // Keep upstream imports independent. A contributor's Odot wording wins.
  return {
    for (final raw in files) ...(jsonDecode(raw) as Map).cast<String, String>(),
  };
}

/// Makes a catalog active and notifies listeners.
void applyCatalog(String code, String intlLocale, Catalog entries) {
  _language = code;
  _locale = intlLocale;
  _catalog = entries;
  languageVersion.value++;
}

/// Loads and applies a language. Keeps the current language when the catalog
/// cannot be loaded.
Future<void> loadLanguage(String code, [String? intlLocaleValue]) async {
  final request = ++_request;
  final wanted = intlLocaleValue ?? code;
  if (code == _language &&
      wanted == _locale &&
      (code == 'en' || _catalog.isNotEmpty)) {
    return;
  }
  final load = fetchCatalog(code).then((entries) {
    if (request == _request) applyCatalog(code, wanted, entries);
  });
  _pending = load;
  await load;
}

/// Applies a stored preference ('system' or a shipped code): loads the catalog
/// it resolves to, then makes it active. Ported from `applyLanguagePreference`.
Future<void> applyLanguagePreference(
  String pref, [
  List<String>? device,
]) async {
  _preference = pref;
  final languages = device ?? deviceLanguages;
  final code = resolveLanguage(pref, languages);
  final locale = intlLocale(pref, languages);
  try {
    await loadLanguage(code, locale);
  } on Object {
    // No catalog (or no asset bundle yet, as in a widget test): stay in the
    // current language, as the web app does.
    _preference = pref;
  }
}

/// First paint: the language last applied on this device, else the device's.
Future<void> bootLanguage() async {
  final mirrored = mirroredLanguagePreference;
  await applyLanguagePreference(
    mirrored == null || mirrored.isEmpty ? 'system' : mirrored,
  );
}

/// Awaits a catalog still being loaded, so the first frame after a language
/// change already uses it.
Future<void> settleLanguage() async {
  final pending = _pending;
  if (pending != null) {
    try {
      await pending;
    } on Object {
      // The failure is reported where the language was applied.
    }
  }
}

/// The translation of a source message in the active catalog, or the source
/// itself.
String _lookup(String message, String? context) {
  if (_language == 'en') return message;
  return (context == null ? null : _catalog['$message|$context']) ??
      _catalog[message] ??
      message;
}

final RegExp _needsFormatting = RegExp(r"[{'<#]");

/// Translates and formats a message: `t('Delete {name}?', {'name': name})`.
String t(String message, [Values? values]) {
  final text = _lookup(message, values?['context'] as String?);
  if (values == null && !_needsFormatting.hasMatch(text)) return text;
  return formatMessage(text, values ?? const <String, Object?>{}, _locale);
}

/// The same message with tags rendered by functions; without a renderer the
/// tags' children are written as plain text.
List<Object> tRich(
  String message,
  Values values, {
  Map<String, TagFn<Object>>? tags,
}) => render(compile(_lookup(message, null)), values, _locale, tags: tags);

/// Marks a message for extraction without translating it yet, for text defined
/// at module level and translated where it is shown.
String msg(String message) => message;

/// A label table read through [t] on every access, so it follows the active
/// language.
Map<K, String> translatedMap<K extends String>(Map<K, String> source) =>
    _TranslatedMap<K>(source);

/// "a, b and c" in the active language.
String formatList(List<String> items, {bool oxford = false}) {
  if (items.length <= 1) return items.join();
  if (items.length == 2) return '${items[0]} and ${items[1]}';
  final head = items.sublist(0, items.length - 1).join(', ');
  return '$head${oxford ? ',' : ''} and ${items.last}';
}

/// A count or number with the active language's digit grouping.
String formatNumber(num n) => formatNumberIn(_locale, n);

/// The message to show for a server error: the server's own text in English or
/// for an unknown code, else the translated message for the code.
String errorMessage(String? code, String? fallback) {
  final detail = fallback ?? '';
  if (_language == 'en' || code == null || code.isEmpty) return detail;
  final source = errorMessages[code];
  return source == null
      ? detail
      : t(source, <String, Object?>{'detail': detail});
}

class _TranslatedMap<K extends String> extends MapBase<K, String> {
  _TranslatedMap(this._source);
  final Map<K, String> _source;

  @override
  String? operator [](Object? key) {
    final source = _source[key];
    return source == null ? null : t(source);
  }

  @override
  void operator []=(K key, String value) => _source[key] = value;

  @override
  void clear() => _source.clear();

  @override
  Iterable<K> get keys => _source.keys;

  @override
  String? remove(Object? key) => _source.remove(key);
}
