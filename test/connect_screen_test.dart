import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/diagnostics.dart';
import 'package:odot/src/localizations.dart';
import 'package:odot/src/ui/connect_screen.dart';
import 'package:odot/src/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => Diagnostics.enabled = true);
  tearDown(() => Diagnostics.enabled = false);
  testWidgets('connect screen lays out its server step', (tester) async {
    tester.view.physicalSize = const Size(1164, 2560);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(0.9)),
          child: child!,
        ),
        home: ConnectScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your tasks, your server.'), findsOneWidget);
    expect(find.text('Server address'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Copy debug logs'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });

  testWidgets('copy logs button copies a report and confirms it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ConnectScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('copy-diagnostics')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Debug logs copied'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });

  testWidgets('copy logs button is absent when diagnostics are off', (
    tester,
  ) async {
    Diagnostics.enabled = false;
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ConnectScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('copy-diagnostics')), findsNothing);
    expect(find.text('Server address'), findsOneWidget);
    state.dispose();
  });

  testWidgets('Russian locale still provides MaterialLocalizations', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        locale: const Locale('ru', 'RU'),
        localizationsDelegates: odotLocalizationsDelegates,
        supportedLocales: odotSupportedLocales,
        localeListResolutionCallback: odotResolveLocale,
        home: ConnectScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your tasks, your server.'), findsOneWidget);
    expect(find.text('Server address'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });

  testWidgets('a malformed stored server cannot take the form down', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1164, 2560);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'servers.recent': ['https://ok.example', 'http://[::1'],
    });
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ConnectScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Server address'), findsOneWidget);
    expect(find.text('ok.example'), findsOneWidget);
    expect(tester.takeException(), isNull);
    state.dispose();
  });
}
