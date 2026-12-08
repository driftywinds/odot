import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/i18n/catalog.dart';
import 'package:odot/src/i18n/react.dart';
import 'package:odot/src/localizations.dart';

/// Exercises the bundled OpenTodo catalogues through the real asset bundle.
///
/// The bundle is read asynchronously, and `t()` answers from whatever catalog is
/// active, so a test that asserts straight after `applyLanguagePreference` can
/// see English. These tests wait for the load they start, and check the message
/// against the catalogue file itself instead of hard-coding a translation.
void main() {
  late Map<String, String> german;
  late Map<String, String> french;

  setUpAll(() async {
    german = await loadCatalogForTest('de');
    french = await loadCatalogForTest('fr');
  });

  setUp(() {
    deviceLanguages = const <String>['en-US'];
    mirroredLanguagePreference = null;
  });

  tearDown(() async {
    await applyLanguagePreference('en', ['en']);
  });

  /// Applies [preference] and waits for the catalog it loads.
  Future<void> boot(WidgetTester tester, String preference) async {
    await applyLanguagePreference(preference, <String>[preference]);
    await settleLanguage();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  testWidgets('a catalogue from the app bundle translates the text', (
    tester,
  ) async {
    await boot(tester, 'de');
    expect(currentLanguage, 'de');
    expect(t('Today'), german['Today']);
    expect(t('Tomorrow'), german['Tomorrow']);
    expect(t('Settings'), german['Settings']);
    // A message with a placeholder keeps its value.
    expect(t('Scheduled for {time}', {'time': '09:00'}), contains('09:00'));
  });

  testWidgets('a language without an entry falls back to the source', (
    tester,
  ) async {
    await boot(tester, 'de');
    expect(t('A sentence no catalogue has.'), 'A sentence no catalogue has.');
  });

  testWidgets('switching back to English answers the source text again', (
    tester,
  ) async {
    await boot(tester, 'fr');
    expect(t('Today'), french['Today']);
    await boot(tester, 'en');
    expect(currentLanguage, 'en');
    expect(t('Today'), 'Today');
  });

  testWidgets('the app tells material_ui the same language', (tester) async {
    await boot(tester, 'de');
    expect(odotLocale(), const Locale('de'));
    late Locale resolved;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: odotLocalizationsDelegates,
        supportedLocales: odotSupportedLocales,
        locale: odotLocale(),
        localeListResolutionCallback: odotResolveLocale,
        home: Builder(
          builder: (context) {
            resolved = Localizations.localeOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(resolved.languageCode, 'de');
  });

  testWidgets('a text field inside a German app finds MaterialLocalizations', (
    tester,
  ) async {
    // The #11 regression: `material_ui` has its own MaterialLocalizations type,
    // so Flutter's delegate is not enough and the first TextField throws.
    await boot(tester, 'de');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: odotLocalizationsDelegates,
        supportedLocales: odotSupportedLocales,
        locale: odotLocale(),
        localeListResolutionCallback: odotResolveLocale,
        home: const TextField(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final localizations = Localizations.of<MaterialLocalizations>(
      tester.element(find.byType(TextField)),
      MaterialLocalizations,
    );
    expect(localizations, isNotNull);
  });

  testWidgets('a language change repaints the widgets that read t()', (
    tester,
  ) async {
    await boot(tester, 'en');
    final seen = <String>[];
    await tester.pumpWidget(
      T((context) {
        seen.add(t('Today'));
        return const SizedBox.shrink();
      }),
    );
    await tester.pumpAndSettle();
    expect(seen.last, 'Today');
    await boot(tester, 'de');
    expect(seen.last, german['Today']);
  });
}
