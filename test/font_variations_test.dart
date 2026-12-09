import 'dart:ui' show FontVariation;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Brightness, TextStyle;
import 'package:odot/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart' show FontWeight;
import 'package:odot/src/ui/font_variations.dart';

/// The three sliders, as arithmetic. The rules that matter: defaults render the
/// old look, the hierarchy survives any base weight, and each axis lands on its
/// own variation.
void main() {
  tearDown(() => alloSettings = const AlloFontSettings());

  test('the defaults are the drawing Allo shipped with', () {
    const settings = AlloFontSettings();
    expect(settings.weight, 400);
    expect(settings.roundness, 50);
    expect(settings.optical, 14);
    expect(settings.isDefault, isTrue);
    expect(settings.signature, '400|50|14');
  });

  test('a style weight is shifted by the base, and stays in range', () {
    alloSettings = const AlloFontSettings();
    expect(effectiveAlloWeight(400), 400);
    expect(effectiveAlloWeight(700), 700);

    // Lighter base: everything moves down by the same amount, so a title is
    // still heavier than body text.
    alloSettings = const AlloFontSettings(weight: 300);
    expect(effectiveAlloWeight(400), 300);
    expect(effectiveAlloWeight(700), 600);

    // Heavier base, clamped at the axis ends rather than wrapping.
    alloSettings = const AlloFontSettings(weight: 800);
    expect(effectiveAlloWeight(700), 900);
    alloSettings = const AlloFontSettings(weight: 100);
    expect(effectiveAlloWeight(100), 100);
  });

  test(
    'the variations carry the weight, the roundness and the optical size',
    () {
      alloSettings = const AlloFontSettings(
        weight: 500,
        roundness: 80,
        optical: 24,
      );
      final variations = alloVariations(600);
      expect(
        <String>[for (final FontVariation v in variations) v.axis],
        <String>['wght', 'ROND', 'opsz'],
      );
      expect(variations[0].value, 700); // 500 base + (600 - 400)
      expect(variations[1].value, 80);
      expect(variations[2].value, 24);

      final fromWeight = alloWeight(FontWeight.w800);
      expect(fromWeight.first.value, 900); // 500 + 400, clamped
    },
  );

  test('a null weight yields no variations, so the style keeps inheriting', () {
    expect(alloWeightOrNull(null), isNull);
    expect(alloWeightOrNull(FontWeight.w600), isNotNull);
  });

  test('the theme carries all three axes on its text styles', () {
    // The plumbing that was easy to get wrong: a style from the text theme has
    // to move with the sliders, not just the styles a widget builds itself.
    alloSettings = const AlloFontSettings(
      weight: 450,
      roundness: 12,
      optical: 30,
    );
    final theme = buildTheme(Brightness.dark, fontFamily: alloFont);
    for (final style in <TextStyle?>[
      theme.textTheme.bodyMedium,
      theme.textTheme.bodySmall,
      theme.textTheme.titleLarge,
      theme.textTheme.labelSmall,
    ]) {
      final axes = <String, double>{
        for (final FontVariation v in style!.fontVariations!) v.axis: v.value,
      };
      expect(
        axes['ROND'],
        12,
        reason: 'roundness missing from ${style.fontSize}',
      );
      expect(axes['opsz'], 30);
      expect(axes['wght'], isNotNull);
    }
  });

  test('a title still outweighs body text at any base weight', () {
    for (final base in <int>[100, 400, 700]) {
      alloSettings = AlloFontSettings(weight: base);
      final theme = buildTheme(Brightness.dark, fontFamily: alloFont);
      double axis(TextStyle? style, String name) =>
          style!.fontVariations!.firstWhere((v) => v.axis == name).value;
      expect(
        axis(theme.textTheme.titleLarge, 'wght'),
        greaterThan(axis(theme.textTheme.bodyMedium, 'wght')),
        reason: 'base $base flattened the hierarchy',
      );
    }
  });

  test('the system font gets no variations at all', () {
    alloSettings = const AlloFontSettings(roundness: 90);
    final theme = buildTheme(Brightness.dark);
    expect(theme.textTheme.bodyMedium?.fontVariations, isNull);
  });
}
