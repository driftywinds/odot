import 'package:material_ui/material_ui.dart';

import '../i18n/catalog.dart' as l10n;
import '../quickadd/rule.dart' as rules;
import 'font_variations.dart';
import 'format.dart';
import 'theme.dart';

/// What the repeat sheet changed. The caller writes these fields as ops, so the
/// sheet itself never talks to the network.
class RepeatSelection {
  const RepeatSelection({
    required this.rule,
    required this.due,
    required this.reminderMinutes,
    this.repeatMinutes,
    this.reopenSubtasks = false,
  });

  final String rule;
  final Map<String, Object?>? due;

  /// Minutes before the due time, or null for the task's normal reminder.
  final int? reminderMinutes;

  /// Minutes between later firings of that reminder, or null when it fires once.
  final int? repeatMinutes;

  /// Reopen completed subtasks (without a rule of their own) when the series
  /// moves to its next occurrence.
  final bool reopenSubtasks;
}

Map<int?, String> get _reminderChoices => {
  null: l10n.t('Default'),
  0: l10n.t('On time'),
  5: l10n.t('5 minutes before'),
  10: l10n.t('10 minutes before'),
  30: l10n.t('30 minutes before'),
  60: l10n.t('1 hour before'),
  1440: l10n.t('1 day before'),
};

/// The intervals the reminder editor offers (repeating-reminders D3): the same
/// choices as upstream. A stored value outside this list is kept as its own row.
const _reminderRepeatChoices = [15, 30, 60, 120, 240];

/// "Every 15 minutes", "Every hour", "Every 2 hours".
String reminderRepeatLabel(int minutes) {
  if (minutes == 60) return l10n.t('Every hour');
  return minutes % 60 == 0
      ? l10n.t('Every {v0} hours', {'v0': minutes ~/ 60})
      : l10n.t('Every {v0} minutes', {'v0': minutes});
}

