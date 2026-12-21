import 'package:material_ui/material_ui.dart';

import '../data/list_options.dart';
import '../data/quick_queries.dart';
import '../i18n/catalog.dart' as l10n;
import 'font_variations.dart';

typedef SaveQuery = Future<void> Function(
  QuickQuery? original,
  QuickQuery? replacement,
);

/// The compact view-options surface shared by Inbox, Today, Upcoming and the
/// project/Anytime/Someday lists: grouping, duration quick filters and the
/// account's "show tasks assigned to others" choice.
class ListOptionsSheet extends StatefulWidget {
  const ListOptionsSheet({
    super.key,
    required this.groupByDeadline,
    required this.canGroupByDeadline,
    required this.activeFilter,
    this.activeQuery,
    this.queries = const {},
    this.onQuery,
    this.onSaveQuery,
    required this.layout,
    required this.rawLayout,
    required this.showAssignedToOthers,
    required this.showAssignment,
    required this.onGroup,
    required this.onFilter,
    required this.onLayout,
    required this.onAssignment,
  });

  final bool groupByDeadline;
  final bool canGroupByDeadline;
  final QuickFilterKind? activeFilter;
  final QuickQuery? activeQuery;
  final Map<QuickQuery, TaskMatch?> queries;
  final Future<void> Function(QuickQuery)? onQuery;
  final SaveQuery? onSaveQuery;
  final List<QuickFilterEntry> layout;
  final String rawLayout;
  final bool showAssignedToOthers;
  final bool showAssignment;
  final Future<void> Function(bool) onGroup;
  final Future<void> Function(QuickFilterKind?) onFilter;
  final Future<void> Function(List<QuickFilterEntry>, String) onLayout;
  final Future<void> Function(bool) onAssignment;

  @override
  State<ListOptionsSheet> createState() => _ListOptionsSheetState();
}

class _ListOptionsSheetState extends State<ListOptionsSheet> {
  late bool _group = widget.groupByDeadline;
  late QuickFilterKind? _filter = widget.activeFilter;
  late QuickQuery? _query = widget.activeQuery;
  late List<QuickFilterEntry> _layout = widget.layout;
  late String _raw = widget.rawLayout;

