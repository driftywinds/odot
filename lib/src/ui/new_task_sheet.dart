import 'dart:async';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/recurrence.dart';
import '../data/repo.dart';
import '../i18n/catalog.dart' as l10n;
import '../quickadd/parse.dart' show rebaseDismissed;
import '../quickadd/quickadd.dart' show dismissSpans;
import '../quickadd/tokenize.dart' show Span;
import '../quickadd_bridge.dart';
import 'composer_state.dart';
import 'font_variations.dart';
import 'highlight_controller.dart';
import 'parse_style.dart';
import 'repeat_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

/// The composer behind the plus button: one line to type, a preview of what the
/// line was understood to mean, and the date, time, duration, repeat, priority
/// and project within reach.
///
/// A value set by a control wins over the same value parsed from the line, and
/// clearing the line clears only what the line had contributed — see
/// [ComposerState].
class NewTaskSheet extends StatefulWidget {
  const NewTaskSheet({
    super.key,
    required Repo this.repo,
    required this.projects,
    this.initialProjectId,
    this.initialParent,
  }) : openRepo = null;

  /// The widget can take input immediately, even while SQLite is busy.
  const NewTaskSheet.quickAdd({
    super.key,
    required Future<Repo> Function() this.openRepo,
    this.initialProjectId,
  }) : repo = null,
       projects = const [],
       initialParent = null;

  final Repo? repo;
  final Future<Repo> Function()? openRepo;
  final List<Project> projects;
  final String? initialProjectId;

  /// A task to nest the new one under: the composer opens with the parent chip
  /// filled and the project fixed to the parent's.
  final Task? initialParent;

  @override
  State<NewTaskSheet> createState() => _NewTaskSheetState();
}

class _NewTaskSheetState extends State<NewTaskSheet> {
  final _input = HighlightingController();
  Timer? _debounce;

  late final ComposerState _values;
  Task? _parent;
  List<Task> _allTasks = const [];
  bool _loadingParents = true;
  Repo? _opened;
  List<Project>? _loadedProjects;
  List<Project> get _projects => _loadedProjects ?? widget.projects;
  Future<void>? _opening;
  bool _openFailed = false;
  ParsedLine _parsed = const ParsedLine(title: '');
  bool _saving = false;
  String? _lastParsedText;

  /// Spans a person switched off from their card's cross: the words stay, the
  /// interpretation does not.
  List<Span> _dismissed = const [];

  /// The rail the cards scroll in, and whether the person has taken it over.
  final _rail = ScrollController();
  bool _railTouched = false;
  bool _moreLeft = false;
  bool _moreRight = false;

  /// The repeat sheet's per-task reminder choice, written once the task exists.
  int? _reminderMinutes;
  int? _reminderRepeatMinutes;

  /// Held so the popup can focus the line and raise the keyboard itself: in the
  /// widget's translucent window the autofocus request can land before the window
  /// has input focus, and Android then drops it.
  final _titleFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _parent = widget.initialParent;
    _values = ComposerState(
      projectId: _parent?.projectId ?? widget.initialProjectId,
    );
    _input.addListener(_onChanged);
    _rail.addListener(_updateRailEdges);
    if (widget.openRepo != null) {
      _opening = _prepareQuickAdd();
    } else {
      unawaited(_loadParentCandidates(widget.repo!));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _titleFocus.requestFocus();
      // Wait for the sheet's entrance to finish rather than for a timer, then ask
      // for the keyboard: in the widget's translucent window the first request can
      // be dropped before the window holds focus.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      try {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      } on Object {
        // no text input connection (or none on this platform): nothing to raise
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.removeListener(_onChanged);
    _input.dispose();
    _rail.removeListener(_updateRailEdges);
    _rail.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  Future<void> _prepareQuickAdd() async {
    final Repo repo;
    final List<Project> projects;
    try {
      repo = await widget.openRepo!();
      if (!mounted) return;
      projects = await repo.projects();
    } on Object {
      if (mounted) setState(() => _openFailed = true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _opened = repo;
      _loadedProjects = projects;
      _openFailed = false;
    });
    // Revisit any project phrases typed before the project list arrived.
    if (_input.text.isNotEmpty) {
      _debounce?.cancel();
      _parse(reveal: false);
    }
    unawaited(_loadParentCandidates(repo));
  }

  Future<void> _loadParentCandidates(Repo repo) async {
    try {
      final tasks = await repo.tasks();
      if (!mounted) return;
      setState(() {
        _allTasks = [
          for (final task in tasks)
            if (!task.isDeleted) task,
        ];
        _loadingParents = false;
      });
    } on Object {
      if (mounted) setState(() => _loadingParents = false);
    }
  }

  Future<void> _pickParent() async {
    if (_loadingParents) return;
    final chosen = await showModalBottomSheet<Task>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ParentPicker(
        tasks: _allTasks,
        projects: _projects,
        selectedId: _parent?.id,
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _parent = chosen;
      // A subtask must stay in its parent's project; the project chip is fixed.
      _values.projectId = chosen.projectId;
      _values.claim('project');
    });
  }

