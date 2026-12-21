import 'dart:async';

import 'package:flutter/gestures.dart'
    show GestureRecognizer, TapGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../i18n/catalog.dart' as l10n;
import 'font_variations.dart';

/// Markdown notes with tappable checklists.
///
/// OpenTodo's rich editor stores notes twice: `description` is the Markdown
/// projection and `notes_doc` is the Yjs document. A plain-text editor writes
/// `description`; the rich client folds a newer description into `notes_doc`
/// (reconcileNote in OpenTodo's ops.ts), which is the compatibility path this
/// field follows. The document is never erased from here.
///
/// Behaviour:
///  * An empty note opens straight into the editor; a written note shows its
///    rendered Markdown, and one tap on it starts editing with the keyboard up
///    and the caret at the end.
///  * The field grows with its text instead of scrolling inside itself.
///  * Saves are debounced and serialised: at most one is in flight, the last
///    keystrokes are always written, and closing the screen flushes them.
///  * The formatting toolbar shows only while the field has focus, and acts on
///    the current line(s) (so "heading" toggles the line, not the caret spot).
class NotesField extends StatefulWidget {
  const NotesField({
    super.key,
    required this.controller,
    required this.onSave,
    this.onLink,
    this.onOpenHref,
    this.focusNode,
    this.autofocus = false,
    this.inlineToolbar = true,
    this.minLines = 6,
  });

  final TextEditingController controller;
  final Future<void> Function() onSave;

  /// Opens a picker for a note/task/project mention. When null, the toolbar
  /// keeps the generic Markdown-link button.
  final Future<void> Function()? onLink;

  /// Called with a mention's href (`?note=ID`, `?task=ID`, `?project=ID`) when
  /// it is tapped in the rendered note. When null, links are only styled.
  final void Function(String href)? onOpenHref;

  /// Lets the host watch focus (to show its own toolbar) or move it.
  final FocusNode? focusNode;

  /// Focus the editor on first build when the note is empty.
  final bool autofocus;

  /// Draw the formatting toolbar inside the card while focused. A full-screen
  /// host turns this off and docks a [NotesToolbar] above the keyboard itself.
  final bool inlineToolbar;

  final int minLines;

  @override
  State<NotesField> createState() => _NotesFieldState();
}

enum _SaveState { idle, saving, saved }

