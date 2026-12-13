// The card vocabulary: which icon each kind wears, and that its colour stays
// legible — and recognisably the same hue — on both the light and the dark sheet.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/ui/parse_style.dart';

/// The light and dark sheet backgrounds (`scheme.card` in the app's theme).
const lightSurface = Color(0xFFFDFCFF);
const darkSurface = Color(0xFF1B1B1F);

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('every kind has a colour of its own and is not unknown', () {
    for (final kind in parseKindColors.keys) {
      expect(parseKindIcon(kind), isNot(Icons.sell_outlined), reason: kind);
    }
  });

  test('the six bar buttons keep their own icons', () {
    expect(parseKindIcon('date'), Icons.event_rounded);
    expect(parseKindIcon('time'), Icons.schedule_rounded);
    expect(parseKindIcon('estimate'), Icons.timelapse_rounded);
    expect(parseKindIcon('recurrence'), Icons.repeat_rounded);
    expect(parseKindIcon('priority'), Icons.flag_rounded);
    expect(parseKindIcon('parent'), Icons.account_tree_outlined);
  });

  test('no card falls back to the old sparkle', () {
    for (final kind in [...parseKindColors.keys, 'unknown-kind']) {
      expect(parseKindIcon(kind), isNot(Icons.auto_awesome), reason: kind);
    }
  });

  test('every kind clears WCAG AA on the light and the dark sheet', () {
    for (final kind in parseKindColors.keys) {
      for (final surface in [lightSurface, darkSurface]) {
        final colour = parseKindColor(kind, surface);
        final wash = Color.alphaBlend(
          colour.withValues(alpha: parseKindWash),
          surface,
        );
        expect(
          contrast(colour, wash),
          greaterThanOrEqualTo(4.5),
          reason: '$kind on $surface',
        );
      }
    }
  });

  test('adapting moves the value, not the hue', () {
    for (final kind in parseKindColors.keys) {
      final base = parseKindColors[kind]!;
      final onLight = parseKindColor(kind, lightSurface);
      // Scaling red, green and blue by one factor keeps their ratios, which is
      // what "the same colour, darker" means.
      expect(
        onLight.g / onLight.b,
        closeTo(base.g / base.b, 0.05),
        reason: '$kind changed hue on the light sheet',
      );
      expect(
        onLight.computeLuminance(),
        lessThanOrEqualTo(base.computeLuminance()),
      );
    }
  });

  test('the light sheet darkens, the dark sheet barely moves', () {
    final base = parseKindColors['date']!;
    final dateOnLight = parseKindColor('date', lightSurface);
    final dateOnDark = parseKindColor('date', darkSurface);
    expect(dateOnLight.computeLuminance(), lessThan(base.computeLuminance()));
    // The dark sheet needs a small lift for 4.5:1 on the blue, but the colour
    // must still read as the design's blue, not a different blue.
    expect(dateOnDark.computeLuminance(), greaterThan(base.computeLuminance()));
    expect((dateOnDark.r - base.r).abs(), lessThan(0.12));
    expect((dateOnDark.g - base.g).abs(), lessThan(0.12));
    expect((dateOnDark.b - base.b).abs(), lessThan(0.12));
  });
}
