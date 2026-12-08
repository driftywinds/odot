import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n/boot.dart' show applyInterfaceLocale;
import 'i18n/catalog.dart';
import 'prefs.dart';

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

  String _themeChoice = 'dark';
  String _darkStyle = 'amoled';
  String _density = 'compact';
  String _rowDetails = 'all';
  double _textScale = 0.9;
  bool _showWeekStats = false;
  bool _showDailyNoteCard = true;
  bool _useAllo = true;
  String? _accentHex;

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

  Future<void> setUseAllo(bool value) async {
    _useAllo = value;
    notifyListeners();
    await const StringPref(fontPref).write(value ? 'allo' : 'system');
  }
}
