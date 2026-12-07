import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/ui/connect_screen.dart';
import 'package:odot/src/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