  /// Parses after a pause, the way the web app does, so the preview follows the
  /// typing without a request per keystroke.
  void _onChanged() {
    // Setting the highlights notifies this listener too, and so do caret moves;
    // only a change of the text itself needs a new parse.
    if (_input.text == _lastParsedText) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _parse());
  }

  /// Parses the line as it stands. [from] is the text the previous parse saw, so a
  /// dismissal is re-anchored to its words before the parse reads them.
  void _parse({String? from, bool reveal = true}) {
    final line = _input.text;
    _dismissed = rebaseDismissed(
      from ?? _lastParsedText ?? line,
      line,
      _dismissed,
    );
    _lastParsedText = line;
    final parsed = parseLine(
      line,
      today: todayString(),
      now: nowString(),
      projects: _projects,
      dismissed: _dismissed,
    );
    if (!mounted) return;
    setState(() {
      _parsed = parsed;
      _input.highlights = parsed.highlights;
      _values.applyParsed(parsed);
    });
    _afterRail(reveal: reveal);
  }

  /// Switches one card's interpretation off without touching the words: the phrase
  /// turns plain in the line and falls back into the title, and typing it again
  /// reads it again. The spans are re-anchored first, so a card tapped while the
  /// parse is still catching up dismisses the characters it was drawn from.
  void _dismissCard(ParsedChip chip) {
    final line = _input.text;
    final previous = _lastParsedText ?? line;
    final spans = rebaseDismissed(previous, line, chip.spans);
    if (spans.isEmpty) return;
    _debounce?.cancel();
    _dismissed = dismissSpans(
      rebaseDismissed(previous, line, _dismissed),
      spans,
    );
    _parse(from: line, reveal: false);
  }

  /// Marks each end of the rail that still hides cards, so the fade only shows
  /// where there is more to see.
  void _updateRailEdges() {
    if (!mounted) return;
    final left = _rail.hasClients && _rail.position.pixels > 0.5;
    final right =
        _rail.hasClients &&
        _rail.position.pixels < _rail.position.maxScrollExtent - 0.5;
    if (left == _moreLeft && right == _moreRight) return;
    setState(() {
      _moreLeft = left;
      _moreRight = right;
    });
  }

  /// Follows new cards to the end — but only while the rail is untouched. Once a
  /// person has scrolled it at all, the position is theirs; removing a card never
  /// moves it.
  void _afterRail({required bool reveal}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateRailEdges();
      if (!reveal || _railTouched || !_rail.hasClients) return;
      final position = _rail.position;
      if (position.maxScrollExtent <= 0 ||
          position.pixels >= position.maxScrollExtent - 1)
        return;
      _rail.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  /// The cards beside the picker, in one 40 px row that scrolls sideways.
  Widget _cardRail(List<Widget> cards) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (notification) {
        // A drag is the person taking the rail over; a programmatic animate is not.
        if (notification.dragDetails != null) _railTouched = true;
        return false;
      },
      child: _railMask(
        SingleChildScrollView(
          controller: _rail,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.hardEdge,
          child: Row(
            children: [
              for (var i = 0; i < cards.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    right: i == cards.length - 1 ? 0 : 6,
                  ),
                  child: cards[i],
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Fades the cards out at whichever end still hides some, so a half-visible
  /// card reads as "more this way" rather than a cut.
  ///
  /// The mask is always in the tree, even with nothing to fade: adding or
  /// removing it would reparent the scroll view under it and throw its scroll
  /// position away, which cancels the animation that reveals a new card.
  Widget _railMask(Widget child) {
    final clear = Colors.white.withValues(alpha: 0);
    const white = Colors.white;
    final List<Color> colors;
    final List<double> stops;
    if (_moreLeft && _moreRight) {
      colors = [clear, white, white, clear];
      stops = const [0.0, 0.07, 0.93, 1.0];
    } else if (_moreLeft) {
      colors = [clear, white];
      stops = const [0.0, 0.07];
    } else if (_moreRight) {
      colors = [white, clear];
      stops = const [0.93, 1.0];
    } else {
      colors = const [white, white];
      stops = const [0.0, 1.0];
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) =>
          LinearGradient(colors: colors, stops: stops).createShader(rect),
      child: child,
    );
  }

  void _clearDue() => setState(() {
    _values.dueDate = null;
    _values.dueTime = null;
    _values.release('due');
  });

  /// Clears the clock time but keeps the day: the two are separate cards, so the
  /// cross on one must not take the other away.
  void _clearTime() => setState(() {
    _values.dueTime = null;
    if (_values.dueDate == null) {
      _values.release('due');
    } else {
      _values.claim('due');
    }
  });

  void _clearEstimate() => setState(() {
    _values.estimate = null;
    _values.release('estimate');
  });

  void _clearRecurrence() => setState(() {
    _values.recurrence = null;
    _values.release('recurrence');
  });

  void _clearPriority() => setState(() {
    _values.priority = 4;
    _values.release('priority');
  });

  void _clearParent() => setState(() {
    _parent = null;
    _values.release('project');
  });

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _values.dueDate == null
          ? now
          : DateTime.tryParse(_values.dueDate!) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _values.dueDate =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
      _values.claim('due');
    });
  }

  Future<void> _pickTime() async {
    final parts = (_values.dueTime ?? '09:00').split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: int.tryParse(parts.last) ?? 0,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _values.dueTime =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      _values.dueDate ??= todayString();
      _values.claim('due');
    });
  }

  Future<void> _save() async {
    if (_saving || _input.text.trim().isEmpty) return;
    setState(() => _saving = true);
    if (widget.repo == null && _opened == null) {
      if (_openFailed) _opening = _prepareQuickAdd();
      await _opening;
      if (!mounted) return;
      if (_opened == null) {
        setState(() => _saving = false);
        return;
      }
    }
    final repo = widget.repo ?? _opened!;
    // Done can arrive before the preview debounce has parsed the last edit.
    _debounce?.cancel();
    if (_input.text != _lastParsedText) _parse(reveal: false);
    final title = _parsed.title.isNotEmpty ? _parsed.title : _input.text.trim();
    final fields = composeTaskFields(
      parsed: _parsed,
      dueDate: _values.dueDate,
      dueTime: _values.dueTime,
      estimate: _values.estimate,
      recurrence: _values.recurrence,
      priority: _values.priority,
      projectId: _values.projectId,
    );
    // A quick-add line names labels; a task stores ids.
    final named = fields.remove('labels');
    if (named is List && named.isNotEmpty) {
      final ids = await repo.resolveLabelNames(named);
      if (ids.isNotEmpty) fields['labels'] = ids;
    }
    final parent = _parent;
    if (parent != null) {
      fields['parent_id'] = parent.id;
      fields['position'] = await repo.nextChildPosition(parent.id);
    }
    if (!mounted) return;
    final created = await repo.createTask(
      title,
      projectId: parent?.projectId ?? _values.projectId,
      extra: fields,
    );
    if (_reminderMinutes != null) {
      await repo.setTaskReminder(
        created,
        minutes: _reminderMinutes,
        repeatMinutes: _reminderRepeatMinutes,
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  String get _estimateText {
    final minutes = _values.estimate;
    if (minutes == null) return l10n.t('Duration');
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
  }

  String get _projectName {
    if (_parent != null) {
      if (_parent!.projectId == null) return l10n.t('Inbox');
      for (final project in _projects) {
        if (project.id == _parent!.projectId) return project.name;
      }
      return l10n.t('Parent project');
    }
    if (_values.projectId == null) return l10n.t('Inbox');
    for (final project in _projects) {
      if (project.id == _values.projectId) return project.name;
    }
    return l10n.t('Project');
  }

  String get _parentLabel {
    final parent = _parent;
    if (parent == null) return l10n.t('Parent');
    final title = parent.title;
    return title.length > 28 ? '${title.substring(0, 27)}…' : title;
  }

  /// The line under the input: where the task will land, and what is set on it.
  /// The project picker leads one scrolling rail — the line's understanding or the
  /// values a person chose when it understood nothing follow it — so the composer
  /// keeps a constant height however much it parsed, and the picker is still the
  /// first thing in reach.
  ///
  /// Every card wears the icon and colour of the attribute it is — the same pair
  /// the composer's icon bar and the typed line use — so a blue calendar card
  /// means a date whether it was typed or picked.
  List<Widget> _preview(ThemeData theme) {
    final scheme = theme.colorScheme;
    // The sheet paints `scheme.card`; the cards and the line's wash both sit on
    // it, so it is the surface the colours must stay legible against.
    final surface = scheme.surfaceContainerLow;
    Color tint(String kind) => parseKindColor(kind, surface);

    final recognised = <Widget>[
      for (final chip in _parsed.chips)
        // `#project` sets the picker; a card for it would say the same thing twice.
        if (chip.kind != 'project')
          ValueChip(
            icon: parseKindIcon(chip.kind),
            label: chip.label,
            color: tint(chip.kind),
            onClear: () => _dismissCard(chip),
          ),
      // A `#name` that matched no project stays in the title; say so rather than
      // ignoring it silently.
      for (final miss in _parsed.unmatched)
        ValueChip(
          icon: Icons.help_outline,
          label: l10n.t('{v0} — no match', {'v0': miss}),
          muted: true,
        ),
    ];

    final chosen = <Widget>[
      if (_values.dueDate != null)
        ValueChip(
          icon: Icons.event_rounded,
          label: _values.dueDate!,
          color: tint('date'),
          onTap: _pickDate,
          onClear: _clearDue,
        ),
      if (_values.dueTime != null)
        ValueChip(
          icon: Icons.schedule_rounded,
          label: _values.dueTime!,
          color: tint('time'),
          onTap: _pickTime,
          onClear: _clearTime,
        ),
      if (_values.estimate != null)
        ValueChip(
          icon: Icons.timelapse_rounded,
          label: _estimateText,
          color: tint('estimate'),
          onTap: () => _showDurationMenu(),
          onClear: _clearEstimate,
        ),
      if (_values.recurrence != null)
        ValueChip(
          icon: Icons.repeat_rounded,
          label: recurrenceLabelOf(_values.recurrence!),
          color: tint('recurrence'),
          onTap: _showRepeatSheet,
          onClear: _clearRecurrence,
        ),
      if (_values.priority < 4)
        ValueChip(
          icon: Icons.flag_rounded,
          label: 'P${_values.priority}',
          color: tint('priority'),
          onTap: () => _showPriorityMenu(),
          onClear: _clearPriority,
        ),
    ];

    final cards = <Widget>[
      ...(recognised.isNotEmpty ? recognised : chosen),
      if (_parent != null)
        ValueChip(
          icon: Icons.account_tree_outlined,
          label: _parentLabel,
          color: tint('parent'),
          onTap: _pickParent,
          onClear: _clearParent,
        ),
    ];

    // The picker is the one project control, whether the line set it or a tap did,
    // and it leads the rail so the project is always the first card to hand.
    final nothingSet = cards.isEmpty && _values.projectId == null;
    return [
      _cardRail([
        ValueChip(
          icon: _values.projectId == null
              ? Icons.inbox_outlined
              : Icons.folder_outlined,
          label: _projectName,
          muted: _values.projectId == null,
          color: _values.projectId == null ? null : tint('project'),
          dropdown: _parent == null,
          onTap: _parent == null && (widget.repo != null || _opened != null)
              ? () => _showProjectMenu()
              : null,
        ),
        ...cards,
      ]),
      if (nothingSet)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _input.text.trim().isEmpty
                ? l10n.t('Type a task — "call Sam tomorrow 3pm p1 +#work 30m"')
                : l10n.t('No date, repeat or project understood yet'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // A picker opened during a pending save would intercept the sheet's pop.
    return ExcludeFocus(
      excluding: _saving,
      child: AbsorbPointer(absorbing: _saving, child: _editor(context)),
    );
  }

  Widget _editor(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      readOnly: _saving,
                      focusNode: _titleFocus,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: l10n.t('What needs doing?'),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                      ),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontVariations: alloWeightOrNull(FontWeight.w600),
                      ),
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_upward),
                    tooltip: l10n.t('Add task'),
                  ),
                ],
              ),
              if (_openFailed)
                Text(l10n.t('Could not open your tasks. Press Add to retry.')),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _preview(theme),
                ),
              ),
              const Divider(),
              const SizedBox(height: 8),
              PropIconBar(
                columns: 6,
                children: [
                  PropIconButton(
                    icon: Icons.event_rounded,
                    tooltip: l10n.t('Date'),
                    active: _values.dueDate != null,
                    onTap: _pickDate,
                  ),
                  PropIconButton(
                    icon: Icons.schedule_rounded,
                    tooltip: l10n.t('Time'),
                    active: _values.dueTime != null,
                    onTap: _pickTime,
                  ),
                  PropIconButton(
                    icon: Icons.timelapse_rounded,
                    tooltip: l10n.t('Duration'),
                    active: _values.estimate != null,
                    onTap: () => _showDurationMenu(),
                  ),
                  PropIconButton(
                    icon: Icons.repeat_rounded,
                    tooltip: l10n.t('Repeat'),
                    active: _values.recurrence != null,
                    onTap: _showRepeatSheet,
                  ),
                  PropIconButton(
                    icon: Icons.flag_rounded,
                    tooltip: l10n.t('Priority'),
                    active: _values.priority < 4,
                    color: priorityColor(_values.priority, theme.colorScheme),
                    onTap: () => _showPriorityMenu(),
                  ),
                  PropIconButton(
                    icon: Icons.account_tree_outlined,
                    tooltip: l10n.t('Parent'),
                    active: _parent != null,
                    onTap: _loadingParents ? null : _pickParent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDurationMenu() async {
    const presets = [15, 30, 45, 60, 90, 120, 180, 240];
    final choice = await showChoiceSheet<int>(
      context,
      title: l10n.t('Duration'),
      selected: _values.estimate,
      items: [
        for (final minutes in presets)
          ChoiceItem(minutes, _durationLabel(minutes)),
      ],
    );
    if (choice == null || !mounted) return;
    setState(() {
      _values.estimate = choice;
      _values.claim('estimate');
    });
  }

  static String _durationLabel(int minutes) => minutes < 60
      ? '${minutes}m'
      : (minutes % 60 == 0
            ? '${minutes ~/ 60}h'
            : '${minutes ~/ 60}h ${minutes % 60}m');

  Future<void> _showRepeatSheet() async {
    final due = _values.dueDate == null
        ? null
        : <String, Object?>{'date': _values.dueDate, 'time': ?_values.dueTime};
    final result = await showRepeatSheet(
      context,
      today: todayString(),
      due: due,
      recurrence: _values.recurrence ?? '',
      reminderMinutes: _reminderMinutes,
      repeatMinutes: _reminderRepeatMinutes,
    );
    if (result == null || !mounted) return;
    setState(() {
      final rule = result.rule.trim();
      _values.recurrence = rule.isEmpty ? null : rule;
      if (rule.isEmpty) {
        _values.release('recurrence');
      } else {
        _values.claim('recurrence');
      }
      if (result.due == null) {
        _values.dueDate = null;
        _values.dueTime = null;
        _values.release('due');
      } else {
        _values.dueDate = result.due!['date']?.toString();
        _values.dueTime = result.due!['time']?.toString();
        _values.claim('due');
      }
      _reminderMinutes = result.reminderMinutes;
      _reminderRepeatMinutes = result.repeatMinutes;
    });
  }

  Future<void> _showPriorityMenu() async {
    final choice = await showChoiceSheet<int>(
      context,
      title: l10n.t('Priority'),
      selected: _values.priority,
      items: [
        ChoiceItem(1, l10n.t('P1 — highest'), icon: Icons.flag_rounded),
        ChoiceItem(2, l10n.t('P2'), icon: Icons.flag_rounded),
        ChoiceItem(3, l10n.t('P3'), icon: Icons.flag_rounded),
        ChoiceItem(
          4,
          l10n.t('P4 — default'),
          icon: Icons.outlined_flag_rounded,
        ),
      ],
    );
    if (choice == null || !mounted) return;
    setState(() {
      _values.priority = choice;
      _values.claim('priority');
    });
  }

  Future<void> _showProjectMenu() async {
    // The Inbox is the empty id, so that a dismissed sheet (null) is told apart
    // from choosing it.
    final choice = await showChoiceSheet<String>(
      context,
      title: l10n.t('Project'),
      selected: _values.projectId ?? '',
      items: [
        ChoiceItem('', l10n.t('Inbox'), icon: Icons.inbox_outlined),
        for (final project in _projects)
          if (!project.isDeleted && !project.isArchived)
            ChoiceItem(project.id, project.name, icon: Icons.folder_outlined),
      ],
    );
    if (choice == null || !mounted) return;
    setState(() {
      _values.projectId = choice.isEmpty ? null : choice;
      _values.claim('project');
    });
  }
}

class _ParentPicker extends StatefulWidget {
  const _ParentPicker({
    required this.tasks,
    required this.projects,
    this.selectedId,
  });

  final List<Task> tasks;
  final List<Project> projects;
  final String? selectedId;

  @override
  State<_ParentPicker> createState() => _ParentPickerState();
}

class _ParentPickerState extends State<_ParentPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final projectNames = {
      for (final project in widget.projects) project.id: project.name,
    };
    final shown = [
      for (final task in widget.tasks)
        if (query.isEmpty ||
            task.title.toLowerCase().contains(query) ||
            (projectNames[task.projectId] ?? '').toLowerCase().contains(query))
          task,
    ].take(300).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('Make it a subtask of…'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  autofocus: false,
                  decoration: InputDecoration(
                    hintText: l10n.t('Search tasks or projects'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: widget.tasks.isEmpty
                ? Center(
                    child: Text(
                      l10n.t('No tasks to nest under yet.'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : shown.isEmpty
                ? Center(
                    child: Text(
                      l10n.t('No task matches “{v0}”.', {
                        'v0': _search.text.trim(),
                      }),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final task = shown[index];
                      return ListTile(
                        leading: Icon(
                          task.parentId == null
                              ? Icons.check_circle_outline
                              : Icons.subdirectory_arrow_right,
                          size: 20,
                        ),
                        title: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            projectNames[task.projectId] ?? l10n.t('Inbox'),
                            if (task.parentId != null) 'already a subtask',
                            if (task.isCompleted) 'completed',
                          ].join(' · '),
                        ),
                        trailing: task.id == widget.selectedId
                            ? const Icon(Icons.check_rounded, size: 20)
                            : null,
                        onTap: () => Navigator.of(context).pop(task),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// What the composer will write: each control value when the person set one,
/// otherwise what the line was parsed into.
Map<String, Object?> composeTaskFields({
  required ParsedLine parsed,
  required int priority,
  String? dueDate,
  String? dueTime,
  int? estimate,
  String? recurrence,
  String? projectId,
}) {
  final parsedDue = parsed.fields['due'];
  final due = dueDate != null
      ? <String, Object?>{'date': dueDate, 'time': ?dueTime}
      : parsedDue;
  final minutes =
      estimate ?? (parsed.fields['estimate_minutes'] as num?)?.toInt();
  final repeat = recurrence ?? parsed.fields['recurrence']?.toString();
  final rank = priority != 4
      ? priority
      : ((parsed.fields['priority'] as num?)?.toInt() ?? 4);

  return <String, Object?>{
    'priority': rank,
    'due': ?due,
    'estimate_minutes': ?minutes,
    if (repeat != null && repeat.isNotEmpty) 'recurrence': repeat,
    // Everything else the line set (labels, start, sector…).
    // shortcut: reminders and spent time are not written yet — they need their
    // own calls (a reminder, a time entry), so they are dropped rather than sent
    // as task fields the server would refuse.
    for (final entry in parsed.fields.entries)
      if (!const {
        'due',
        'priority',
        'estimate_minutes',
        'recurrence',
        'project_id',
        'title',
        'labels',
        'reminders',
        'spent_minutes',
      }.contains(entry.key))
        entry.key: entry.value,
  };
}
