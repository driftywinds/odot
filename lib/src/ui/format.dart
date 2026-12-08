import 'package:intl/intl.dart';

import '../i18n/catalog.dart' as i18n;

/// Whole days from [today] to [date], both `YYYY-MM-DD`; negative when [date]
/// is in the past. Null when either does not parse.
int? daysBetween(String today, String date) {
  final a = DateTime.tryParse(today);
  final b = DateTime.tryParse(date);
  if (a == null || b == null) return null;
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// A date the way a person says it: Today, Tomorrow, Yesterday, a weekday for
/// the coming week, otherwise "Nov 23" (with the year when it is not this one).
///
/// The words and the month and weekday names follow the interface language: the
/// locale is the one the app resolved (`i18n.currentLocale`), so a German app
/// says "Morgen · 23. Nov", not "23 Nov".
String friendlyDate(String date, String today) {
  final days = daysBetween(today, date);
  final parsed = DateTime.tryParse(date);
  if (days == null || parsed == null) return date;
  if (days == 0) return i18n.t('Today');
  if (days == 1) return i18n.t('Tomorrow');
  if (days == -1) return i18n.t('Yesterday');
  if (days > 1 && days < 7) {
    return _format(parsed, (locale) => DateFormat.E(locale));
  }
  final sameYear = parsed.year == DateTime.parse(today).year;
  return _format(
    parsed,
    (locale) => sameYear ? DateFormat.MMMd(locale) : DateFormat.yMMMd(locale),
  );
}

/// Formats in the interface language's locale, falling back to Intl's default
/// (English in a plain test) when the symbols for that locale are not loaded.
///
/// The app loads them at start-up (`lib/src/i18n/boot.dart`), but a widget can
/// be built before that has finished — a cold popup, or a test that pumps one —
/// and a missing month name must not throw inside a build.
String _format(DateTime date, DateFormat Function(String? locale) pattern) {
  final locale = i18n.currentLocale;
  try {
    return pattern(locale).format(date);
  } on Object catch (error) {
    if (error.runtimeType.toString() != 'LocaleDataException') rethrow;
    return pattern(Intl.defaultLocale).format(date);
  }
}

/// A server version with exactly one leading `v`: `1.7.0` and `v1.7.0` both
/// read as `v1.7.0`, so a version field that already carries the prefix never
/// becomes `vv1.7.0`.
String serverVersionLabel(String? version) {
  final value = version?.trim() ?? '';
  if (value.isEmpty) return '?';
  return value.startsWith('v') ? value : 'v$value';
}

/// Minutes as "45m", "2h" or "1h 30m".
String durationLabel(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}

/// "Wednesday, 18 November" for the header under a view's title, in the
/// interface language: weekday and month names from the locale, the day as a
/// number.
String longToday(DateTime now) =>
    _format(now, (locale) => DateFormat.MMMMEEEEd(locale));