class _NotesFieldState extends State<NotesField> {
  late bool _editing = widget.controller.text.trim().isEmpty;
  late bool _empty = widget.controller.text.trim().isEmpty;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  Timer? _saveTimer;
  Future<void>? _inflight;
  bool _dirty = false;
  _SaveState _save = _SaveState.idle;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _focus.addListener(_onFocusChanged);
    if (widget.autofocus && _editing) _focusLater();
  }

  @override
  void didUpdateWidget(NotesField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocusChanged);
      _focus.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    widget.controller.removeListener(_onTextChanged);
    _focus.removeListener(_onFocusChanged);
    _ownFocus?.dispose();
    // The screen can close inside the debounce; keep the last keystrokes.
    unawaited(_flush(notify: false));
    super.dispose();
  }

  void _focusLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onTextChanged() {
    if (!mounted) return;
    final empty = widget.controller.text.trim().isEmpty;
    if (empty != _empty) setState(() => _empty = empty);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), () {
      unawaited(_flush());
    });
  }

  /// Writes the note now. Overlapping calls fold into one follow-up write, so
  /// two saves never race and the last text always wins.
  Future<void> _flush({bool notify = true}) async {
    _saveTimer?.cancel();
    final running = _inflight;
    if (running != null) {
      _dirty = true;
      return running;
    }
    final run = () async {
      do {
        _dirty = false;
        await widget.onSave();
      } while (_dirty);
    }();
    _inflight = run;
    if (notify && mounted) setState(() => _save = _SaveState.saving);
    try {
      await run;
    } finally {
      _inflight = null;
      if (notify && mounted) setState(() => _save = _SaveState.saved);
    }
  }

  Future<void> _toggleChecklist(int index) async {
    final text = widget.controller.text;
    final pattern = RegExp(
      r'^(\s*(?:[-*+]|\d+[.)])\s+\[)([ xX])(\])',
      multiLine: true,
    );
    var seen = 0;
    final changed = text.replaceAllMapped(pattern, (match) {
      if (seen++ != index) return match[0]!;
      final checked = match[2]!.toLowerCase() == 'x';
      return '${match[1]}${checked ? ' ' : 'x'}${match[3]}';
    });
    if (changed == text) return;
    widget.controller.value = TextEditingValue(
      text: changed,
      selection: widget.controller.selection,
    );
    await _flush();
  }

  void _startEditing() {
    setState(() => _editing = true);
    final controller = widget.controller;
    if (!controller.selection.isValid) {
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    }
    _focusLater();
  }

  Future<void> _done() async {
    _focus.unfocus();
    await _flush();
    if (!mounted) return;
    if (widget.controller.text.trim().isNotEmpty) {
      setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = widget.controller.text;
    final focused = _focus.hasFocus;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _editing && focused ? scheme.primary : scheme.outlineVariant,
          width: _editing && focused ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.t('Notes'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontVariations: alloWeightOrNull(FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 10),
                if (_save != _SaveState.idle)
                  Text(
                    _save == _SaveState.saving
                        ? l10n.t('Saving…')
                        : l10n.t('Saved'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                const Spacer(),
                if (_editing)
                  // Not "Done": the task sheet already has a Done button that closes it.
                  TextButton(onPressed: _done, child: Text(l10n.t('Preview')))
                else
                  IconButton(
                    tooltip: l10n.t('Edit notes'),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    onPressed: _startEditing,
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          if (_editing) ...[
            if (widget.inlineToolbar && focused)
              ColoredBox(
                color: scheme.surfaceContainerLow,
                child: NotesToolbar(
                  controller: widget.controller,
                  focusNode: _focus,
                  onLink: widget.onLink,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                minLines: widget.minLines,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                cursorColor: scheme.primary,
                inputFormatters: const [MarkdownListFormatter()],
                decoration: InputDecoration(
                  hintText: _empty
                      ? l10n.t('Write notes — Markdown and checklists work.')
                      : null,
                  hintStyle: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                // Tapping elsewhere saves but keeps the keyboard and the
                // toolbar; "Preview" is the explicit way out.
                onTapOutside: (_) => unawaited(_flush()),
              ),
            ),
          ] else
            InkWell(
              onTap: _startEditing,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                child: _empty
                    ? Row(
                        children: [
                          Icon(
                            Icons.notes_rounded,
                            size: 19,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.t(
                                'Add notes — Markdown and checklists supported',
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      )
                    : _MarkdownView(
                        data: text,
                        onToggleChecklist: _toggleChecklist,
                        onOpenHref: widget.onOpenHref,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Line- and selection-aware Markdown edits, shared by every toolbar.
abstract final class MarkdownEdit {
  static final _anyMarker = RegExp(
    r'^(\s*)(?:[-*+]\s+\[[ xX]\]\s+|[-*+]\s+|\d+[.)]\s+|#{1,6}\s+|>\s?)',
  );
  static final _kinds = <String, RegExp>{
    '- [ ] ': RegExp(r'^\s*[-*+]\s+\[[ xX]\]\s+'),
    '- ': RegExp(r'^\s*[-*+]\s+(?!\[[ xX]\]\s)'),
    '1. ': RegExp(r'^\s*\d+[.)]\s+'),
    '## ': RegExp(r'^\s*#{1,6}\s+'),
    '> ': RegExp(r'^\s*>\s?'),
  };

  static (int, int) _range(TextEditingController c) {
    final text = c.text;
    final sel = c.selection;
    final start = sel.isValid
        ? sel.start.clamp(0, text.length).toInt()
        : text.length;
    final end = sel.isValid ? sel.end.clamp(start, text.length).toInt() : start;
    return (start, end);
  }

  /// Wraps the selection in [before]/[after], or unwraps it when it is already
  /// wrapped. With no selection it drops the caret between the markers.
  static void wrap(TextEditingController c, String before, String after) {
    final text = c.text;
    final (start, end) = _range(c);
    final selected = text.substring(start, end);
    final surrounded =
        start >= before.length &&
        end + after.length <= text.length &&
        text.startsWith(before, start - before.length) &&
        text.startsWith(after, end);
    if (surrounded) {
      final unwrapped = text
          .replaceRange(end, end + after.length, '')
          .replaceRange(start - before.length, start, '');
      c.value = TextEditingValue(
        text: unwrapped,
        selection: TextSelection(
          baseOffset: start - before.length,
          extentOffset: end - before.length,
        ),
      );
      return;
    }
    c.value = TextEditingValue(
      text: text.replaceRange(start, end, '$before$selected$after'),
      selection: selected.isEmpty
          ? TextSelection.collapsed(offset: start + before.length)
          : TextSelection(
              baseOffset: start + before.length,
              extentOffset: start + before.length + selected.length,
            ),
    );
  }

  /// Rewrites every line the selection touches.
  static void _mapLines(
    TextEditingController c,
    String Function(String line, int index) edit, {
    bool skipBlank = true,
  }) {
    final text = c.text;
    final (start, end) = _range(c);
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final probe = end > start && text[end - 1] == '\n' ? end - 1 : end;
    final found = text.indexOf('\n', probe);
    final lineEnd = found < 0 ? text.length : found;
    final lines = text.substring(lineStart, lineEnd).split('\n');
    final single = lines.length == 1;
    var n = 0;
    final out = [
      for (final line in lines)
        (skipBlank && !single && line.trim().isEmpty) ? line : edit(line, n++),
    ];
    final block = out.join('\n');
    final replaced = text.replaceRange(lineStart, lineEnd, block);
    if (single && start == end) {
      final delta = block.length - (lineEnd - lineStart);
      c.value = TextEditingValue(
        text: replaced,
        selection: TextSelection.collapsed(
          offset: (start + delta)
              .clamp(lineStart, lineStart + block.length)
              .toInt(),
        ),
      );
    } else {
      c.value = TextEditingValue(
        text: replaced,
        selection: TextSelection(
          baseOffset: lineStart,
          extentOffset: lineStart + block.length,
        ),
      );
    }
  }

  /// Toggles a line prefix (`- `, `- [ ] `, `1. `, `## `, `> `) on the current
  /// line(s): present on all of them removes it, otherwise it replaces whatever
  /// list/heading/quote marker was there.
  static void linePrefix(TextEditingController c, String prefix) {
    final kind = _kinds[prefix]!;
    final text = c.text;
    final (start, end) = _range(c);
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final probe = end > start && text[end - 1] == '\n' ? end - 1 : end;
    final found = text.indexOf('\n', probe);
    final lines = text
        .substring(lineStart, found < 0 ? text.length : found)
        .split('\n');
    final all = lines
        .where((l) => l.trim().isNotEmpty || lines.length == 1)
        .every(kind.hasMatch);
    _mapLines(c, (line, i) {
      final match = _anyMarker.firstMatch(line);
      final indent = match?[1] ?? RegExp(r'^\s*').firstMatch(line)![0]!;
      final rest = match == null
          ? line.trimLeft()
          : line.substring(match[0]!.length);
      if (all) return '$indent$rest';
      final mark = prefix == '1. ' ? '${i + 1}. ' : prefix;
      return '$indent$mark$rest';
    });
  }

  /// Indents or outdents the current line(s) by two spaces, for nested lists.
  static void indent(TextEditingController c, {bool outdent = false}) {
    _mapLines(c, (line, _) {
      if (!outdent) return '  $line';
      if (line.startsWith('  ')) return line.substring(2);
      if (line.startsWith('\t') || line.startsWith(' ')) {
        return line.substring(1);
      }
      return line;
    }, skipBlank: false);
  }
}

/// The formatting row. It works on [controller] directly, so it can sit inside
/// the field's card or be docked above the keyboard by a full-screen editor.
class NotesToolbar extends StatelessWidget {
  const NotesToolbar({
    super.key,
    required this.controller,
    this.focusNode,
    this.onLink,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final Future<void> Function()? onLink;

  void _after(VoidCallback edit) {
    edit();
    focusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final onLink = this.onLink;
    final buttons = <Widget>[
      _button(
        Icons.check_box_outlined,
        l10n.t('Checklist'),
        () => _after(() => MarkdownEdit.linePrefix(controller, '- [ ] ')),
      ),
      _button(
        Icons.format_list_bulleted_rounded,
        l10n.t('Bullet list'),
        () => _after(() => MarkdownEdit.linePrefix(controller, '- ')),
      ),
      _button(
        Icons.format_list_numbered_rounded,
        l10n.t('Numbered list'),
        () => _after(() => MarkdownEdit.linePrefix(controller, '1. ')),
      ),
      _button(
        Icons.format_indent_increase_rounded,
        l10n.t('Indent'),
        () => _after(() => MarkdownEdit.indent(controller)),
      ),
      _button(
        Icons.format_indent_decrease_rounded,
        l10n.t('Outdent'),
        () => _after(() => MarkdownEdit.indent(controller, outdent: true)),
      ),
      _button(
        Icons.title_rounded,
        l10n.t('Heading'),
        () => _after(() => MarkdownEdit.linePrefix(controller, '## ')),
      ),
      _button(
        Icons.format_bold_rounded,
        l10n.t('Bold'),
        () => _after(() => MarkdownEdit.wrap(controller, '**', '**')),
      ),
      _button(
        Icons.format_italic_rounded,
        l10n.t('Italic'),
        () => _after(() => MarkdownEdit.wrap(controller, '_', '_')),
      ),
      _button(
        Icons.format_quote_rounded,
        l10n.t('Quote'),
        () => _after(() => MarkdownEdit.linePrefix(controller, '> ')),
      ),
      _button(
        Icons.code_rounded,
        l10n.t('Code'),
        () => _after(() => MarkdownEdit.wrap(controller, '`', '`')),
      ),
      if (onLink != null)
        _button(
          Icons.link_rounded,
          l10n.t('Link note, task or project'),
          () async {
            await onLink();
            focusNode?.requestFocus();
          },
        )
      else
        _button(
          Icons.link_rounded,
          l10n.t('Link'),
          () => _after(() => MarkdownEdit.wrap(controller, '[', '](https://)')),
        ),
    ];
    // A tap on a toolbar button must not pull focus (and the keyboard) away
    // from the text field.
    return ExcludeFocus(
      child: SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: buttons,
        ),
      ),
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback onTap) =>
      IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 20),
        onPressed: onTap,
      );
}

/// Continues Markdown list markers when Enter is pressed, and removes the
/// marker when Enter is pressed again on an empty item.
///
/// This mirrors the behaviour of the editor on OpenTodo's web app: `- item`
/// becomes `- item\n- `, `1. item` becomes `2. `, and a checklist continues
/// unchecked. A second Enter on the empty item exits the list instead of
/// creating an endless run of markers.
class MarkdownListFormatter extends TextInputFormatter {
  const MarkdownListFormatter();

  static final _checklist = RegExp(r'^(\s*)([-*+])\s+\[([ xX])\]\s+(.*)$');
  static final _numbered = RegExp(r'^(\s*)(\d+)([.)])\s+(.*)$');
  static final _bullet = RegExp(r'^(\s*)([-*+])\s+(.*)$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Only a single newline insertion is ours. Pasting text, deleting text and
    // IME composition keep their normal behaviour.
    if (newValue.composing.isValid) return newValue;
    if (oldValue.selection.isValid == false ||
        newValue.selection.isValid == false)
      return newValue;
    if (newValue.text.length != oldValue.text.length + 1) return newValue;
    final cursor = newValue.selection.baseOffset;
    if (cursor <= 0 || cursor > newValue.text.length) return newValue;
    if (newValue.text[cursor - 1] != '\n') return newValue;
    if (newValue.text.replaceRange(cursor - 1, cursor, '') != oldValue.text)
      return newValue;
    if (oldValue.selection.baseOffset != cursor - 1) return newValue;

    final before = oldValue.text.substring(0, cursor - 1);
    final lineStart = before.lastIndexOf('\n') + 1;
    final lineEnd = oldValue.text.indexOf('\n', cursor - 1);
    final end = lineEnd < 0 ? oldValue.text.length : lineEnd;
    final line = oldValue.text.substring(lineStart, end);
    final offsetInLine = cursor - 1 - lineStart;

    final checklist = _checklist.firstMatch(line);
    final numbered = _numbered.firstMatch(line);
    final bullet = _bullet.firstMatch(line);
    if (checklist == null && numbered == null && bullet == null)
      return newValue;

    final String prefix;
    final String next;
    if (checklist != null) {
      final indent = checklist[1]!;
      final marker = checklist[2]!;
      final content = checklist[4]!;
      final prefixEnd = line.length - content.length;
      prefix = line.substring(0, prefixEnd);
      next = '$indent$marker [ ] ';
    } else if (numbered != null) {
      final content = numbered[4]!;
      final prefixEnd = line.length - content.length;
      prefix = line.substring(0, prefixEnd);
      final number = int.tryParse(numbered[2]!) ?? 1;
      next = '${numbered[1]}${number + 1}${numbered[3]} ';
    } else {
      final content = bullet![3]!;
      final prefixEnd = line.length - content.length;
      prefix = line.substring(0, prefixEnd);
      next = '${bullet[1]}${bullet[2]} ';
    }

    // A line that is only its marker: pressing Enter leaves the list and
    // restores the blank line that was there before the marker appeared.
    if (line.substring(prefix.length).trim().isEmpty &&
        offsetInLine >= prefix.length) {
      final cleaned = oldValue.text.replaceRange(
        lineStart,
        lineStart + prefix.length,
        '',
      );
      return TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: lineStart),
      );
    }

    final value = newValue.text.replaceRange(cursor, cursor, next);
    return TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: cursor + next.length),
    );
  }
}

class _MarkdownView extends StatefulWidget {
  const _MarkdownView({
    required this.data,
    required this.onToggleChecklist,
    this.onOpenHref,
  });

  final String data;
  final Future<void> Function(int index) onToggleChecklist;
  final void Function(String href)? onOpenHref;

  @override
  State<_MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<_MarkdownView> {
  final _recognizers = <GestureRecognizer>[];
  List<md.Node>? _document;
  String? _parsed;

  void _release() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Parse only when the text changed; link recognizers are rebuilt with the
    // spans and released with them.
    if (_parsed != widget.data) {
      _document = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored)
          .parse(widget.data);
      _parsed = widget.data;
    }
    _release();
    final render = _Renderer(
      context,
      widget.onToggleChecklist,
      widget.onOpenHref,
      _recognizers,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final node in _document!) ?render.block(node)],
    );
  }
}

class _Renderer {
  _Renderer(
    this.context,
    this.onToggleChecklist,
    this.onOpenHref,
    this.recognizers,
  );

  final BuildContext context;
  final Future<void> Function(int index) onToggleChecklist;
  final void Function(String href)? onOpenHref;
  final List<GestureRecognizer> recognizers;
  int _checkboxes = 0;

  ThemeData get theme => Theme.of(context);

  Widget? block(md.Node node) {
    if (node is md.Text) {
      final text = node.text.trim();
      return text.isEmpty
          ? null
          : Text(text, style: theme.textTheme.bodyMedium);
    }
    if (node is! md.Element) return null;
    switch (node.tag) {
      case 'p':
        final spans = inline(node.children ?? const []);
        return spans.isEmpty
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text.rich(
                  TextSpan(children: spans),
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                ),
              );
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
        final size = switch (node.tag) {
          'h1' => theme.textTheme.titleLarge,
          'h2' => theme.textTheme.titleMedium,
          _ => theme.textTheme.titleSmall,
        };
        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Text.rich(
            TextSpan(children: inline(node.children ?? const [])),
            style: size?.copyWith(
              fontWeight: FontWeight.w800,
              fontVariations: alloWeightOrNull(FontWeight.w800),
            ),
          ),
        );
      case 'ul':
      case 'ol':
        return _list(node);
      case 'blockquote':
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: theme.colorScheme.primary, width: 3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final child in node.children ?? const []) ?block(child),
            ],
          ),
        );
      case 'pre':
        final code = node.textContent.trimRight();
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
        );
      case 'hr':
        return Divider(height: 18, color: theme.colorScheme.outlineVariant);
      case 'table':
        return _table(node);
      case 'li':
        return _listItem(node);
      case 'input':
        return _checkbox(node);
      default:
        final spans = inline(node.children ?? const []);
        return spans.isEmpty ? null : Text.rich(TextSpan(children: spans));
    }
  }

  Widget _list(md.Element node) {
    final ordered = node.tag == 'ol';
    var number = 1;
    final rows = <Widget>[];
    for (final child in node.children ?? const []) {
      if (child is! md.Element || child.tag != 'li') continue;
      final inputs = (child.children ?? const [])
          .whereType<md.Element>()
          .where((e) => e.tag == 'input')
          .toList();
      final rest = (child.children ?? const [])
          .where((e) => e is! md.Element || e.tag != 'input')
          .toList();
      final content = <Widget>[for (final item in rest) ?block(item)];
      final marker = ordered ? '${number++}.' : '•';
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (inputs.isNotEmpty)
                _checkbox(inputs.first)
              else
                SizedBox(
                  width: 22,
                  child: Text(
                    marker,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _listItem(md.Element node) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final child in node.children ?? const []) ?block(child)],
  );

  Widget _checkbox(md.Element node) {
    final checked = node.attributes['checked'] == 'true';
    final index = _checkboxes++;
    return Semantics(
      button: true,
      checked: checked,
      label: checked
          ? l10n.t('Checked checklist item')
          : l10n.t('Unchecked checklist item'),
      child: InkResponse(
        onTap: () => unawaited(onToggleChecklist(index)),
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.only(right: 4, top: 2),
          child: Icon(
            checked
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank_rounded,
            size: 20,
            color: checked
                ? theme.colorScheme.primary
                : theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }

  Widget _table(md.Element node) {
    final rows = <TableRow>[];
    for (final section in (node.children ?? const []).whereType<md.Element>()) {
      for (final row
          in (section.children ?? const []).whereType<md.Element>()) {
        if (row.tag != 'tr') continue;
        final cells = <Widget>[];
        for (final cell in (row.children ?? const []).whereType<md.Element>()) {
          cells.add(
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text.rich(
                TextSpan(children: inline(cell.children ?? const [])),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: cell.tag == 'th' ? FontWeight.w700 : null,
                  fontVariations: alloWeightOrNull(
                    cell.tag == 'th' ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ),
          );
        }
        if (cells.isNotEmpty) rows.add(TableRow(children: cells));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Table(
        border: TableBorder.all(color: theme.colorScheme.outlineVariant),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        children: rows,
      ),
    );
  }

  List<InlineSpan> inline(List<md.Node> nodes, {TextStyle? style}) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      if (node is md.Text) {
        spans.add(TextSpan(text: node.text, style: style));
      } else if (node is md.Element) {
        switch (node.tag) {
          case 'strong':
            spans.addAll(
              inline(
                node.children ?? const [],
                style: (style ?? const TextStyle()).merge(
                  TextStyle(
                    fontWeight: FontWeight.w700,
                    fontVariations: alloWeightOrNull(FontWeight.w700),
                  ),
                ),
              ),
            );
          case 'em':
            spans.addAll(
              inline(
                node.children ?? const [],
                style: (style ?? const TextStyle()).merge(
                  const TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
            );
          case 'code':
            spans.add(
              TextSpan(
                text: node.textContent,
                style: (style ?? const TextStyle()).merge(
                  TextStyle(
                    fontFamily: 'monospace',
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ),
            );
          case 'a':
            final href = node.attributes['href'] ?? '';
            // Mentions (`?note=ID`) open inside the app; a web link stays
            // styled only, because the app has no browser launcher.
            TapGestureRecognizer? tap;
            if (onOpenHref != null && href.startsWith('?')) {
              tap = TapGestureRecognizer()..onTap = () => onOpenHref!(href);
              recognizers.add(tap);
            }
            final linkStyle = (style ?? const TextStyle()).merge(
              TextStyle(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
            );
            for (final span in inline(
              node.children ?? const [],
              style: linkStyle,
            )) {
              spans.add(
                span is TextSpan && tap != null
                    ? TextSpan(
                        text: span.text,
                        style: span.style,
                        children: span.children,
                        recognizer: tap,
                      )
                    : span,
              );
            }
          case 'br':
            spans.add(const TextSpan(text: '\n'));
          case 'softbreak':
            spans.add(const TextSpan(text: ' '));
          case 'input':
            break;
          default:
            spans.addAll(inline(node.children ?? const [], style: style));
        }
      }
    }
    return spans;
  }
}
