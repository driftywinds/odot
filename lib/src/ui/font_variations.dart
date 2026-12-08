import 'dart:ui' show FontVariation;

import 'package:material_ui/material_ui.dart';

/// Allo's three axes, as the person sets them in
/// **Settings → Appearance → Font settings**.
///
/// The bundled face is the variable font (`AlloVariable.ttf`), so a style has to
/// carry its weight as a `wght` variation: with a single face, `fontWeight`
/// alone no longer selects a drawn instance, it only synthesises bold. Every
/// style in the app therefore gets [alloVariations], and the three sliders move
/// what it returns.
///
/// The defaults are the values the static faces used (Text, Friendly, Regular),
/// so an untouched install renders exactly as before Allo was variable.
class AlloFontSettings {
  const AlloFontSettings({
    this.weight = 400,
    this.roundness = 50,
    this.optical = 14,
  });

  /// The base weight, 100–900. A style asks for its own weight and gets
  /// [AlloFontSettings.weight] plus how much heavier it asked to be, so the
  /// hierarchy survives: with a base of 300 a title is lighter than with 400,
  /// and a caption stays lighter than the title.
  final int weight;

  /// `ROND`, 0–100: 0 is sharp, 50 is how Allo shipped before (its "friendly"
  /// drawing), 100 is round.
  final int roundness;

  /// `opsz`, 9–32. The drawing is spaced for small sizes below 14 and for
  /// headlines at 32; the axis only adjusts spacing, never shapes.
  final int optical;

  AlloFontSettings copyWith({int? weight, int? roundness, int? optical}) =>
      AlloFontSettings(
        weight: weight ?? this.weight,
        roundness: roundness ?? this.roundness,
        optical: optical ?? this.optical,
      );

  /// A signature for "did the theme change", so a slider rebuilds the themes
  /// without rebuilding them for every unrelated notification.
  String get signature => '$weight|$roundness|$optical';

  bool get isDefault => weight == 400 && roundness == 50 && optical == 14;
}

/// The settings the styles being built should use.
///
/// A global rather than an inherited widget because styles are built all over
/// the tree — including in `buildTheme`, which has no `BuildContext` — and the
/// values are per-device, not per-subtree. `AppearanceController` owns the truth
/// and writes it here on load and on every change.
AlloFontSettings alloSettings = const AlloFontSettings();

/// The weight a style that asks for [styleWeight] renders at: the base from the
/// slider, shifted by how much heavier the style asked to be (400 = neutral).
int effectiveAlloWeight(int styleWeight) {
  final shifted = alloSettings.weight + styleWeight - 400;
  if (shifted < 100) return 100;
  if (shifted > 900) return 900;
  return shifted;
}

/// The variations for a style whose own weight is [styleWeight].
///
/// `wght` carries the effective weight and the other two axes carry the slider
/// values, so a style never needs to know which slider moved.
List<FontVariation> alloVariations([int styleWeight = 400]) {
  final settings = alloSettings;
  return <FontVariation>[
    FontVariation('wght', effectiveAlloWeight(styleWeight).toDouble()),
    FontVariation('ROND', settings.roundness.toDouble()),
    FontVariation('opsz', settings.optical.toDouble()),
  ];
}

/// The same variations for a [FontWeight] the caller already has, which is what
/// most call sites hold: `fontVariations: alloWeight(FontWeight.w600)`.
List<FontVariation> alloWeight(FontWeight weight) =>
    alloVariations(weight.value);

/// For the call sites whose weight is a ternary that can be null — "bold when
/// selected, inherit otherwise". A null weight yields no variations, so the
/// style keeps inheriting from the one it merges with, exactly as before.
List<FontVariation>? alloWeightOrNull(FontWeight? weight) =>
    weight == null ? null : alloVariations(weight.value);

/// [style] with this app's font variations, for the styles that come from a
/// theme or from `Theme.of(context)` and so missed the injection at their
/// construction site.
TextStyle withAlloVariations(TextStyle style, [int? styleWeight]) =>
    style.copyWith(
      fontVariations: alloVariations(
        styleWeight ?? style.fontWeight?.value ?? 400,
      ),
    );
