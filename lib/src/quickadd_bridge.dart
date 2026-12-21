/// The bridge to the quick-add parser: the Dart port of the web app's
/// `web/src/lib/nlp` module. Parsing happens on the device, so the preview line
/// updates as you type and works offline.
library;

import 'data/models.dart';
import 'i18n/catalog.dart' show currentPreference, deviceLanguages;
import 'i18n/locale.dart' show preferredLanguages;
import 'quickadd/attributes.dart';
import 'quickadd/parse.dart';
import 'quickadd/quickadd.dart';
import 'quickadd/settings.dart' show defaultQuickAddSettings, resolveLanguages;
import 'quickadd/tokenize.dart' show Span;
import 'quickadd/types.dart';

/// One understood stretch of the typed line, for colouring it while it is typed.
class ParseHighlight {
  const ParseHighlight(this.start, this.end, this.kind, this.text);

  /// Offsets into the line exactly as typed (leading space included).
  final int start;
  final int end;

  /// `date`, `time`, `recurrence`, `reminder`, `deadline`, `project`, `label`,
  /// `priority`, `estimate`, `spent`, `energy`, `evening`, `daypart`, `someday`, `sector`.
  final String kind;

  /// The text at [start, end) when it was parsed, so a stale highlight can be told
  /// from a current one after more typing.
  final String text;
}

/// What the composer shows under the input.
class ParsedLine {
  const ParsedLine({
    required this.title,
    this.fields = const {},
    this.chips = const [],
    this.unmatched = const [],
    this.highlights = const [],
  });

  /// The understood stretches of the line, one per phrase, for the typing highlight.
  final List<ParseHighlight> highlights;

  /// The title with the recognised tokens cut out.
  final String title;

  /// The task fields the line sets, in the shape `POST /api/v1/tasks` takes.
  final Map<String, Object?> fields;

  /// The recognised attributes as cards, in the order they were typed: what each
  /// one is and how it reads, e.g. `(date, 2026-12-03)` or `(priority, p1)`.
  final List<ParsedChip> chips;

  /// Tokens that looked like a reference but matched nothing, e.g. `#tga`.
  final List<String> unmatched;

  bool get isEmpty => chips.isEmpty;

  static ParsedLine plain(String line) => ParsedLine(title: line.trim());
}

/// One recognised attribute, as the composer's preview card shows it.
class ParsedChip {
  const ParsedChip(this.kind, this.label, {this.spans = const []});

  /// The parser's kind — `date`, `time`, `project`, `priority`, … — which picks
  /// the card's icon and colour (see `ui/parse_style.dart`).
  final String kind;

  /// How the attribute reads: the resolved value, not the typed words, e.g.
  /// `2026-12-03`, `15:00`, `#work`, `p1`, `45m`.
  final String label;

  /// The characters in the line this card was read from: what the card's cross
  /// dismisses. Two cards are the same card when kind and label match; the spans
  /// are where the words are, not what the card says.
  final List<Span> spans;

  @override
  bool operator ==(Object other) =>
      other is ParsedChip && other.kind == kind && other.label == label;

  @override
  int get hashCode => Object.hash(kind, label);

  @override
  String toString() => 'ParsedChip($kind, $label)';
}

List<ProjectRef> projectRefs(Iterable<Project> projects) => [
  for (final project in projects)
    ProjectRef(
      id: project.id,
      name: project.name,
      archived: project.isArchived,
      deletedAt: project.isDeleted ? 1 : null,
      parentId: project.parentId,
    ),
];

/// Parses one line with the app's own grammar, in the device's today and now.
///
/// The languages are the ones OpenTodo's parser would use in the web app: the
/// interface language first when one is chosen, then the device's, English last
/// (see `quickadd/settings.dart`). They are only needed for text the parser
/// understands — the words a chip reads are already the person's own.
ParsedLine parseLine(
  String line, {
  String? today,
  String? now,
  String? language,
  Iterable<Project> projects = const [],
  List<Span> dismissed = const [],
}) {
  final text = line.trim();
  if (text.isEmpty) return const ParsedLine(title: '');
  // The parser sees the trimmed line; highlights are placed on the line as typed.
  final shift = line.length - line.trimLeft().length;
  final refs = projectRefs(projects);
  final languages = language != null
      ? [language]
      : preferredLanguages(
          currentPreference == 'system' ? null : currentPreference,
          deviceLanguages,
        );
  final result = parseQuickAdd(
    text,
    today: today ?? todayString(),
    now: now ?? nowString(),
    languages: resolveLanguages(defaultQuickAddSettings, languages),
    projects: refs,
    dismissed: dismissed,
  );
  return ParsedLine(
    title: result.title,
    fields: result.fields,
    chips: [for (final chip in result.chips) ..._previewChips(chip, refs)],
    unmatched: [for (final miss in result.unmatched) miss.span.text],
    highlights: [
      for (final chip in result.chips)
        for (var k = 0; k < chip.spans.length; k++)
          ParseHighlight(
            chip.spans[k].start + shift,
            chip.spans[k].end + shift,
            chip.spanKinds != null ? chip.spanKinds![k] : chip.kind,
            chip.spans[k].text,
          ),
    ],
  );
}

/// The cards one parsed chip becomes.
///
/// Almost every chip is one card. A `due` chip is the exception: it owns the date
/// span and the time span (`spanKinds`) and reads as one phrase, `2026-12-03
/// 15:00`, but a date is blue and a time is amber — one card cannot be both. So
/// it becomes one card per span, in the order the words were typed.
List<ParsedChip> _previewChips(Chip chip, List<ProjectRef> projects) {
  final value = chip.value;
  final parts = chip.spanKinds;
  if (chip.kind != 'due' || value is! Due || parts == null) {
    return [
      ParsedChip(
        chip.kind,
        chipLabel(chip, projects: projects),
        spans: chip.spans,
      ),
    ];
  }
  final cards = <({int start, ParsedChip chip})>[];
  for (var i = 0; i < chip.spans.length && i < parts.length; i++) {
    final label = switch (parts[i]) {
      'date' => value.date,
      'time' => value.time,
      _ => null,
    };
    if (label == null) continue;
    cards.add((
      start: chip.spans[i].start,
      chip: ParsedChip(parts[i], label, spans: [chip.spans[i]]),
    ));
  }
  if (cards.isEmpty) {
    return [
      ParsedChip(
        chip.kind,
        chipLabel(chip, projects: projects),
        spans: chip.spans,
      ),
    ];
  }
  cards.sort((a, b) => a.start.compareTo(b.start));
  return [for (final card in cards) card.chip];
}

String todayString() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

String nowString() {
  final now = DateTime.now();
  return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
}
