import 'package:material_ui/material_ui.dart';

import '../quickadd_bridge.dart';
import 'font_variations.dart';
import 'parse_style.dart';

/// A text controller that paints the phrases the quick-add parser understood, the way
/// TickTick does: each kind in its own colour, live as the line is typed.
///
/// Parsing is debounced, so the highlights always describe slightly older text. A
/// highlight is drawn only while the line still reads the same at its position, so
/// typing after a phrase leaves it coloured and editing inside it drops the colour
/// until the next parse.
class HighlightingController extends TextEditingController {
  HighlightingController({super.text});

  List<ParseHighlight> _highlights = const [];

  List<ParseHighlight> get highlights => _highlights;

  set highlights(List<ParseHighlight> value) {
    _highlights = value;
    notifyListeners();
  }

  /// The highlights that still match the current text.
  List<ParseHighlight> get liveHighlights {
    final t = text;
    return [
      for (final h in _highlights)
        if (h.start >= 0 &&
            h.end <= t.length &&
            h.start < h.end &&
            t.substring(h.start, h.end) == h.text)
          h,
    ];
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final live = liveHighlights;
    final composing =
        withComposing && value.composing.isValid && !value.composing.isCollapsed
        ? value.composing
        : null;
    if (live.isEmpty)
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );

    final t = text;
    final cuts = <int>{0, t.length};
    for (final h in live) {
      cuts
        ..add(h.start)
        ..add(h.end);
    }
    if (composing != null) {
      cuts
        ..add(composing.start.clamp(0, t.length))
        ..add(composing.end.clamp(0, t.length));
    }
    final points = cuts.toList()..sort();

    final children = <InlineSpan>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i];
      final b = points[i + 1];
      if (a == b) continue;
      ParseHighlight? hit;
      for (final h in live) {
        if (h.start <= a && b <= h.end) {
          hit = h;
          break;
        }
      }
      var segment = const TextStyle();
      if (hit != null) {
        // The same colour and wash the card under the line uses, adapted to the
        // surface the sheet paints, so the word and its card read as one.
        final color = parseKindColor(
          hit.kind,
          Theme.of(context).colorScheme.surfaceContainerLow,
        );
        segment = segment.copyWith(
          color: color,
          backgroundColor: color.withValues(alpha: parseKindWash),
          fontWeight: FontWeight.w700,
          fontVariations: alloWeightOrNull(FontWeight.w700),
        );
      }
      if (composing != null && a >= composing.start && b <= composing.end) {
        segment = segment.copyWith(decoration: TextDecoration.underline);
      }
      children.add(TextSpan(text: t.substring(a, b), style: segment));
    }
    return TextSpan(style: style, children: children);
  }
}