/// The repeat editor: one sheet for the time, the reminder, the rule and how the
/// series ends, the same four things the upstream date sheet groups together.
Future<RepeatSelection?> showRepeatSheet(
  BuildContext context, {
  required String today,
  required Map<String, Object?>? due,
  required String recurrence,
  required int? reminderMinutes,
  int? repeatMinutes,
  bool reopenSubtasks = false,
  bool showReopenSubtasks = false,
}) {
  return showModalBottomSheet<RepeatSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _RepeatSheet(
      today: today,
      due: due,
      recurrence: recurrence,
      reminderMinutes: reminderMinutes,
      repeatMinutes: repeatMinutes,
      reopenSubtasks: reopenSubtasks,
      showReopenSubtasks: showReopenSubtasks,
    ),
  );
}

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet({
    required this.today,
    required this.due,
    required this.recurrence,
    required this.reminderMinutes,
    required this.repeatMinutes,
    required this.reopenSubtasks,
    required this.showReopenSubtasks,
  });

  final String today;
  final Map<String, Object?>? due;
  final String recurrence;
  final int? reminderMinutes;
  final int? repeatMinutes;
  final bool reopenSubtasks;
  final bool showReopenSubtasks;

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  late Map<String, Object?>? _due = widget.due == null
      ? null
      : {...widget.due!};
  late String _rule = widget.recurrence;
  late int? _reminderMinutes = widget.reminderMinutes;
  late int? _repeatMinutes = widget.repeatMinutes;
  late bool _reopenSubtasks = widget.reopenSubtasks;

  String? get _date => _due?['date']?.toString();
  String? get _time => _due?['time']?.toString();

  Future<void> _pickTime() async {
    final current = _time;
    final parts = (current ?? '09:00').split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: parts.length > 1 ? int.tryParse(parts.last) ?? 0 : 0,
      ),
    );
    if (picked == null || !mounted) return;
    final time =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    final date = _date ?? _todayIso();
    setState(() => _due = {'date': date, 'time': time});
  }

  String _todayIso() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _clearTime() async {
    final date = _date;
    setState(() => _due = date == null ? null : {'date': date});
  }

  Future<void> _pickReminder() async {
    final selected = await showModalBottomSheet<int?>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in _reminderChoices.entries)
                ListTile(
                  title: Text(entry.value),
                  trailing: _reminderMinutes == entry.key
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(entry.key ?? -1),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    // `null` is both the value for "Default" and the sheet's dismissal result.
    // The list above sends -1 for Default so a dismissal stays a no-op.
    if (selected == null) return;
    setState(() {
      _reminderMinutes = selected == -1 ? null : selected;
      if (_reminderMinutes == null) _repeatMinutes = null;
    });
  }

  Future<void> _pickReminderRepeat() async {
    final choices = [..._reminderRepeatChoices];
    if (_repeatMinutes != null && !choices.contains(_repeatMinutes)) {
      choices.add(_repeatMinutes!);
    }
    final selected = await showModalBottomSheet<int?>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(l10n.t('Off')),
                trailing: _repeatMinutes == null
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(-1),
              ),
              for (final minutes in choices)
                ListTile(
                  title: Text(reminderRepeatLabel(minutes)),
                  trailing: _repeatMinutes == minutes
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(minutes),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _repeatMinutes = selected == -1 ? null : selected);
  }

  Future<void> _pickRepeat() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _RepeatChoices(current: _rule, due: _date),
    );
    if (!mounted || choice == null) return;
    if (choice == '__custom') {
      final rule = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => _CustomRepeatSheet(rule: _rule, due: _date),
      );
      if (!mounted || rule == null) return;
      setState(() => _rule = rule);
      return;
    }
    setState(() => _rule = choice);
  }

  Future<void> _pickEnd() async {
    if (_rule.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.t('Choose a repeat first.'))));
      return;
    }
    final parsed = rules.parseRule(_rule);
    final currentUntil = parsed.ok ? parsed.rule!.until : null;
    final currentCount = parsed.ok ? parsed.rule!.count : 0;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded),
              title: Text(l10n.t('Never')),
              trailing: currentUntil == null && currentCount == 0
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop('never'),
            ),
            ListTile(
              leading: const Icon(Icons.event_rounded),
              title: Text(l10n.t('On a date')),
              subtitle: currentUntil == null
                  ? null
                  : Text(friendlyDate(currentUntil, widget.today)),
              onTap: () => Navigator.of(context).pop('date'),
            ),
            ListTile(
              leading: const Icon(Icons.numbers_rounded),
              title: Text(l10n.t('After a number of times')),
              subtitle: currentCount == 0
                  ? null
                  : Text(l10n.t('{v0} times', {'v0': currentCount})),
              onTap: () => Navigator.of(context).pop('count'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'never') {
      setState(() => _rule = repeatRuleEnding(_rule));
      return;
    }
    if (choice == 'date') {
      final now = DateTime.now();
      final initial = currentUntil != null
          ? DateTime.tryParse(currentUntil) ?? now
          : now;
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(now.year - 5),
        lastDate: DateTime(now.year + 20),
      );
      if (picked == null || !mounted) return;
      final date =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
      setState(() => _rule = repeatRuleEnding(_rule, until: date));
      return;
    }
    final controller = TextEditingController(
      text: currentCount == 0 ? '10' : '$currentCount',
    );
    final count = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('End after')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.t('Number of times'),
            suffixText: 'times',
          ),
          onSubmitted: (value) =>
              Navigator.of(context).pop(int.tryParse(value)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('Cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(int.tryParse(controller.text)),
            child: Text(l10n.t('Set')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || count == null || count < 1) return;
    setState(() => _rule = repeatRuleEnding(_rule, count: count));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: l10n.t('Close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
                Expanded(
                  child: Text(
                    l10n.t('Repeat'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontVariations: alloWeightOrNull(FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('Save'),
                  onPressed: () => Navigator.of(context).pop(
                    RepeatSelection(
                      rule: _rule,
                      due: _due,
                      reminderMinutes: _reminderMinutes,
                      repeatMinutes: _repeatMinutes,
                      reopenSubtasks: _reopenSubtasks,
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _SheetRow(
              icon: Icons.schedule_rounded,
              label: l10n.t('Time'),
              value: _time ?? l10n.t('No time'),
              onTap: _pickTime,
              onClear: _time == null ? null : _clearTime,
            ),
            _SheetRow(
              icon: Icons.alarm_rounded,
              label: l10n.t('Reminder'),
              value: _reminderChoices[_reminderMinutes] ?? l10n.t('Default'),
              onTap: _pickReminder,
            ),
            if (_reminderMinutes != null)
              _SheetRow(
                icon: Icons.repeat_one_rounded,
                label: l10n.t('Remind again'),
                value: _repeatMinutes == null
                    ? l10n.t('Off')
                    : reminderRepeatLabel(_repeatMinutes!),
                onTap: _pickReminderRepeat,
              ),
            _SheetRow(
              icon: Icons.repeat_rounded,
              label: l10n.t('Repeat'),
              value: _rule.isEmpty
                  ? l10n.t('Never')
                  : repeatPatternLabel(_rule),
              onTap: _pickRepeat,
              onClear: _rule.isEmpty ? null : () => setState(() => _rule = ''),
            ),
            _SheetRow(
              icon: Icons.event_repeat_rounded,
              label: l10n.t('Repeat ends'),
              value: repeatEndLabel(_rule, widget.today),
              onTap: _rule.isEmpty ? null : _pickEnd,
            ),
            if (widget.showReopenSubtasks && _rule.isNotEmpty)
              _SheetRow(
                icon: Icons.checklist_rounded,
                label: l10n.t('Reopen subtasks when it repeats'),
                value: _reopenSubtasks ? l10n.t('On') : l10n.t('Off'),
                onTap: () => setState(() => _reopenSubtasks = !_reopenSubtasks),
              ),
            const SizedBox(height: 8),
            Text(
              l10n.t('The reminder and repeat rule sync with your account.'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(0.8, 1.3);
    final labelWidth = 104.0 * scale;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: scheme.field,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 12),
                SizedBox(
                  width: labelWidth,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontVariations: alloWeightOrNull(FontWeight.w500),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 2,
                    textAlign: TextAlign.start,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      height: 1.25,
                    ),
                  ),
                ),
                SizedBox(
                  width: 38,
                  child: onClear == null
                      ? null
                      : IconButton(
                          tooltip: l10n.t('Clear'),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: onClear,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RepeatChoices extends StatelessWidget {
  const _RepeatChoices({required this.current, required this.due});

  final String current;
  final String? due;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fallback =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final weekday = _weekdayName(due ?? fallback);
    final choices = <String, String>{
      '': l10n.t('None'),
      'every day': l10n.t('Daily'),
      'every ${weekday.toLowerCase()}': l10n.t('Weekly ({v0})', {
        'v0': l10n.t(weekday),
      }),
      'every month': l10n.t('Monthly'),
      'every year': l10n.t('Yearly'),
      'every weekday': l10n.t('Every weekday'),
    };
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            for (final entry in choices.entries)
              ListTile(
                title: Text(entry.value),
                trailing: current == entry.key
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(entry.key),
              ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(l10n.t('Custom')),
              subtitle: current.isNotEmpty && !choices.containsKey(current)
                  ? Text(repeatSummary(current))
                  : null,
              onTap: () => Navigator.of(context).pop('__custom'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomRepeatSheet extends StatefulWidget {
  const _CustomRepeatSheet({required this.rule, required this.due});

  final String rule;
  final String? due;

  @override
  State<_CustomRepeatSheet> createState() => _CustomRepeatSheetState();
}

class _CustomRepeatSheetState extends State<_CustomRepeatSheet> {
  late int _interval;
  late String _unit;
  late Set<int> _days;
  late bool _afterCompletion;
  String _type = 'due';

  @override
  void initState() {
    super.initState();
    final parsed = rules.parseRule(widget.rule);
    final rule = parsed.ok ? parsed.rule! : null;
    _interval = rule?.interval ?? 1;
    _unit = rule != null && rule.kind == 'interval' ? rule.unit : 'week';
    _afterCompletion = rule?.afterCompletion ?? false;
    _type = _afterCompletion ? 'completion' : 'due';
    final due = widget.due == null
        ? DateTime.now()
        : DateTime.tryParse(widget.due!) ?? DateTime.now();
    _days = {due.weekday};
    if (rule != null &&
        (rule.kind == 'weekday' || rule.kind == 'weekdays') &&
        rule.days != 0) {
      _days = {
        for (var day = 1; day <= 7; day++)
          if (rule.days & (1 << day) != 0) day,
      };
    }
  }

  String get _preview => customRepeatRule(
    interval: _interval,
    unit: _unit,
    weekdays: _unit == 'week' ? _days : const {},
    afterCompletion: _afterCompletion,
  );

  Future<void> _pickType() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(l10n.t('By Due Date')),
              subtitle: Text(l10n.t('Count from the date the task is due')),
              trailing: _type == 'due' ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop('due'),
            ),
            ListTile(
              title: Text(l10n.t('By Completion')),
              subtitle: Text(l10n.t('Count from the day you tick it off')),
              trailing: _type == 'completion'
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop('completion'),
            ),
            ListTile(
              title: Text(l10n.t('By Specific Dates')),
              subtitle: Text(
                l10n.t('Not supported by OpenTodo recurrence rules yet'),
              ),
              enabled: false,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      _type = choice;
      _afterCompletion = choice == 'completion';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final units = <String, String>{
      'day': l10n.t('Day'),
      'week': l10n.t('Week'),
      'month': l10n.t('Month'),
      'year': l10n.t('Year'),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: l10n.t('Close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
                Expanded(
                  child: Text(
                    l10n.t('Custom'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontVariations: alloWeightOrNull(FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('Save'),
                  onPressed: () {
                    if (rules.parseRule(_preview).ok)
                      Navigator.of(context).pop(_preview);
                  },
                  icon: const Icon(Icons.check_rounded),
                ),
              ],
            ),
            _SectionCard(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  title: Text(l10n.t('Repeat Type')),
                  subtitle: Text(switch (_type) {
                    'completion' => l10n.t('By Completion'),
                    _ => l10n.t('By Due Date'),
                  }),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickType,
                ),
                Divider(height: 1, color: scheme.cardBorder),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.t('Frequency'),
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                  child: Row(
                    children: [
                      Text(l10n.t('Every')),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 58,
                        child: DropdownButton<int>(
                          value: _interval,
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (var n = 1; n <= 30; n++)
                              DropdownMenuItem(value: n, child: Text('$n')),
                          ],
                          onChanged: (value) =>
                              setState(() => _interval = value ?? 1),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButton<String>(
                          value: _unit,
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final entry in units.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _unit = value ?? 'week'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_unit == 'week')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var day = 1; day <= 7; day++)
                          FilterChip(
                            label: Text(
                              _weekdayNameForNumber(day).substring(0, 3),
                            ),
                            selected: _days.contains(day),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                _days.add(day);
                              } else {
                                _days.remove(day);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _preview,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
                fontVariations: alloWeightOrNull(FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

/// The canonical display of a rule, or the stored text when it does not parse.
String repeatSummary(String rule) {
  final parsed = rules.parseRule(rule);
  return parsed.ok ? (parsed.canonical ?? rule) : rule;
}

/// The repeating pattern alone, without the end condition: the Repeat row and
/// the Repeat ends row each own one half of the rule, so neither is truncated.
String repeatPatternLabel(String rule) {
  final parsed = rules.parseRule(rule);
  if (!parsed.ok) return rule;
  final r = parsed.rule!
    ..until = null
    ..count = 0;
  return rules.canonicalOf(r);
}

/// `Never`, `Ends 27 Nov` or `After 10 times`.
String repeatEndLabel(String rule, String today) {
  final parsed = rules.parseRule(rule);
  if (!parsed.ok) return l10n.t('Never');
  final r = parsed.rule!;
  if (r.until != null)
    return l10n.t('Ends {v0}', {'v0': friendlyDate(r.until!, today)});
  if (r.count > 0) return l10n.t('After {v0} times', {'v0': r.count});
  return l10n.t('Never');
}

/// The same rule with an end date or count. Passing neither clears the end.
String repeatRuleEnding(String rule, {String? until, int count = 0}) {
  final parsed = rules.parseRule(rule);
  if (!parsed.ok) return rule;
  final r = parsed.rule!
    ..until = until
    ..count = count;
  return rules.canonicalOf(r);
}

/// Builds the stored rule for the custom screen. Weekdays are ISO 1–7.
String customRepeatRule({
  required int interval,
  required String unit,
  Set<int> weekdays = const {},
  bool afterCompletion = false,
}) {
  final n = interval < 1 ? 1 : interval;
  final every = n == 1 ? '' : '$n ';
  String rule;
  if (unit == 'week' && weekdays.isNotEmpty) {
    final names = (weekdays.toList()..sort())
        .map(_weekdayNameForNumber)
        .map((d) => d.toLowerCase())
        .toList();
    if (n == 1 && names.length == 1) {
      rule = 'every ${names.single}';
    } else if (n == 1) {
      rule = 'every ${names.join(', ')}';
    } else {
      rule = 'every $n weeks on ${names.join(', ')}';
    }
  } else {
    rule = 'every $every$unit${n == 1 ? '' : 's'}';
  }
  if (afterCompletion &&
      weekdays.isEmpty &&
      (unit == 'day' || unit == 'week' || unit == 'month' || unit == 'year')) {
    rule += ' after completion';
  }
  return rules.canonicalRule(rule) ?? rule;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _weekdayName(String date) {
  final parsed = DateTime.tryParse(date);
  return _weekdayNameForNumber(parsed?.weekday ?? DateTime.now().weekday);
}

String _weekdayNameForNumber(int weekday) =>
    _weekdays[(weekday - 1).clamp(0, 6)];
