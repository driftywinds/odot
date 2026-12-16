import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The colour each kind of understood phrase is drawn in, in the typed line and
/// in the card under it.
///
/// Mid-tone hues chosen to survive on both the light and the dark surface.
/// [parseKindColor] moves each one only as far as legibility needs, so the hue —
/// and with it the identity of the phrase — never changes.
const Map<String, Color> parseKindColors = {
  'date': Color(0xFF3B82F6),
  'time': Color(0xFFF59E0B),
  'recurrence': Color(0xFF8B5CF6),
  'reminder': Color(0xFFEC4899),
  'deadline': Color(0xFFEF4444),
  'start': Color(0xFF14B8A6),
  'evening': Color(0xFF6366F1),
  'daypart': Color(0xFF6366F1),
  'someday': Color(0xFF14B8A6),
  'sector': Color(0xFF14B8A6),
  'project': Color(0xFF22C55E),
  // The composer shows the task's parent with the project's colour: both mean
  // "this task belongs under something".
  'parent': Color(0xFF22C55E),
  'label': Color(0xFF06B6D4),
  'priority': Color(0xFFF97316),
  'energy': Color(0xFF84CC16),
  'estimate': Color(0xFFD4A017),
  'spent': Color(0xFFD4A017),
};

/// The grey for a kind this build does not know. Parsing never produces one; it
/// only keeps the UI honest if a chip and a UI version get out of step.
const Color _unknownKindColor = Color(0xFF64748B);

/// The wash behind an understood phrase, both in the line and inside its card.
///
/// One alpha for both places is what makes the word in the line and the card
/// under it read as the same colour rather than two near-misses.
const double parseKindWash = 0.12;

/// The contrast a phrase's colour must clear against its own wash.
///
/// WCAG AA for the small text both places use: 4.5:1. Anything higher would push
/// the light theme's yellow into brown for no readability gain.
const double _minimumContrast = 4.5;

/// How far one step of the search moves the value, and how many steps it may
/// take before falling back.
const double _shadeStep = 0.02;
const int _maxShadeSteps = 45;

/// The icon a kind wears: the composer's own icon for it, so the card and the
/// button below say the same thing.
///
/// The bar's six buttons come first — calendar, clock, duration, repeat, flag and
/// the parent tree — and the kinds with no button borrow the closest mark the app
/// already uses elsewhere.
IconData parseKindIcon(String kind) => switch (kind) {
  'date' => Icons.event_rounded,
  'time' => Icons.schedule_rounded,
  'estimate' || 'spent' => Icons.timelapse_rounded,
  'recurrence' => Icons.repeat_rounded,
  'priority' => Icons.flag_rounded,
  'parent' => Icons.account_tree_outlined,
  'project' => Icons.folder_outlined,
  'label' => Icons.label_outline,
  'deadline' => Icons.event_busy_rounded,
  'start' => Icons.play_circle_outline,
  'reminder' => Icons.notifications_none_rounded,
  'energy' => Icons.bolt_rounded,
  'someday' => Icons.snooze_rounded,
  'sector' => Icons.date_range_rounded,
  'evening' => Icons.nights_stay_outlined,
  'daypart' => Icons.wb_sunny_outlined,
  _ => Icons.sell_outlined,
};

/// The colour [kind] is drawn in, adapted to the surface it sits on.
///
/// The hue is never touched: the candidate keeps the base colour's ratio between
/// red, green and blue, so a date stays the same blue in every theme. Only the
/// value moves — down on a light surface, up on a dark one — in 2 % steps and
/// only until the label clears [_minimumContrast] against the wash the card
/// paints, [_minimumContrast] being measured against that wash rather than the
/// bare surface because the wash is what the text actually sits on.
///
/// On the dark surface most kinds already pass and come back unchanged, which is
/// why the dark theme keeps the exact design colours.
Color parseKindColor(String kind, Color background) {
  final base = parseKindColors[kind] ?? _unknownKindColor;
  final onDark = background.computeLuminance() < 0.5;
  for (var step = 0; step <= _maxShadeSteps; step++) {
    final candidate = _shade(base, darker: !onDark, amount: step * _shadeStep);
    final wash = Color.alphaBlend(
      candidate.withValues(alpha: parseKindWash),
      background,
    );
    if (_contrast(candidate, wash) >= _minimumContrast) return candidate;
  }
  // A surface no shade of this hue can clear: go to the extreme that can.
  return onDark ? Colors.white : Colors.black;
}

/// Scales [base] towards black ([darker]) or towards white, leaving the ratio
/// between its channels — and so the hue — intact.
Color _shade(Color base, {required bool darker, required double amount}) {
  if (amount <= 0) return base;
  if (darker) {
    final scale = (1 - amount).clamp(0.0, 1.0);
    return base.withValues(
      red: base.r * scale,
      green: base.g * scale,
      blue: base.b * scale,
    );
  }
  return Color.lerp(base, Colors.white, amount) ?? base;
}

/// WCAG 2.1 contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
