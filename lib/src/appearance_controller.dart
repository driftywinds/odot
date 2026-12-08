import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n/boot.dart' show applyInterfaceLocale;
import 'i18n/catalog.dart';
import 'prefs.dart';
import 'ui/font_variations.dart';

/// Device-only appearance choices. Split out of AppState so a sync progress
/// notification no longer implies a theme rebuild or vice versa.
class AppearanceController extends ChangeNotifier {
  static const fontPref = 'ui.font';
  static const themePref = 'ui.theme';
  static const accentPref = 'ui.accent';
  static const darkPref = 'ui.dark';
  static const densityPref = 'ui.density';
  static const rowDetailsPref = 'ui.row_details';
  static const textScalePref = 'ui.text_scale';
  static const weekStatsPref = 'ui.week_stats';
  static const dailyNoteCardPref = 'ui.daily_note_card';
  static const fontWeightPref = 'ui.font_weight';
  static const fontRoundnessPref = 'ui.font_roundness';
  static const fontOpticalPref = 'ui.font_optical';

  String _themeChoice = 'dark';
  String _darkStyle = 'amoled';
  String _density = 'compact';
  String _rowDetails = 'all';
  double _textScale = 0.9;
  bool _showWeekStats = false;
  bool _showDailyNoteCard = true;
  bool _useAllo = true;
  String? _accentHex;

  /// Allo's three axes, as the sliders in Settings set them. Written to
  /// [alloSettings] so styles built anywhere can read them.
  AlloFontSettings _font = const AlloFontSettings();

  /// `system` or a shipped language code: the interface language. It lives in
  /// this controller because it is a device preference read at start-up; the
  /// catalogs and the switch itself are OpenTodo's (`lib/src/i18n`).
  String _language = 'system';

  String get themeChoice => _themeChoice;
  ThemeMode get themeMode => switch (_themeChoice) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  String get darkStyle => _darkStyle;
  bool get amoled => _darkStyle == 'amoled';
  String get density => _density;
  bool get compact => _density == 'compact';
  String get rowDetails => _rowDetails;
  double get textScale => _textScale;
  bool get showWeekStats => _showWeekStats;

  /// The "Today's note" card on Today and Calendar. On unless turned off.
  bool get showDailyNoteCard => _showDailyNoteCard;
  bool get useAllo => _useAllo;
  String? get accentHex => _accentHex;
  String get language => _language;

  /// The font axes. Only meaningful while [useAllo] is on.
  AlloFontSettings get font => _font;

  Future<void> load(SharedPreferences prefs) async {
    _useAllo = (prefs.getString(fontPref) ?? 'allo') == 'allo';
    _themeChoice = prefs.getString(themePref) ?? 'dark';
    if (_themeChoice == 'amoled') {
      _themeChoice = 'dark';
      _darkStyle = 'amoled';
    } else {
      _darkStyle = prefs.getString(darkPref) ?? 'amoled';
    }
    _density = prefs.getString(densityPref) ?? 'compact';
    _textScale = (prefs.getDouble(textScalePref) ?? 0.9)
        .clamp(0.8, 1.4)
        .toDouble();
    _rowDetails = prefs.getString(rowDetailsPref) ?? 'all';
    _showWeekStats = prefs.getBool(weekStatsPref) ?? false;
    _showDailyNoteCard = prefs.getBool(dailyNoteCardPref) ?? true;
    final accent = prefs.getString(accentPref) ?? '';
    _accentHex = accent.isEmpty ? null : accent;
    _language = prefs.getString(languagePreferenceKey) ?? 'system';
    _font = AlloFontSettings(
      weight: _intIn(prefs.getInt(fontWeightPref) ?? 400, 100, 900),
      roundness: _intIn(prefs.getInt(fontRoundnessPref) ?? 50, 0, 100),
      optical: _intIn(prefs.getInt(fontOpticalPref) ?? 14, 9, 32),
    );
    alloSettings = _font;
    notifyListeners();
  }

  Future<void> setThemeChoice(String value) async {
    _themeChoice = value;
    notifyListeners();
    await const StringPref(themePref).write(value);
  }

  Future<void> setDarkStyle(String value) async {
    _darkStyle = value;
    notifyListeners();
    await const StringPref(darkPref).write(value);
  }

  Future<void> setAccent(String? hex) async {
    _accentHex = hex;
    notifyListeners();
    await const StringPref(accentPref).write(hex ?? '');
  }

  Future<void> setDensity(String value) async {
    _density = value;
    notifyListeners();
    await const StringPref(densityPref).write(value);
  }

  Future<void> setRowDetails(String value) async {
    _rowDetails = value;
    notifyListeners();
    await const StringPref(rowDetailsPref).write(value);
  }

  Future<void> setTextScale(double value) async {
    _textScale = value.clamp(0.8, 1.4).toDouble();
    notifyListeners();
    await const DoublePref(textScalePref).write(_textScale);
  }

  Future<void> setShowWeekStats(bool value) async {
    _showWeekStats = value;
    notifyListeners();
    await const BoolPref(weekStatsPref).write(value);
  }

  Future<void> setShowDailyNoteCard(bool value) async {
    _showDailyNoteCard = value;
    notifyListeners();
    await const BoolPref(dailyNoteCardPref).write(value);
  }

  /// Switches the interface language: OpenTodo's runtime loads the catalog and
  /// notifies every screen, Intl follows, and the choice is kept for the next
  /// start-up.
  Future<void> setLanguage(String value) async {
    _language = value;
    await applyLanguagePreference(value);
    await applyInterfaceLocale();
    notifyListeners();
    await const StringPref(languagePreferenceKey).write(value);
  }

  /// Moves one of Allo's axes. Kept as three setters so a slider can replace
  /// just its own value, and the theme signature changes only when it moved.
  Future<void> setFontWeight(int value) => _setFont(
    _font.copyWith(weight: _intIn(value, 100, 900)),
    const IntPref(fontWeightPref),
    _intIn(value, 100, 900),
  );

  Future<void> setFontRoundness(int value) => _setFont(
    _font.copyWith(roundness: _intIn(value, 0, 100)),
    const IntPref(fontRoundnessPref),
    _intIn(value, 0, 100),
  );

  Future<void> setFontOptical(int value) => _setFont(
    _font.copyWith(optical: _intIn(value, 9, 32)),
    const IntPref(fontOpticalPref),
    _intIn(value, 9, 32),
  );

  /// A clamped int: `num.clamp` returns `num`, which does not assign to an int.
  static int _intIn(int value, int low, int high) =>
      value < low ? low : (value > high ? high : value);

  Future<void> _setFont(AlloFontSettings next, IntPref pref, int value) async {
    _font = next;
    // Styles read the global while they are built, so it has to move before the
    // rebuild the notification causes.
    alloSettings = next;
    notifyListeners();
    await pref.write(value);
  }

  Future<void> setUseAllo(bool value) async {
    _useAllo = value;
    notifyListeners();
    await const StringPref(fontPref).write(value ? 'allo' : 'system');
  }
}
