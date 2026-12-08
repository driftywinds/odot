// Locale resolution, ported from `web/src/lib/i18n/locale.ts` at OpenTodo
// v1.17.2: which shipped language a preference means, the locale handed to
// Intl (the language with the device's region where it matches, so de-CH stays
// de-CH), and the language list for quick add with the interface language first.
import 'locales.dart';

String _primary(String tag) => tag.toLowerCase().split(RegExp('[-_]')).first;

List<String> _partsOf(String tag) => tag
    .toLowerCase()
    .split(RegExp('[-_]'))
    .where((part) => part.isNotEmpty)
    .toList();

/// Simplified Chinese, by script and region. Traditional tags and unknown
/// regions are not simplified, so a later Traditional catalog does not inherit
/// people who were shown the wrong script.
bool isSimplifiedChineseTag(String tag) {
  final parts = _partsOf(tag);
  if (parts.isEmpty || parts.first != 'zh') return false;
  if (parts.contains('hant')) return false;
  if (parts.length > 1 && const ['tw', 'hk', 'mo'].contains(parts[1])) {
    return false;
  }
  if (parts.contains('hans') || parts.length == 1) return true;
  return parts[1] == 'cn' || parts[1] == 'sg';
}

/// The shipped language a preference resolves to: the chosen one, else the
/// first shipped device language, else English.
String resolveLanguage(String? pref, [List<String> device = const []]) {
  if (pref != null && pref != 'system' && isShipped(pref)) return pref;
  for (final tag in device) {
    if (_primary(tag) == 'zh') {
      if (isShipped('zh') && isSimplifiedChineseTag(tag)) return 'zh';
      continue;
    }
    final p = _primary(tag);
    if (isShipped(p)) return p;
  }
  return 'en';
}

/// The locale for Intl. With `system` it is the device's first language;
/// otherwise the chosen language with the region of the first device entry in
/// that language, else the bare language.
String intlLocale(String? pref, [List<String> device = const []]) {
  String? usable(String? tag) {
    if (tag == null || tag.isEmpty) return null;
    final parts = _partsOf(tag);
    if (parts.isEmpty) return null;
    // BCP 47: language[-script][-region]; drop anything else.
    final out = <String>[parts.first];
    for (final part in parts.skip(1)) {
      if (part.length == 2) {
        out.add(part.toUpperCase());
      } else if (part.length == 4) {
        out.add(part[0].toUpperCase() + part.substring(1));
      }
    }
    return out.join('-');
  }

  final first = device.isEmpty ? null : device.first;
  if (pref == 'zh') {
    for (final tag in device) {
      if (isSimplifiedChineseTag(tag)) return usable(tag) ?? 'zh';
    }
    return usable(first) ?? 'en';
  }
  if (pref == null || pref == 'system' || !isShipped(pref)) {
    return usable(first) ?? 'en';
  }
  for (final tag in device) {
    if (_primary(tag) == pref) return usable(tag) ?? pref;
  }
  return pref;
}

/// The languages quick add considers: the interface language first when one is
/// chosen, then the device's. The device's own quick-add list still wins
/// (`quickadd/settings.dart`).
List<String> preferredLanguages(
  String? pref, [
  List<String> device = const [],
]) {
  final chosen = pref != null && pref != 'system' && isShipped(pref)
      ? <String>[pref]
      : <String>[];
  return <String>[...chosen, ...device];
}
