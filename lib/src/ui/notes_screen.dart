import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../i18n/catalog.dart' as l10n;
import 'font_variations.dart';
import 'notes_field.dart';
import 'task_sheet.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Shared helpers: every place a note can be reached from goes through these, so
// the editor, the daily-note rule and the "new note" rule exist exactly once.
// ---------------------------------------------------------------------------

/// `YYYY-MM-DD` for [day], the key a daily note is stored under.
String noteDayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// A one-line plain-text preview of Markdown: links keep their label, headings,
/// quotes, list and checkbox markers go.
String notePreview(String body) {
  var text = body.replaceAllMapped(
    RegExp(r'\[([^\]]*)\]\([^)]*\)'),
    (m) => m[1] ?? '',
  );
  text = text
      .split('\n')
      .map(
        (line) => line
            .replaceFirst(RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+\[[ xX]\]\s*'), '')
            .replaceFirst(RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+'), '')
            .replaceFirst(RegExp(r'^\s*(?:#{1,6}|>)\s*'), '')
            .trim(),
      )
      .where((line) => line.isNotEmpty)
      .join(' · ');
  return text.replaceAll(RegExp(r'[*_`~]'), '').trim();
}

/// Friendly label for a daily note's day: "Today", "Yesterday" or "Mon 3 Dec".
String dailyNoteLabel(String day) {
  final parsed = DateTime.tryParse(day);
  if (parsed == null) return day;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(
    parsed.year,
    parsed.month,
    parsed.day,
  ).difference(today).inDays;
  if (diff == 0) return l10n.t('Today');
  if (diff == -1) return l10n.t('Yesterday');
  if (diff == 1) return l10n.t('Tomorrow');
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final year = parsed.year == now.year ? '' : ' ${parsed.year}';
  return '${weekdays[parsed.weekday - 1]} ${parsed.day} '
      '${months[parsed.month - 1]}$year';
}

/// Opens the editor for one note document and returns when it is closed.
Future<void> openNoteEditor(
  BuildContext context,
  AppState state, {
  required String entity,
  required String id,
  required String title,
  required String body,
}) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => NoteEditorScreen(
      state: state,
      entity: entity,
      id: id,
      title: title,
      body: body,
    ),
  ),
);

/// Opens (creating on first use) the daily note for [day].
Future<void> openDailyNote(
  BuildContext context,
  AppState state, {
  String? day,
}) async {
  final note = await state.repo!.dailyNote(day ?? noteDayKey(DateTime.now()));
  if (!context.mounted) return;
  await openNoteEditor(
    context,
    state,
    entity: 'note',
    id: note.id,
    title: note.title,
    body: note.description,
  );
}

/// Makes a standalone note (optionally inside [projectId]) and opens it.
Future<void> openNewNote(
  BuildContext context,
  AppState state, {
  String? projectId,
}) async {
  final note = await state.repo!.createNote(projectId: projectId);
  if (!context.mounted) return;
  await openNoteEditor(
    context,
    state,
    entity: 'note',
    id: note.id,
    title: '',
    body: '',
  );
}

/// What the "New note" button does: open today's daily note (always the same
/// one for the day) or start a new blank note. Chosen in Settings and kept on
/// this device with the other view preferences.
const newNoteModeKey = 'ui.new_note_mode';
const newNoteModes = {
  'daily': "Today's daily note (the same one all day)",
  'blank': 'A new blank note each time',
};

Future<String> loadNewNoteMode(Repo repo) async {
  final stored = await repo.db.meta(newNoteModeKey);
  return stored != null && newNoteModes.containsKey(stored) ? stored : 'daily';
}

/// The New note button: does what the saved mode says. [projectId] only
/// applies to a blank note; a daily note belongs to its day.
Future<void> startNewNote(
  BuildContext context,
  AppState state, {
  String? projectId,
}) async {
  final mode = await loadNewNoteMode(state.repo!);
  if (!context.mounted) return;
  if (mode == 'daily') {
    await openDailyNote(context, state);
  } else {
    await openNewNote(context, state, projectId: projectId);
  }
}

