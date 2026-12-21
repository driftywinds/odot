import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app_state.dart';
import 'src/diagnostics.dart';
import 'src/headless_action_app.dart';
import 'src/i18n/i18n.dart';
import 'src/localizations.dart';
import 'src/quick_add_app.dart';
import 'src/reminder_sheet_app.dart';
import 'src/reminders/service.dart';
import 'src/security/app_lock.dart';
import 'src/system_bridge.dart';
import 'src/task_sheet_app.dart';
import 'src/ui/app_lock_screen.dart';
import 'src/ui/app_themes.dart';
import 'src/ui/connect_screen.dart';
import 'src/ui/home_screen.dart';
import 'src/ui/mfa_enrolment_screen.dart';
import 'src/ui/sync_gate_screen.dart';
import 'src/util/log.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diagnostics.install();
  Diagnostics.record(
    'startup',
    'main release=$kReleaseMode profile=$kProfileMode',
  );
  odotLog('--- app start ---');
  // The interface language is the one this device chose last time, so the first
  // frame is already in it.
  await bootInterfaceLanguage();
  Diagnostics.runGuarded(() => runApp(const OdotApp()));
}

/// Entry point of CompleteActivity: the widget's check mark, run invisibly.
@pragma('vm:entry-point')
Future<void> completeMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diagnostics.install();
  Diagnostics.record('startup', 'completeMain');
  await bootInterfaceLanguage();
  Diagnostics.runGuarded(() => runApp(const HeadlessActionApp()));
}

/// Entry point of QuickAddActivity, the widget's "+" popup. It must live in this
/// library: the Android side looks the function up by name in main.dart.
@pragma('vm:entry-point')
Future<void> quickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diagnostics.install();
  Diagnostics.record('startup', 'quickAddMain');
  await bootInterfaceLanguage();
  Diagnostics.runGuarded(() => runApp(const QuickAddApp()));
}

/// Entry point of ReminderSheetActivity: the bottom drawer a tap on a reminder opens.
@pragma('vm:entry-point')
Future<void> reminderSheetMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diagnostics.install();
  Diagnostics.record('startup', 'reminderSheetMain');
  await bootInterfaceLanguage();
  Diagnostics.runGuarded(() => runApp(const ReminderSheetApp()));
}

/// Entry point of TaskSheetActivity: the task's own sheet, opened by a tap on a widget row.
@pragma('vm:entry-point')
Future<void> taskSheetMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  Diagnostics.install();
  Diagnostics.record('startup', 'taskSheetMain');
  await bootInterfaceLanguage();
  Diagnostics.runGuarded(() => runApp(const TaskSheetApp()));
}

class OdotApp extends StatefulWidget {
  const OdotApp({super.key});

  @override
  State<OdotApp> createState() => _OdotAppState();
}

class _OdotAppState extends State<OdotApp> with WidgetsBindingObserver {
  @override
  void didChangeLocales(List<Locale>? locales) {
    unawaited(
      updateDeviceLanguages([
        for (final locale in locales ?? const <Locale>[])
          locale.toLanguageTag(),
      ]).then((_) async {
        if (mounted && currentPreference == 'system')
          await _state.afterDataChanged();
      }),
    );
  }

  final _state = AppState();

  /// A short app switch does not immediately demand authentication. Encryption
  /// is not locked here: this clock only drives the separate app lock.
  DateTime? _leftAt;
  String _themeSignature = '';
  AppThemes? _themes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _state.loadLocalPreferences();
    _state.restore();
    ReminderService.instance.init();
    HomeWidget.registerInteractivityCallback(onWidgetAction);
    // odot:// links (widget rows, the widget's "+", a notification) arrive from
    // MainActivity: home_widget only reports its own launch action, which plain
    // deep-link intents do not use.
    SystemBridge.listen(handleWidgetUri);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _state.setForeground(false);
      _leftAt ??= DateTime.now();
      return;
    }
    if (state == AppLifecycleState.detached) {
      _state.setForeground(false);
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _state.setForeground(true);
      final left = _leftAt;
      _leftAt = null;
      if (left != null &&
          DateTime.now().difference(left) > _state.appLockDelay) {
        AppLock.instance.lockNow();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      key: const ValueKey('odot-state'),
      animation: _state,
      builder: (context, _) {
        // AppState notifies for sync progress, pending counts and gate changes
        // too. Rebuilding the two ThemeData objects for all of those was the
        // expensive part of a MaterialApp rebuild; only the appearance inputs
        // belong in this signature.
        final signature = [
          _state.themeChoice,
          _state.darkStyle,
          _state.accentHex,
          _state.useAllo,
          _state.density,
          _state.textScale,
          // The three font axes rebuild the themes when a slider moves.
          _state.font.signature,
          _state.instanceLightSeeds,
          _state.instanceDarkSeeds,
        ].join('|');
        if (_themes == null || signature != _themeSignature) {
          _themeSignature = signature;
          _themes = buildAppThemes(_state);
        }
        final themes = _themes!;
        final signedIn = _state.mfaEnrolmentRequired
            ? MfaEnrolmentScreen(state: _state)
            : _state.isReady
            ? HomeScreen(state: _state)
            : SyncGateScreen(state: _state);
        return AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[
            AppLock.instance,
            languageVersion,
          ]),
          builder: (context, _) => MaterialApp(
            title: 'Odot',
            debugShowCheckedModeBanner: false,
            themeMode: themes.mode,
            theme: themes.light,
            darkTheme: themes.dark,
            // A language change rebuilds this app: `t()` changes language and the
            // Material labels follow it, so the screen never mixes two.
            localizationsDelegates: odotLocalizationsDelegates,
            supportedLocales: odotSupportedLocales,
            locale: odotLocale(),
            localeListResolutionCallback: odotResolveLocale,
            // Compose the appearance slider with the platform's scaler instead of
            // flattening Android 14's non-linear curve to one number.
            builder: (context, child) {
              final system = MediaQuery.textScalerOf(context);
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: system.clamp(
                    minScaleFactor: 0.8 * _state.textScale,
                    maxScaleFactor: 1.4 * _state.textScale,
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: _state.isRestoring
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : !_state.isSignedIn
                ? ConnectScreen(state: _state)
                : AppLockGate(state: _state, child: signedIn),
          ),
        );
      },
    );
  }
}
