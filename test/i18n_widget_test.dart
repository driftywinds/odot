import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/i18n/catalog.dart';
import 'package:odot/src/i18n/react.dart';
import 'package:odot/src/localizations.dart';

/// Exercises the bundled OpenTodo catalogues through the real asset bundle:
/// loading one, translating with it, and going back to English.
void main() {
  setUp(() {
    deviceLanguages = const <String>['en-US'];
    mirroredLanguagePreference = null;
  });

  tearDown(() async {
    await applyLanguagePreference('en', ['en']);
  });

  testWidgets('a catalogue from the app bundle translates the text', (
    tester,
  ) async {
    // Loading a catalogue reads the asset bundle, which a test only has after
    // the first frame.
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('de', ['de-DE']);
    await settleLanguage();
    expect(currentLanguage, 'de');
    expect(currentLocale, 'de-DE');
    expect(t('Today'), 'Heute');
    expect(t('Tomorrow'), 'Morgen');
    expect(t('Settings'), 'Einstellungen');
    // A message the catalogue has as a placeholder keeps its value.
    expect(t('Scheduled for {time}', {'time': '09:00'}), isNotEmpty);
  });

  testWidgets('a language without an entry falls back to the source', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('de', const []);
    await settleLanguage();
    expect(t('A sentence no catalogue has.'), 'A sentence no catalogue has.');
  });

  testWidgets('switching back to English answers the source text again', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('fr', const []);
    await settleLanguage();
    expect(t('Today'), 'Aujourd’hui');
    await applyLanguagePreference('en', ['en']);
    await settleLanguage();
    expect(currentLanguage, 'en');
    expect(t('Today'), 'Today');
  });

  testWidgets('the app tells material_ui the same language', (tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('de', const []);
    await settleLanguage();
    expect(odotLocale(), const Locale('de'));
    Object? thrown;
    late Locale resolved;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: odotLocalizationsDelegates,
        supportedLocales: odotSupportedLocales,
        locale: odotLocale(),
        localeListResolutionCallback: odotResolveLocale,
        home: Builder(
          builder: (context) {
            try {
              resolved = Localizations.localeOf(context);
            } on Object catch (e) {
              thrown = e;
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(thrown, isNull);
    expect(resolved.languageCode, 'de');
  });

  testWidgets('a text field inside a German app finds MaterialLocalizations', (
    tester,
  ) async {
    // The #11 regression: `material_ui` has its own MaterialLocalizations type,
    // so Flutter's delegate is not enough and the first TextField throws.
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('de', const []);
    await settleLanguage();
    final handle = tester.ensureSemantics();
    Object? thrown;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: odotLocalizationsDelegates,
        supportedLocales: odotSupportedLocales,
        locale: odotLocale(),
        localeListResolutionCallback: odotResolveLocale,
        home: const TextField(),
      ),
    );
    try {
      await tester.pumpAndSettle();
    } on Object catch (e) {
      thrown = e;
    }
    expect(thrown, isNull);
    expect(tester.takeException(), isNull);
    final localizations = Localizations.of<MaterialLocalizations>(
      tester.element(find.byType(TextField)),
      MaterialLocalizations,
    );
    expect(localizations, isNotNull);
    handle.dispose();
  });

  testWidgets('a language change repaints the widgets that read t()', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await applyLanguagePreference('en', const []);
    await settleLanguage();
    final rebuilds = <String>[];
    await tester.pumpWidget(
      T((context) {
        rebuilds.add(t('Today'));
        return const SizedBox.shrink();
      }),
    );
    await tester.pumpAndSettle();
    expect(rebuilds, ['Today']);
    await applyLanguagePreference('de', const []);
    await settleLanguage();
    await tester.pumpAndSettle();
    expect(rebuilds.last, 'Heute');
  });
}

String todayMessage() => t('Today');