/// Picks a project. Returns the project id, the empty string for "No project"
/// when [allowNone] is set, or null when the sheet is dismissed.
Future<String?> pickNoteProject(
  BuildContext context,
  Repo repo, {
  bool allowNone = false,
  String? current,
}) async {
  final projects = await repo.projects();
  if (!context.mounted) return null;
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            if (allowNone)
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: Text(l10n.t('No project')),
                selected: current == null,
                onTap: () => Navigator.of(context).pop(''),
              ),
            for (final project in projects)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(project.name),
                selected: project.id == current,
                onTap: () => Navigator.of(context).pop(project.id),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _foldAppendsFor(
  Repo repo,
  String entity,
  String id,
  Map<String, Object?> raw,
) async {
  if (raw.keys.any((key) => key.startsWith('appends.'))) {
    await repo.foldAppends(entity, id);
  }
}

/// A note as a card: title, a two-line preview and a small meta line.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.icon,
    required this.title,
    required this.preview,
    required this.onTap,
    this.meta,
    this.placeholder,
    this.accent,
  });

  final IconData icon;
  final String title;
  final String preview;
  final String? meta;

  /// Shown, muted, when [preview] is empty ("Write today's note…").
  final String? placeholder;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final empty = preview.isEmpty;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 20, color: accent ?? scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontVariations: alloWeightOrNull(FontWeight.w700),
                      ),
                    ),
                    if (!empty || placeholder != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        empty ? placeholder! : preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontStyle: empty ? FontStyle.italic : null,
                        ),
                      ),
                    ],
                    if (meta != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        meta!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontVariations: alloWeightOrNull(FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// In-context surfaces: the daily-note card (Today, Calendar) and the project's
// own Notes tab. These are what make notes live next to the work.
// ---------------------------------------------------------------------------

/// A card for one day's note. Shows what was written, or an invitation to
/// write; opening it creates the note only when the person opens it.
class DailyNoteCard extends StatefulWidget {
  const DailyNoteCard({
    super.key,
    required this.state,
    required this.day,
    this.reloadKey,
  });

  final AppState state;
  final String day;

  /// Change this to make the card re-read (after a sync, say).
  final Object? reloadKey;

  @override
  State<DailyNoteCard> createState() => _DailyNoteCardState();
}

class _DailyNoteCardState extends State<DailyNoteCard> {
  String _preview = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(DailyNoteCard old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day || old.reloadKey != widget.reloadKey) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final note = await repo.findDailyNote(widget.day);
    if (note != null) {
      await _foldAppendsFor(repo, 'note', note.id, note.raw);
    }
    final fresh = note == null ? null : await repo.note(note.id);
    if (!mounted) return;
    setState(() => _preview = notePreview(fresh?.description ?? ''));
  }

  @override
  Widget build(BuildContext context) {
    final label = dailyNoteLabel(widget.day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: NoteCard(
        icon: Icons.edit_note_rounded,
        title: label == 'Today' || label == 'Yesterday' || label == 'Tomorrow'
            ? "$label's note"
            : l10n.t('Note · {v0}', {'v0': label}),
        preview: _preview,
        placeholder: l10n.t('Jot something down…'),
        onTap: () async {
          await openDailyNote(context, widget.state, day: widget.day);
          if (mounted) await _load();
        },
      ),
    );
  }
}

/// The Notes tab of a project: the project's own document on top, then every
/// standalone note filed under it. Embedded in the project view, so it sizes to
/// its content and does not scroll itself.
class ProjectNotesPanel extends StatefulWidget {
  const ProjectNotesPanel({
    super.key,
    required this.state,
    required this.projectId,
    required this.projectName,
    this.reloadKey,
  });

  final AppState state;
  final String projectId;
  final String projectName;
  final Object? reloadKey;

  @override
  State<ProjectNotesPanel> createState() => _ProjectNotesPanelState();
}

class _ProjectNotesPanelState extends State<ProjectNotesPanel> {
  String _overview = '';
  List<Note> _notes = const [];
  bool _loading = true;

  Repo get _repo => widget.state.repo!;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(ProjectNotesPanel old) {
    super.didUpdateWidget(old);
    if (old.projectId != widget.projectId ||
        old.reloadKey != widget.reloadKey) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final projectRow = await _repo.db.entity('project', widget.projectId);
    if (projectRow != null) {
      await _foldAppendsFor(_repo, 'project', widget.projectId, projectRow);
    }
    final all = await _repo.notes();
    final mine = [
      for (final note in all)
        if (note.projectId == widget.projectId && note.day.isEmpty) note,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final note in mine) {
      await _foldAppendsFor(_repo, 'note', note.id, note.raw);
    }
    final fresh = await _repo.db.entity('project', widget.projectId);
    final refreshed = [
      for (final note in mine) (await _repo.note(note.id)) ?? note,
    ];
    if (!mounted) return;
    setState(() {
      _overview = fresh?['description']?.toString() ?? '';
      _notes = refreshed;
      _loading = false;
    });
  }

  Future<void> _openOverview() async {
    await openNoteEditor(
      context,
      widget.state,
      entity: 'project',
      id: widget.projectId,
      title: widget.projectName,
      body: _overview,
    );
    if (mounted) await _load();
  }

  Future<void> _openNote(Note note) async {
    await openNoteEditor(
      context,
      widget.state,
      entity: 'note',
      id: note.id,
      title: note.raw['title']?.toString() ?? '',
      body: note.description,
    );
    if (mounted) await _load();
  }

  Future<void> _new() async {
    await openNewNote(context, widget.state, projectId: widget.projectId);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final visible = [
      for (final note in _notes)
        if ((note.raw['title']?.toString() ?? '').isNotEmpty ||
            note.description.trim().isNotEmpty)
          note,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l10n.t('Overview')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: NoteCard(
            icon: Icons.article_outlined,
            title: l10n.t('{v0} overview', {'v0': widget.projectName}),
            preview: notePreview(_overview),
            placeholder: l10n.t(
              'Goals, links, decisions — what this project is…',
            ),
            onTap: _openOverview,
          ),
        ),
        SectionLabel(l10n.t('Notes'), count: visible.length),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 8),
            child: Text(
              l10n.t('No notes in this project yet.'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final note in visible)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: NoteCard(
                icon: Icons.sticky_note_2_outlined,
                title: note.title,
                preview: notePreview(note.description),
                onTap: () => _openNote(note),
              ),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _new,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.t('New note in this project')),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// The Notes library (sidebar): standalone and daily notes, searchable. Task
// and project notes are one filter away instead of drowning everything else.
// ---------------------------------------------------------------------------

enum _NoteFilter { notes, daily, projects, tasks }

class _NoteItem {
  _NoteItem({
    required this.entity,
    required this.id,
    required this.title,
    required this.body,
    required this.meta,
    required this.sort,
    this.day,
    this.projectId,
    this.rawTitle = '',
  });

  final String entity;
  final String id;
  final String title;
  final String body;
  final String meta;
  final String sort;
  final String? day;
  final String? projectId;

  /// The stored title, empty for an untitled note.
  final String rawTitle;
}

/// Every note the account has, sorted into Notes, Daily, Projects and Tasks.
/// The editor is the same Markdown/Yjs field used by the task sheet, so a note
/// written here and a note written on the web are the same document.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, required this.state});

  final AppState state;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  List<_NoteItem> _items = const [];
  bool _loading = true;
  _NoteFilter _filter = _NoteFilter.notes;
  final _search = TextEditingController();
  String _query = '';

  Repo get _repo => widget.state.repo!;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = _repo;
    for (final note in await repo.notes()) {
      await _foldAppendsFor(repo, 'note', note.id, note.raw);
    }
    for (final task in await repo.tasks()) {
      await _foldAppendsFor(repo, 'task', task.id, task.raw);
    }
    for (final project in await repo.projects()) {
      await _foldAppendsFor(repo, 'project', project.id, project.raw);
    }
    final notes = await repo.notes();
    final tasks = await repo.tasks();
    final projects = await repo.projects();
    final names = {for (final p in projects) p.id: p.name};

    bool hasText(Map<String, Object?> raw) =>
        raw['description']?.toString().trim().isNotEmpty == true ||
        raw['notes_doc']?.toString().isNotEmpty == true;

    final items = <_NoteItem>[
      for (final note in notes)
        if (note.day.isEmpty
            ? (note.raw['title']?.toString().isNotEmpty == true ||
                  note.description.trim().isNotEmpty)
            : hasText(note.raw))
          _NoteItem(
            entity: 'note',
            id: note.id,
            title: note.day.isEmpty ? note.title : dailyNoteLabel(note.day),
            body: note.description,
            meta: note.day.isNotEmpty
                ? l10n.t('Daily note · {v0}', {'v0': note.day})
                : (note.projectId != null && names[note.projectId] != null
                      ? names[note.projectId]!
                      : l10n.t('Note')),
            sort: note.day.isNotEmpty
                ? note.day
                : note.createdAt.toString().padLeft(16, '0'),
            day: note.day.isEmpty ? null : note.day,
            projectId: note.day.isEmpty ? note.projectId : null,
            rawTitle: note.raw['title']?.toString() ?? '',
          ),
      for (final task in tasks)
        if (hasText(task.raw))
          _NoteItem(
            entity: 'task',
            id: task.id,
            title: task.title,
            body: task.raw['description']?.toString() ?? '',
            meta: [
              task.isCompleted ? l10n.t('Completed task') : l10n.t('Task'),
              if (task.projectId != null && names[task.projectId] != null)
                names[task.projectId]!,
            ].join(' · '),
            sort: (task.createdAt ?? 0).toString().padLeft(16, '0'),
          ),
      for (final project in projects)
        if (hasText(project.raw))
          _NoteItem(
            entity: 'project',
            id: project.id,
            title: project.name,
            body: project.raw['description']?.toString() ?? '',
            meta: l10n.t('Project overview'),
            sort: project.name.toLowerCase(),
          ),
    ];
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  List<_NoteItem> get _shown {
    final needle = _query.trim().toLowerCase();
    final list = [
      for (final item in _items)
        if (switch (_filter) {
          _NoteFilter.notes => item.entity == 'note' && item.day == null,
          _NoteFilter.daily => item.entity == 'note' && item.day != null,
          _NoteFilter.projects =>
            item.entity == 'project' ||
                (item.entity == 'note' && item.projectId != null),
          _NoteFilter.tasks => item.entity == 'task',
        })
          if (needle.isEmpty ||
              item.title.toLowerCase().contains(needle) ||
              item.body.toLowerCase().contains(needle) ||
              item.meta.toLowerCase().contains(needle))
            item,
    ];
    // Newest first for notes and days; A–Z for project overviews and tasks.
    final alphabetical =
        _filter == _NoteFilter.projects || _filter == _NoteFilter.tasks;
    list.sort(
      (a, b) => alphabetical && a.entity != 'note'
          ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
          : b.sort.compareTo(a.sort),
    );
    return list;
  }

  Future<void> _open(_NoteItem item) async {
    await openNoteEditor(
      context,
      widget.state,
      entity: item.entity,
      id: item.id,
      title: item.rawTitle.isNotEmpty || item.entity != 'note'
          ? item.title
          : '',
      body: item.body,
    );
    if (mounted) await _load();
  }

  Future<void> _create(String kind) async {
    switch (kind) {
      case 'daily':
        await openDailyNote(context, widget.state);
        if (mounted) setState(() => _filter = _NoteFilter.daily);
      case 'project':
        final projectId = await pickNoteProject(context, _repo);
        if (projectId == null || !mounted) return;
        await openNewNote(context, widget.state, projectId: projectId);
        if (mounted) setState(() => _filter = _NoteFilter.projects);
      default:
        await openNewNote(context, widget.state);
        if (mounted) setState(() => _filter = _NoteFilter.notes);
    }
    if (mounted) await _load();
  }

  Future<void> _delete(_NoteItem item) async {
    setState(
      () => _items = [
        for (final other in _items)
          if (other.id != item.id) other,
      ],
    );
    await _repo.deleteNote(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.t('Note deleted')),
          action: SnackBarAction(
            label: l10n.t('Undo'),
            onPressed: () async {
              await _repo.setField('note', item.id, 'deleted_at', null);
              if (mounted) await _load();
            },
          ),
        ),
      );
  }

  static const _labels = {
    _NoteFilter.notes: 'Notes',
    _NoteFilter.daily: 'Daily',
    _NoteFilter.projects: 'Projects',
    _NoteFilter.tasks: 'Tasks',
  };

  static const _emptyHints = {
    _NoteFilter.notes: 'Standalone notes live here. Tap + to write one.',
    _NoteFilter.daily:
        "Your daily notes appear here. Open today's from the menu.",
    _NoteFilter.projects:
        'Project overviews and notes filed under a project. '
        'Open a project to write one.',
    _NoteFilter.tasks: 'Notes written inside tasks. Open a task to add one.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('Notes')),
        actions: [
          PopupMenuButton<String>(
            tooltip: l10n.t('New…'),
            icon: const Icon(Icons.add_circle_outline_rounded),
            onSelected: (value) => unawaited(_create(value)),
            itemBuilder: (context) => [
              PopupMenuItem(value: 'note', child: Text(l10n.t('New note'))),
              PopupMenuItem(
                value: 'daily',
                child: Text(l10n.t("Today's note")),
              ),
              PopupMenuItem(
                value: 'project',
                child: Text(l10n.t('Note in project…')),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () =>
            unawaited(_create(_filter == _NoteFilter.daily ? 'daily' : 'note')),
        tooltip: l10n.t('New note'),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: l10n.t('Search notes'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.t('Clear'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                        }),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final filter in _NoteFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_labels[filter]!),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : shown.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 48,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _query.isEmpty
                                ? l10n.t('Nothing here yet')
                                : l10n.t('No matches'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _query.isEmpty
                                ? _emptyHints[_filter]!
                                : 'Nothing in ${_labels[_filter]} matches '
                                      '"${_query.trim()}".',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = shown[index];
                      final card = NoteCard(
                        icon: switch (item.entity) {
                          'task' => Icons.checklist_rounded,
                          'project' => Icons.article_outlined,
                          _ =>
                            item.day == null
                                ? Icons.sticky_note_2_outlined
                                : Icons.today_outlined,
                        },
                        title: item.title,
                        preview: notePreview(item.body),
                        meta: item.meta,
                        onTap: () => unawaited(_open(item)),
                      );
                      // Only a standalone note can be deleted from here; a task's
                      // or project's note belongs to that task or project.
                      if (item.entity != 'note') return card;
                      return Dismissible(
                        key: ValueKey('note-${item.id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.onErrorContainer,
                          ),
                        ),
                        onDismissed: (_) => unawaited(_delete(item)),
                        child: card,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The editor.
// ---------------------------------------------------------------------------

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.state,
    required this.entity,
    required this.id,
    required this.title,
    required this.body,
  });

  final AppState state;
  final String entity;
  final String id;
  final String title;
  final String body;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _title = TextEditingController(
    text: widget.title,
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.body,
  );
  late String _savedBody = widget.body;
  late String _savedTitle = widget.title;
  final _bodyFocus = FocusNode();
  Timer? _titleTimer;
  bool _deleted = false;
  String? _projectName;
  String? _projectId;
  late bool _isDaily = widget.title.startsWith('Daily note · ');

  Repo get _repo => widget.state.repo!;
  bool get _isNote => widget.entity == 'note';

  @override
  void initState() {
    super.initState();
    if (_isNote) unawaited(_loadMeta());
  }

  Future<void> _loadMeta() async {
    final note = await _repo.note(widget.id);
    if (note == null) return;
    String? name;
    if (note.projectId != null) {
      name = (await _repo.db.entity(
        'project',
        note.projectId!,
      ))?['name']?.toString();
    }
    if (!mounted) return;
    setState(() {
      _projectName = name;
      _projectId = note.projectId;
      _isDaily = note.day.isNotEmpty;
    });
  }

  @override
  void dispose() {
    _titleTimer?.cancel();
    final title = _title.text;
    final emptyAndUntitled =
        _isNote &&
        !_isDaily &&
        !_deleted &&
        title.trim().isEmpty &&
        _body.text.trim().isEmpty;
    // Keep what was typed inside the debounce, and drop a note that was opened
    // and left blank rather than leaving "Untitled note" litter in the list.
    if (_isNote && !_deleted) {
      if (emptyAndUntitled) {
        unawaited(_repo.deleteNote(widget.id));
      } else if (!_isDaily && title != _savedTitle) {
        unawaited(_repo.setField('note', widget.id, 'title', title.trim()));
      }
    }
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _titleChanged() {
    _titleTimer?.cancel();
    _titleTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_saveTitle());
    });
  }

  Future<void> _saveBody() async {
    if (_deleted) return;
    final text = _body.text;
    if (text == _savedBody) return;
    final row = await _repo.db.entity(widget.entity, widget.id);
    final existing = row?['notes_doc']?.toString();
    await _repo.setNotes(widget.entity, widget.id, text, existingDoc: existing);
    _savedBody = text;
  }

  Future<void> _saveTitle() async {
    if (!_isNote || _deleted || _isDaily) return;
    final text = _title.text;
    if (text == _savedTitle) return;
    await _repo.setField('note', widget.id, 'title', text.trim());
    _savedTitle = text;
  }

  Future<void> _move() async {
    final picked = await pickNoteProject(
      context,
      _repo,
      allowNone: true,
      current: _projectId,
    );
    if (picked == null) return;
    await _repo.setNoteProject(widget.id, picked.isEmpty ? null : picked);
    await _loadMeta();
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = _repo;
    final id = widget.id;
    _deleted = true;
    await repo.deleteNote(id);
    navigator.pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.t('Note deleted')),
          action: SnackBarAction(
            label: l10n.t('Undo'),
            onPressed: () =>
                unawaited(repo.setField('note', id, 'deleted_at', null)),
          ),
        ),
      );
  }

  /// Opens what a tapped mention points at: a note, a project overview or a
  /// task. The current text is written first so nothing is lost on the way.
  Future<void> _openHref(String href) async {
    await _saveBody();
    final uri = Uri.tryParse(href);
    if (uri == null || !mounted) return;
    final params = uri.queryParameters;
    final repo = _repo;
    if (params['note'] != null) {
      final note = await repo.note(params['note']!);
      if (note == null || !mounted) return _gone();
      await openNoteEditor(
        context,
        widget.state,
        entity: 'note',
        id: note.id,
        title: note.raw['title']?.toString() ?? '',
        body: note.description,
      );
    } else if (params['project'] != null) {
      final row = await repo.db.entity('project', params['project']!);
      if (row == null || row['deleted_at'] != null || !mounted) return _gone();
      await openNoteEditor(
        context,
        widget.state,
        entity: 'project',
        id: params['project']!,
        title: row['name']?.toString() ?? '',
        body: row['description']?.toString() ?? '',
      );
    } else if (params['task'] != null) {
      final task = await repo.task(params['task']!);
      if (task == null || task.isDeleted || !mounted) return _gone();
      final projects = await repo.projects();
      if (!mounted) return;
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => TaskSheet(
          task: task,
          repo: repo,
          projects: projects,
          authorId: widget.state.account?.userId ?? '',
        ),
      );
    }
  }

  void _gone() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(l10n.t('That item no longer exists'))),
      );
  }

  Future<void> _pickMention() async {
    final notes = await _repo.notes();
    final tasks = await _repo.tasks();
    final projects = await _repo.projects();
    if (!mounted) return;
    final entries = <_MentionEntry>[
      for (final project in projects)
        _MentionEntry(
          Icons.folder_outlined,
          project.name,
          l10n.t('Project'),
          '?project=${project.id}',
        ),
      for (final note in notes)
        if (note.id != widget.id &&
            (note.raw['title']?.toString().isNotEmpty == true ||
                note.description.trim().isNotEmpty))
          _MentionEntry(
            note.day.isEmpty
                ? Icons.sticky_note_2_outlined
                : Icons.today_outlined,
            note.day.isEmpty ? note.title : dailyNoteLabel(note.day),
            note.day.isEmpty ? l10n.t('Note') : l10n.t('Daily note'),
            '?note=${note.id}',
          ),
      for (final task in tasks)
        if (!task.isCompleted && task.id != widget.id)
          _MentionEntry(
            Icons.checklist_rounded,
            task.title,
            l10n.t('Task'),
            '?task=${task.id}',
          ),
    ];
    final picked = await showModalBottomSheet<_MentionEntry>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _MentionSheet(entries: entries),
    );
    if (picked == null || !mounted) return;
    final value = _body.value;
    final selection = value.selection;
    final start = selection.start < 0 ? value.text.length : selection.start;
    final end = selection.end < 0 ? start : selection.end;
    // Brackets in a title would end the Markdown link early.
    final label = picked.title.replaceAll(RegExp(r'[\[\]]'), '');
    final link = '[$label](${picked.href})';
    _body.value = TextEditingValue(
      text: value.text.replaceRange(start, end, link),
      selection: TextSelection.collapsed(offset: start + link.length),
    );
    unawaited(_saveBody());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final editableTitle = _isNote && !_isDaily;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isNote
              ? (_isDaily ? l10n.t('Daily note') : l10n.t('Note'))
              : (widget.entity == 'project'
                    ? l10n.t('Project overview')
                    : l10n.t('Task note')),
        ),
        actions: [
          if (_isNote)
            PopupMenuButton<String>(
              onSelected: (value) =>
                  unawaited(value == 'move' ? _move() : _delete()),
              itemBuilder: (context) => [
                if (!_isDaily)
                  PopupMenuItem(
                    value: 'move',
                    child: Text(l10n.t('Move to project…')),
                  ),
                PopupMenuItem(value: 'delete', child: Text(l10n.t('Delete'))),
              ],
            ),
        ],
      ),
      // The formatting row rides above the keyboard while the body has focus.
      bottomNavigationBar: ListenableBuilder(
        listenable: _bodyFocus,
        builder: (context, _) => _bodyFocus.hasFocus
            ? Material(
                color: scheme.surfaceContainerLow,
                elevation: 2,
                child: SafeArea(
                  top: false,
                  child: NotesToolbar(
                    controller: _body,
                    focusNode: _bodyFocus,
                    onLink: _pickMention,
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (editableTitle)
            TextField(
              controller: _title,
              // A brand-new note starts on its title; the body follows.
              autofocus: widget.title.isEmpty && widget.body.isEmpty,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.headlineSmall,
              decoration: InputDecoration(
                hintText: l10n.t('Title'),
                border: InputBorder.none,
              ),
              onTapOutside: (_) => unawaited(_saveTitle()),
              onChanged: (_) => _titleChanged(),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _isDaily ? dailyNoteLabel(_dayFromTitle()) : widget.title,
                style: theme.textTheme.headlineSmall,
              ),
            ),
          if (_projectName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: Icon(
                    Icons.folder_outlined,
                    size: 16,
                    color: scheme.primary,
                  ),
                  label: Text(_projectName!),
                  onPressed: _move,
                ),
              ),
            ),
          const SizedBox(height: 4),
          NotesField(
            controller: _body,
            onSave: _saveBody,
            onLink: _pickMention,
            onOpenHref: (href) => unawaited(_openHref(href)),
            focusNode: _bodyFocus,
            inlineToolbar: false,
            minLines: 12,
            // An empty body opens ready to type, unless the title wants focus.
            autofocus:
                !(editableTitle && widget.title.isEmpty && widget.body.isEmpty),
          ),
        ],
      ),
    );
  }

  /// A daily note's title is "Daily note · YYYY-MM-DD"; the day is its tail.
  String _dayFromTitle() {
    final index = widget.title.lastIndexOf(' ');
    return index < 0 ? widget.title : widget.title.substring(index + 1);
  }
}

class _MentionEntry {
  const _MentionEntry(this.icon, this.title, this.kind, this.href);

  final IconData icon;
  final String title;
  final String kind;
  final String href;
}

/// A searchable list of everything a note can link to.
class _MentionSheet extends StatefulWidget {
  const _MentionSheet({required this.entries});

  final List<_MentionEntry> entries;

  @override
  State<_MentionSheet> createState() => _MentionSheetState();
}

class _MentionSheetState extends State<_MentionSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final needle = _query.trim().toLowerCase();
    final shown = [
      for (final entry in widget.entries)
        if (needle.isEmpty ||
            entry.title.toLowerCase().contains(needle) ||
            entry.kind.toLowerCase().contains(needle))
          entry,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  autofocus: true,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: l10n.t('Link a note, task or project'),
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(l10n.t('Nothing matches')),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final entry = shown[index];
                          return ListTile(
                            leading: Icon(entry.icon),
                            title: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(entry.kind),
                            onTap: () => Navigator.of(context).pop(entry),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