  Future<void> _manage(int index) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _QueryEditor(
        original: index < 0 ? null : widget.queries.keys.elementAt(index),
        save: widget.onSaveQuery!,
      ),
    );
    if (saved == true &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true &&
        Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _editLayout() async {
    final result = await showDialog<List<QuickFilterEntry>>(
      context: context,
      builder: (_) => _QuickFilterEditor(entries: _layout),
    );
    if (result == null) return;
    final raw = encodeQuickFilters(result, _raw);
    await widget.onLayout(result, raw);
    if (!mounted) return;
    setState(() {
      _layout = result;
      _raw = raw;
      if (_filter != null && !result.any((e) => e.kind == _filter && e.shown)) {
        _filter = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = [
      for (final entry in _layout)
        if (entry.shown) entry.kind,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.t('View options'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                fontVariations: alloWeightOrNull(FontWeight.w800),
              ),
            ),
            if (widget.canGroupByDeadline) ...[
              const SizedBox(height: 18),
              Text(l10n.t('Group by'), style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l10n.t('Date'))),
                  ButtonSegment(value: true, label: Text(l10n.t('Deadline'))),
                ],
                selected: {_group},
                onSelectionChanged: (value) async {
                  final next = value.first;
                  setState(() => _group = next);
                  await widget.onGroup(next);
                },
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Text(l10n.t('Quick filter'), style: theme.textTheme.labelLarge),
                const Spacer(),
                if (widget.onSaveQuery != null)
                  PopupMenuButton<int>(
                    tooltip: l10n.t('Manage saved filters'),
                    icon: const Icon(Icons.filter_alt_outlined),
                    onSelected: _manage,
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: -1,
                        child: Text(l10n.t('Add saved filter')),
                      ),
                      for (final entry in widget.queries.keys.indexed)
                        PopupMenuItem(
                          value: entry.$1,
                          child: Text(
                            l10n.t('Edit {v0}', {'v0': entry.$2.name}),
                          ),
                        ),
                    ],
                  ),
                TextButton(onPressed: _editLayout, child: Text(l10n.t('Edit'))),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.t('All')),
                  selected: _filter == null && _query == null,
                  onSelected: (_) async {
                    setState(() {
                      _filter = null;
                      _query = null;
                    });
                    await widget.onFilter(null);
                  },
                ),
                for (final kind in shown)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: _filter == kind,
                    onSelected: (_) async {
                      setState(() {
                        _filter = kind;
                        _query = null;
                      });
                      await widget.onFilter(kind);
                    },
                  ),
              ],
            ),
            if (widget.queries.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in widget.queries.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            entry.value == null
                                ? '${entry.key.name} (unavailable)'
                                : entry.key.name,
                          ),
                          tooltip: entry.key.query,
                          selected: _query == entry.key,
                          onSelected: entry.value == null
                              ? null
                              : (_) async {
                                  setState(() {
                                    _filter = null;
                                    _query = entry.key;
                                  });
                                  await widget.onQuery?.call(entry.key);
                                },
                        ),
                      ),
                  ],
                ),
              ),
            if (_filter != null) ...[
              const SizedBox(height: 4),
              Text(
                _filter!.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (widget.showAssignment) ...[
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: widget.showAssignedToOthers,
                title: Text(l10n.t('Show tasks assigned to others')),
                subtitle: Text(l10n.t('Personal views only')),
                onChanged: (value) async {
                  await widget.onAssignment(value);
                },
              ),
            ],
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _QueryEditor extends StatefulWidget {
  const _QueryEditor({required this.original, required this.save});
  final QuickQuery? original;
  final SaveQuery save;

  @override
  State<_QueryEditor> createState() => _QueryEditorState();
}

class _QueryEditorState extends State<_QueryEditor> {
  late final _name = TextEditingController(text: widget.original?.name);
  late final _query = TextEditingController(text: widget.original?.query);
  bool _busy = false;
  bool _removing = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.save(
        widget.original,
        _removing ? null : (name: _name.text.trim(), query: _query.text.trim()),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = e is FormatException
              ? e.message
              : l10n.t('Could not update filters. Try again.');
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      _removing
          ? l10n.t('Remove this filter?')
          : widget.original == null
          ? l10n.t('Add saved filter')
          : l10n.t('Edit saved filter'),
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_removing)
          Text(widget.original!.name)
        else ...[
          TextField(
            controller: _name,
            enabled: !_busy,
            decoration: InputDecoration(labelText: l10n.t('Name')),
          ),
          TextField(
            controller: _query,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: l10n.t('Query'),
              hintText: 'p1 & due <= tomorrow',
            ),
          ),
        ],
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      if (widget.original != null && !_removing)
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _removing = true;
                  _error = null;
                }),
          child: Text(l10n.t('Remove')),
        ),
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: Text(l10n.t('Cancel')),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_removing ? l10n.t('Confirm removal') : l10n.t('Save')),
      ),
    ],
  );
}

class _QuickFilterEditor extends StatefulWidget {
  const _QuickFilterEditor({required this.entries});

  final List<QuickFilterEntry> entries;

  @override
  State<_QuickFilterEditor> createState() => _QuickFilterEditorState();
}

class _QuickFilterEditorState extends State<_QuickFilterEditor> {
  late final List<QuickFilterEntry> _entries = [...widget.entries];

  void _move(int index, int delta) {
    final to = index + delta;
    if (to < 0 || to >= _entries.length) return;
    setState(() {
      final item = _entries.removeAt(index);
      _entries.insert(to, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.t('Quick filters')),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 420,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: _entries.length,
          itemBuilder: (context, index) {
            final entry = _entries[index];
            return ListTile(
              dense: true,
              leading: Checkbox(
                value: entry.shown,
                onChanged: (value) => setState(() {
                  _entries[index] = QuickFilterEntry(
                    entry.kind,
                    shown: value ?? true,
                  );
                }),
              ),
              title: Text(entry.kind.label),
              subtitle: Text(entry.kind.description),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l10n.t('Move up'),
                    onPressed: index == 0 ? null : () => _move(index, -1),
                    icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  ),
                  IconButton(
                    tooltip: l10n.t('Move down'),
                    onPressed: index == _entries.length - 1
                        ? null
                        : () => _move(index, 1),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_entries),
          child: Text(l10n.t('Save')),
        ),
      ],
    );
  }
}
