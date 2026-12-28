import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback, SystemNavigator;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_exception.dart';
import '../app_state.dart';
import '../data/db.dart' show RejectedChange;
import '../data/held_back.dart';
import '../data/list_options.dart';
import '../data/models.dart';
import '../data/occurrences.dart';
import '../data/quick_queries.dart';
import '../data/recurrence.dart';
import '../data/series.dart' show addDays;
import '../data/start_clock.dart';
import '../data/stats.dart';
import '../data/views.dart';
import '../e2ee/session.dart';
import '../i18n/catalog.dart' as l10n;
import '../reminders/service.dart';
import '../util/log.dart';
import 'activity_screen.dart';
import 'calendar_month.dart';
import 'completion_queue.dart';
import 'e2ee_unlock_sheet.dart';
import 'font_variations.dart';
import 'format.dart';
import 'home/speed_dial.dart';
import 'home/sync_chip.dart';
import 'home/task_undo.dart';
import 'invitations_screen.dart';
import 'list_options_sheet.dart';
import 'new_task_sheet.dart';
import 'notes_screen.dart';
import 'notification_onboarding.dart';
import 'project_sharing_screen.dart';
import 'public_links_screen.dart';
import 'settings_screen.dart';
import 'sign_out_dialog.dart';
import 'stats_screen.dart';
import 'task_sheet.dart';
import 'theme.dart';
import 'trash_screen.dart';
import 'widgets.dart';
import 'workspace_icon.dart';
import 'workspaces_screen.dart';

/// Where the shell is showing. The first four are the bottom bar; the rest come
/// from the sidebar, and none of them highlights a tab.
enum TaskView {
  inbox,
  today,
  upcoming,
  search,
  calendar,
  anytime,
  someday,
  history,
  project,
}

/// The task list over the local replica: readable and editable with no network.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<Task> _tasks = const [];
  Map<String, String> _projectNames = const {};
  Map<String, Color> _projectColors = const {};
  Map<String, String> _projectIcons = const {};
  TaskView _view = TaskView.today;
  bool _loading = true;

  /// The project whose list is showing, for [TaskView.project].
  String? _projectId;
  List<Project> _workspaceProjects = const [];
  Map<String, Map<String, Object?>> _projectPrefs = const {};
  Set<(String, String)> _archivedSections = const {};
  bool _showArchivedSections = false;
  final _searchField = TextEditingController();
  String _query = '';
  List<Workspace> _workspaces = const [];
  Set<String> _sharedProjects = const {};
  String? _workspaceId;

  /// The active workspace's feature switches; empty means everything is on.
  Map<String, dynamic> _workspaceFeatures = const {};

  /// Whether personal views include tasks assigned to someone else. Account
  /// synced through `user_prefs.today_assignees`.
  bool _showAssignedToOthers = false;

  /// Device-local pinned task ids. Pinned rows are rendered in their own section
  /// above every other section; they are not a synced task field.
  Set<String> _pinned = const {};

  /// Device-local presentation choices. The quick-filter *layout* is synced;
  /// which filter is active and the grouping choice are not.
  bool _groupByDeadline = false;
  bool _inboxUndatedFirst = false;
  bool _startTimeHold = false;
  bool get _undatedFirst => switch (_view) {
    TaskView.inbox => _inboxUndatedFirst,
    TaskView.project => _projectPrefs[_projectId]?['undated'] == 'first',
    _ => false,
  };
  QuickFilterKind? _quickFilter;
  QuickQuery? _activeQuery;
  Object? _rawQueries;
  Map<QuickQuery, TaskMatch?> _queries = const {};
  String _quickFilterRaw = '';
  List<QuickFilterEntry> _quickFilterLayout = quickFilterLayout('');

  String _calendarDay = '';

  /// A project shows its tasks or its notes; the choice is per visit and resets
  /// when another project opens.
  bool _projectNotesTab = false;

  /// Bumped whenever a note may have changed, so the embedded note surfaces
  /// (daily-note card, project Notes tab) re-read the replica.
  int _notesTick = 0;

  /// The add button is fanned out into New note / New task.
  bool _fabOpen = false;

  /// What New note opens: 'daily' or 'blank' (set in Settings; see notes_screen.dart).
  String _newNoteMode = 'daily';

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// The day each task is listed under in Upcoming: its due date, or the next
  /// occurrence of a repeating task.
  Map<String, String> _upcomingDays = const {};

  /// The day shown on an Upcoming row inside the consolidated Inbox, including a
  /// future deadline or start date that is not the task's due date.
  Map<String, String> _inboxDays = const {};

  /// Every occurrence between the calendar's window edges, so a daily task is
  /// shown on every day it falls due.
  ///
  /// shortcut: the window is today -3 to +9 months; a grid scrolled further than
  /// that shows no dots. Give MonthCalendar a month callback to make it exact.
  List<(String, Task)> _calendarOccurrences = const [];

  /// Direct-children progress per parent, "2/3". Derived from the replica.
  Map<String, String> _subtaskProgress = const {};

  /// The compact "this week" figure on Today, computed with the rest of the lists.
  Stats? _weekStats;

  /// Tasks whose children are folded away, per device and not synced.
  Set<String> _collapsed = {};

  /// The sync line is a flicker on success and stays while there is a problem.
  bool _syncFlash = false;
  bool _refreshing = false;
  Timer? _syncTimer;
  Timer? _startClockTimer;

  /// Mirrors the device preference so the card can appear/disappear when the
  /// setting changes while this screen is still underneath Settings.
  bool _showWeekStats = false;
  bool _showDailyNoteCard = true;
  bool _backupNudgeShown = false;

  /// The installed app version, shown instead of a server version while local.
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.e2eeLocked.addListener(_askForPassphrase);
    widget.state.addListener(_onLocalSettingsChanged);
    _showWeekStats = widget.state.showWeekStats;
    _showDailyNoteCard = widget.state.showDailyNoteCard;
    PackageInfo.fromPlatform()
        .then((info) {
          if (mounted) setState(() => _appVersion = info.version);
        })
        .catchError((Object _) {});
    // The account can already be locked when this screen is built (the record is
    // read during sign-in, before the shell exists). Listening alone would wait for
    // a change that already happened, so ask on the first frame.
    if (widget.state.e2eeLocked.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askForPassphrase());
    }
    ReminderService.instance.pendingTask.addListener(_openPendingFromWidget);
    ReminderService.instance.pendingNewTask.addListener(_openPendingNewTask);
    _calendarDay = _today;
    _startClockTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _tickStartClock(),
    );
    unawaited(_loadNewNoteMode());
    _searchField.addListener(() {
      final text = _searchField.text;
      if (text == _query) return;
      setState(() => _query = text);
    });
    // A link that launched the app arrived before this screen existed, so look once
    // the tasks are loaded.
    _load().then((_) {
      _openPendingFromWidget();
      _openPendingNewTask();
      unawaited(_maybeOnboardNotifications());
      unawaited(_maybeNudgeBackup());
    });
  }

  /// Rebuilds the lists when the clock passes a timed start, so a task that
  /// starts at 09:00 enters Today then and not before (start-time D2).
  void _tickStartClock() {
    if (!mounted) return;
    if (advanceStartClock(_tasks.map((task) => task.raw), DateTime.now())) {
      setState(() {});
    }
  }

  Future<void> _maybeOnboardNotifications() async {
    if (!mounted || widget.state.e2eeLocked.value) return;
    await showNotificationOnboardingOnce(context);
  }

  Future<void> _maybeNudgeBackup() async {
    if (!mounted || _backupNudgeShown || !widget.state.isLocalOnly) return;
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('backup.last') ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - last;
    if (last != 0 && age < const Duration(days: 30).inMilliseconds) return;
    _backupNudgeShown = true;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n.t('This device has no server backup. Back up your local data?'),
        ),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.t('Back up'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SettingsScreen(state: widget.state),
            ),
          ),
        ),
      ),
    );
  }

  void _onLocalSettingsChanged() {
    if (!mounted) return;
    if (_showWeekStats == widget.state.showWeekStats &&
        _showDailyNoteCard == widget.state.showDailyNoteCard) {
      return;
    }
    setState(() {
      _showWeekStats = widget.state.showWeekStats;
      _showDailyNoteCard = widget.state.showDailyNoteCard;
    });
  }

  /// The widget's "+" was tapped: open the new-task sheet on that project.
  Future<void> _openPendingNewTask() async {
    final request = ReminderService.instance.pendingNewTask.value;
    if (request == null || !mounted) return;
    ReminderService.instance.pendingNewTask.value = null;
    await _add(projectId: request.projectId);
  }

  /// A widget row was tapped: open that task once the replica has it.
  Future<void> _openPendingFromWidget() async {
    final id = ReminderService.instance.pendingTask.value;
    if (id == null || !mounted) return;
    ReminderService.instance.pendingTask.value = null;
    final task = _tasks.where((t) => t.id == id).firstOrNull;
    if (task != null) await _open(task);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _load();
      widget.state.afterDataChanged();
    }
  }

  @override
  void dispose() {
    widget.state.e2eeLocked.removeListener(_askForPassphrase);
    widget.state.removeListener(_onLocalSettingsChanged);
    ReminderService.instance.pendingTask.removeListener(_openPendingFromWidget);
    ReminderService.instance.pendingNewTask.removeListener(_openPendingNewTask);
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    _startClockTimer?.cancel();
    _searchField.dispose();
    super.dispose();
  }

  bool _askingForPassphrase = false;

  /// An encrypted account with no key here: ask once, then sync. Accounts without a
  /// key record never reach this, so a normal account behaves exactly as before.
  Future<void> _askForPassphrase() async {
    if (!mounted || _askingForPassphrase) return;
    if (!widget.state.e2eeLocked.value) return;
    _askingForPassphrase = true;
    try {
      final unlocked = await showE2eeUnlockSheet(context);
      if (!mounted) return;
      if (unlocked) {
        await _decryptWithProgress();
        await _maybeOnboardNotifications();
      } else {
        // Dismissed on purpose is not the end of it: a banner keeps the way back
        // until the vault is unlocked or the app is signed out.
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            content: Text(
              l10n.t('Encryption locked: nothing syncs until you unlock.'),
            ),
            actions: [
              TextButton(
                onPressed: _askForPassphrase,
                child: Text(l10n.t('Unlock')),
              ),
            ],
          ),
        );
      }
    } finally {
      _askingForPassphrase = false;
    }
  }

  /// The first unlock decrypts every stored field, so it gets a real bar rather
  /// than a spinner that looks stuck.
  Future<void> _decryptWithProgress() async {
    final progress = E2eeSession.instance.progress;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ValueListenableBuilder<double?>(
        valueListenable: progress,
        builder: (context, value, _) => AlertDialog(
          title: Text(l10n.t('Unlocking your tasks')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value == null
                    ? l10n.t('Starting…')
                    : l10n.t('Decrypting {v0}%', {'v0': (value * 100).round()}),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: value),
            ],
          ),
        ),
      ),
    );
    try {
      await widget.state.afterUnlock();
      // The lists were built from the ciphertext the replica held before the
      // unlock; read them again now that the rows are plaintext.
      await _load();
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _load() async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final queue = CompletionQueue.of(repo);
    final revision = queue.revision;
    bool stale() =>
        !mounted || repo != widget.state.repo || queue.revision != revision;
    await queue.settled;
    if (stale()) return;
    final today = _today;
    // Start the independent reads together; serially awaiting eight queries was
    // the visible delay after every tick on a large account.
    final tasksFuture = repo.tasks();
    final projectsFuture = repo.projects();
    final sectionsFuture = repo.db.entities('section');
    final projectPrefsFuture = repo.db.entities('project_prefs');
    final workspacesFuture = repo.workspaces();
    final membershipsFuture = repo.memberships();
    final prefsFuture = repo.userPrefs();
    final pinnedFuture = repo.pinnedTaskIds();
    final groupFuture = repo.db.meta('ui.group_deadline');
    final filterFuture = repo.db.meta('ui.quick_filter');
    final collapsedFuture = repo.db.meta('ui.collapsed');
    final tasks = await tasksFuture;
    // A timed start that passed while the app was not ticking is due now.
    advanceStartClock(tasks.map((task) => task.raw), DateTime.now());
    final projects = await projectsFuture;
    final sections = archivedSections(await sectionsFuture);
    final projectPrefs = await projectPrefsFuture;
    final workspaces = await workspacesFuture;
    final memberships = await membershipsFuture;
    final prefs = await prefsFuture;
    final queries = quickQueries(prefs['quick_queries']);
    final labels = queries.isEmpty ? const <Label>[] : await repo.labels();
    var pinned = await pinnedFuture;
    final groupByDeadline = await groupFuture == '1';
    final quickFilter = quickFilterFromId(await filterFuture);
    final quickRaw = prefs['quick_filters']?.toString() ?? '';
    final collapsedRaw = await collapsedFuture;
    if (stale()) return;
    // A task completed on another device must lose its local pin too.
    final livePinned = {
      for (final id in pinned)
        if (tasks.any(
          (task) => task.id == id && !task.isCompleted && !task.isDeleted,
        ))
          id,
    };
    if (livePinned.length != pinned.length) {
      await repo.replacePinned(livePinned);
      if (stale()) return;
      pinned = livePinned;
    }
    final defaultWorkspace =
        workspaces.where((w) => w.isDefault).map((w) => w.id).firstOrNull ??
        workspaces.map((w) => w.id).firstOrNull;
    final todayNow = _today;
    odotLog(
      'list: ${tasks.length} task(s), '
      'finishedToday=${tasks.where((t) => _finishedToday(t, todayNow)).length}, '
      'records=${tasks.where((t) => t.raw['series_id'] != null).length}',
    );
    final byParent = <String, List<Task>>{};
    for (final task in tasks) {
      final parent = task.parentId;
      if (parent != null && parent.isNotEmpty)
        byParent.putIfAbsent(parent, () => []).add(task);
    }
    setState(() {
      _tasks = tasks;
      _archivedSections = sections;
      _collapsed = (collapsedRaw ?? '')
          .split(',')
          .where((id) => id.isNotEmpty)
          .toSet();
      _subtaskProgress = {
        for (final entry in byParent.entries)
          entry.key:
              '${entry.value.where((t) => t.isCompleted).length}/${entry.value.length}',
      };
      _weekStats = computeStats(
        tasks: [
          for (final task in tasks)
            if (_isMyTask(task)) task,
        ],
        projects: projects,
        labels: const [],
        period: periodFor(StatsPeriodKind.thisWeek, _today),
        today: _today,
      );
      _workspaces = workspaces;
      _showAssignedToOthers = prefs['today_assignees']?.toString() == 'all';
      _pinned = pinned;
      _groupByDeadline = groupByDeadline;
      _inboxUndatedFirst = prefs['inbox_undated'] == 'first';
      _startTimeHold = prefs['start_time_hold'] == 'on';
      _quickFilter = quickFilter;
      _quickFilterRaw = quickRaw;
      _quickFilterLayout = quickFilterLayout(quickRaw);
      _sharedProjects = {
        for (final membership in memberships)
          if (membership.isShared) membership.projectId,
      };
      // The active workspace can disappear when it is left or deleted on another
      // device; fall back to the default instead of filtering everything out.
      if (!workspaces.any((workspace) => workspace.id == _workspaceId)) {
        _workspaceId = defaultWorkspace;
      }
      final activeWorkspace = workspaces
          .where((w) => w.id == _workspaceId)
          .firstOrNull;
      _workspaceFeatures = activeWorkspace?.features ?? const {};
      if (_view == TaskView.calendar && !_calendarEnabled)
        _view = TaskView.today;
      // A project without a workspace belongs to the account's default one.
      bool here(Project p) =>
          (p.workspaceId ?? defaultWorkspace) == _workspaceId ||
          _workspaceId == null;
      _workspaceProjects = projects.where(here).toList();
      _rawQueries = prefs['quick_queries'];
      _queries = {
        for (final choice in queries)
          choice: compileQuickQuery(
            choice.query,
            today: todayNow,
            projects: _workspaceProjects,
            labels: labels,
            userId: widget.state.account?.userId,
          ),
      };
      if (_queries[_activeQuery] == null || quickFilter != null)
        _activeQuery = null;
      _projectPrefs = {
        for (final row in projectPrefs) row['id'] as String: row,
      };
      _projectNames = {
        for (final p in projects)
          if (!p.isDeleted && here(p)) p.id: p.name,
      };
      _projectColors = {
        for (final p in projects)
          if (!p.isDeleted && here(p) && parseHexColor(p.color) != null)
            p.id: parseHexColor(p.color)!,
      };
      _projectIcons = {
        for (final p in projects)
          if (!p.isDeleted && here(p) && p.icon.isNotEmpty) p.id: p.icon,
      };
      final from = firstOfMonth(today, -3);
      final to = lastOfMonth(today, 9);
      _calendarOccurrences = occurrencesBetween(tasks, from, to);
      _loading = false;
    });
  }

  String get _today {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  bool get _calendarEnabled => _workspaceFeatures['calendar'] != false;

  bool get _reviewsEnabled => _workspaceFeatures['reviews'] != false;

  bool get _isPersonalView =>
      _view == TaskView.today ||
      _view == TaskView.upcoming ||
      _view == TaskView.anytime ||
      _view == TaskView.someday;

  /// A personal view shows unassigned tasks and tasks assigned to me; the
  /// account can opt back into seeing other people's tasks.
  bool _isMine(Task task) {
    if (_showAssignedToOthers) return true;
    return _isMyTask(task);
  }

  /// The account's own tasks, independent of the "show others" choice. Counts and
  /// the Today card keep following this even while other people's rows are shown.
  bool _isMyTask(Task task) {
    final me = widget.state.account?.userId ?? '';
    return me.isEmpty || !task.assignedToOthersOnly(me);
  }

  List<Task> get _visible {
    final today = _today;
    switch (_view) {
      case TaskView.today:
        // What is due, plus what was finished today: ticking one off moves it down
        // into "Done today" instead of vanishing.
        return _tasks
            .where(
              (t) =>
                  _isMine(t) &&
                  (inToday(t.raw, today, hold: _startTimeHold) ||
                      _finishedToday(t, today)),
            )
            .toList()
          ..sort((a, b) {
            if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
            final ak =
                '${a.dueDate ?? a.deadline ?? '9999'}${a.dueTime ?? '99:99'}';
            final bk =
                '${b.dueDate ?? b.deadline ?? '9999'}${b.dueTime ?? '99:99'}';
            return ak.compareTo(bk);
          });
      case TaskView.inbox:
        // The consolidated view: every live task, from every project and every
        // schedule state. Completed-today rows come first, then the sections are
        // assembled in _entries().
        return _tasks
            .where(
              (t) =>
                  !t.isDeleted && (!t.isCompleted || _finishedToday(t, today)),
            )
            .toList()
          ..sort((a, b) {
            if (a.isCompleted != b.isCompleted) return a.isCompleted ? -1 : 1;
            if (a.isCompleted) {
              return (b.completedAt ?? 0).compareTo(a.completedAt ?? 0);
            }
            return _position(a).compareTo(_position(b));
          });
      case TaskView.upcoming:
        // Upcoming is every open task with a day ahead of today, plus a repeating
        // task whose stored due has passed: it is shown on its next occurrence, so
        // a monthly or daily task does not sit in the past and vanish from here.
        final dated =
            <(String, Task)>[
              for (final t in _tasks)
                if (upcomingDay(t, _tasks, today) case final day?
                    when _isMine(t))
                  (day, t),
            ]..sort(
              (a, b) => '${a.$1}${a.$2.dueTime ?? '99:99'}'.compareTo(
                '${b.$1}${b.$2.dueTime ?? '99:99'}',
              ),
            );
        _upcomingDays = {for (final e in dated) e.$2.id: e.$1};
        // Everything with no date at all comes last, under Anytime, so the view
        // that answers "what is coming" also lists what has no day yet.
        final anytime = _anytime(today);
        return [for (final e in dated) e.$2, ...anytime];
      case TaskView.history:
        // The occurrence records: what was actually done or skipped, and when.
        final records =
            [
              for (final task in _tasks)
                if (task.isCompleted &&
                    task.raw['series_id'] != null &&
                    (task.raw['occurrence_date']?.toString().isNotEmpty ??
                        false))
                  task,
            ]..sort(
              (a, b) => (b.raw['occurrence_date']?.toString() ?? '').compareTo(
                a.raw['occurrence_date']?.toString() ?? '',
              ),
            );
        return records;
      case TaskView.search:
        final needle = _query.trim().toLowerCase();
        if (needle.isEmpty) return const [];
        return _tasks.where((t) {
            if (t.isDeleted) return false;
            if (t.title.toLowerCase().contains(needle)) return true;
            final notes = t.raw['description']?.toString().toLowerCase() ?? '';
            return notes.contains(needle);
          }).toList()
          // Most recent first: a search is nearly always for something just made.
          ..sort((a, b) {
            final open = (a.isCompleted ? 1 : 0).compareTo(
              b.isCompleted ? 1 : 0,
            );
            if (open != 0) return open;
            return (b.createdAt ?? 0).compareTo(a.createdAt ?? 0);
          });
      case TaskView.calendar:
        return [
          for (final entry in _calendarOccurrences)
            if (entry.$1 == _calendarDay) entry.$2,
        ]..sort(
          (a, b) => (a.dueTime ?? '99:99').compareTo(b.dueTime ?? '99:99'),
        );
      case TaskView.project:
        final root = _projectId;
        if (root == null) return [];
        final ids = projectListIds(
          root,
          _workspaceProjects,
          _projectPrefs[root],
        );
        final open =
            _tasks
                .where(
                  (t) =>
                      !t.isCompleted &&
                      !t.isDeleted &&
                      ids.contains(t.projectId),
                )
                .toList()
              ..sort((a, b) => _position(a).compareTo(_position(b)));
        return _groupByDeadline
            ? open
            : projectUndatedOrder(open, _projectPrefs[root]);
      case TaskView.anytime:
        return _anytime(today);
      case TaskView.someday:
        return _tasks.where((t) => _isMine(t) && inSomedayView(t.raw)).toList()
          ..sort((a, b) => _position(a).compareTo(_position(b)));
    }
  }

  /// Undated tasks that can be done now; a subtask waits with its parent.
  List<Task> _anytime(String today) {
    final held = HeldBack(_tasks);
    return _tasks
        .where(
          (t) => _isMine(t) && inAnytime(t.raw, today) && !held.holds(t, today),
        )
        .toList()
      ..sort((a, b) => _position(a).compareTo(_position(b)));
  }

  /// The day a consolidated-Inbox row belongs under when it is not due today:
  /// a projected repeat, a future deadline, or a future start date.
  String? _nextScheduledDay(Task task, String today) {
    final projected = upcomingDay(task, _tasks, today);
    if (projected != null && projected.compareTo(today) > 0) return projected;
    final deadline = task.raw['deadline']?.toString() ?? '';
    if (deadline.compareTo(today) > 0) return deadline;
    final start = task.raw['start']?.toString() ?? '';
    if (start.isNotEmpty && start != 'someday' && start.compareTo(today) > 0)
      return start;
    return null;
  }

  /// Completed today, in the device's own day.
  bool _finishedToday(Task task, String today) {
    final millis = task.completedAt;
    if (millis == null || task.isDeleted) return false;
    final when = DateTime.fromMillisecondsSinceEpoch(millis);
    final day =
        '${when.year.toString().padLeft(4, '0')}-'
        '${when.month.toString().padLeft(2, '0')}-'
        '${when.day.toString().padLeft(2, '0')}';
    return day == today;
  }

  static double _position(Task task) =>
      (task.raw['position'] as num?)?.toDouble() ?? 0;

  Future<bool> _changeCompletion(Task task, bool done) async {
    final repo = widget.state.repo;
    if (repo == null || !mounted) return false;
    final queue = CompletionQueue.of(repo);
    try {
      final latest = await queue.change(task, done, (updated) {
        setState(() {
          _tasks = [
            for (final row in _tasks) row.id == updated.id ? updated : row,
          ];
        });
      });
      if (!latest || !mounted || widget.state.repo != repo) return false;
      unawaited(_load());
      return true;
    } on Object {
      if (!mounted || widget.state.repo != repo) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.t('Could not save task status. Please try again.'),
          ),
        ),
      );
      await _load();
      return false;
    }
  }

  Future<void> _toggle(Task task) async {
    // In Upcoming a done repeating task is listed on its next occurrence, which
    // is open and not due yet. Ticking it must not reopen the one done today.
    if (_view == TaskView.upcoming && task.isCompleted && isRecurring(task)) {
      final day = _upcomingDays[task.id];
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              day == null
                  ? l10n.t('Already done for now.')
                  : l10n.t('Done for now — it comes round again on {v0}.', {
                      'v0': friendlyDate(day, _today),
                    }),
            ),
          ),
        );
      return;
    }
    final repo = widget.state.repo;
    if (repo == null) return;
    final current = _tasks.where((t) => t.id == task.id).firstOrNull ?? task;
    final completing = !current.isCompleted;
    if (completing) unawaited(HapticFeedback.lightImpact());
    if (!await _changeCompletion(current, completing)) return;
    // Completing the last open subtask never completes the parent silently; offer
    // it instead (the web client's one-key action).
    if (completing && task.parentId != null) {
      final parent = await repo.task(task.parentId!);
      if (parent != null && !parent.isCompleted) {
        final siblings = await repo.childrenOf(parent.id);
        if (siblings.every((s) => s.isCompleted) && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  l10n.t('All subtasks done: “{v0}” is still open.', {
                    'v0': parent.title,
                  }),
                ),
                action: SnackBarAction(
                  label: l10n.t('Complete parent'),
                  onPressed: () async {
                    await _changeCompletion(parent, true);
                  },
                ),
              ),
            );
        }
      }
    }
  }

  Widget _swipeBackground(
    BuildContext context,
    Alignment alignment,
    IconData icon,
    String label,
    Color color,
  ) {
    return Container(
      color: color.withValues(alpha: 0.16),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontVariations: alloWeightOrNull(FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _swipeTask(Task task, _SwipeAction action) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    if (action == _SwipeAction.complete) {
      final wasDone = task.isCompleted;
      unawaited(HapticFeedback.mediumImpact());
      if (!await _changeCompletion(task, !wasDone)) return;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          taskUndoBar(
            wasDone
                ? l10n.t('Marked “{v0}” not done', {'v0': task.title})
                : l10n.t('Completed “{v0}”', {'v0': task.title}),
            () async {
              await _changeCompletion(task, wasDone);
            },
          ),
        );
      return;
    }
    if (task.isCompleted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.t('Reopen the task before rescheduling it.')),
          ),
        );
      return;
    }
    final oldDue = task.raw['due'];
    final due = <String, Object?>{
      if (oldDue is Map) ...Map<String, Object?>.from(oldDue),
      'date': addDays(_today, 1),
    };
    final moved = await repo.reschedule(task, due);
    if (moved.isRefused) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              l10n.t('{v0} is already done for this series.', {
                'v0': friendlyDate(due['date'].toString(), _today),
              }),
            ),
          ),
        );
      return;
    }
    await refreshTaskSurfaces(repo);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        taskUndoBar(
          l10n.t('“{v0}” moved to tomorrow', {'v0': task.title}),
          () async {
            await moved.undo();
            await refreshTaskSurfaces(repo);
            await _load();
          },
        ),
      );
  }

  Future<void> _toggleCollapse(String id) async {
    setState(() {
      if (!_collapsed.remove(id)) _collapsed.add(id);
    });
    await widget.state.repo?.db.setMeta('ui.collapsed', _collapsed.join(','));
  }

  Future<void> _togglePin(Task task) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    await repo.setPinned(task.id, !_pinned.contains(task.id));
    await _load();
  }

  /// The row's long-press menu: subtask, move/promote, delete.
  Future<void> _taskMenu(Task task) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                task.title.isEmpty ? l10n.t('Untitled') : task.title,
                style: Theme.of(context).textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: task.parentId == null
                  ? Text(l10n.t('Top level'))
                  : Text(l10n.t('Subtask')),
            ),
            const Divider(height: 1),
            if (!task.isCompleted)
              ListTile(
                leading: Icon(
                  _pinned.contains(task.id)
                      ? Icons.push_pin
                      : Icons.push_pin_outlined,
                ),
                title: Text(
                  _pinned.contains(task.id)
                      ? l10n.t('Unpin from top')
                      : l10n.t('Pin to top'),
                ),
                subtitle: Text(
                  _pinned.contains(task.id)
                      ? l10n.t('Remove the Pinned section')
                      : l10n.t('Stay above every other section'),
                ),
                onTap: () => Navigator.of(context).pop('pin'),
              ),
            ListTile(
              leading: const Icon(Icons.subdirectory_arrow_right_rounded),
              title: Text(l10n.t('Add subtask')),
              onTap: () => Navigator.of(context).pop('subtask'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_vert_rounded),
              title: Text(l10n.t('Move under another task…')),
              onTap: () => Navigator.of(context).pop('move'),
            ),
            if (task.parentId != null)
              ListTile(
                leading: const Icon(Icons.vertical_align_top_rounded),
                title: Text(l10n.t('Move to top level')),
                onTap: () => Navigator.of(context).pop('promote'),
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                l10n.t('Delete'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'pin':
        await _togglePin(task);
      case 'subtask':
        await _addSubtask(task);
      case 'move':
        await _moveTask(task);
      case 'promote':
        try {
          await repo.setParent(task, null);
          await _load();
        } on Object catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(_errorText(e))));
          }
        }
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.t('Move to the Trash?')),
            content: Text(
              l10n.t(
                '“{v0}”{v1} can be restored from Settings → Lists → Trash.',
                {
                  'v0': task.title,
                  'v1': task.parentId == null ? ' and its subtasks' : '',
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.t('Keep')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.t('Delete')),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await repo.trash(task);
          await _load();
        }
    }
  }

  Future<void> _addSubtask(Task parent) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final projects = await repo.projects();
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) =>
          NewTaskSheet(repo: repo, projects: projects, initialParent: parent),
    );
    if (saved != true) return;
    // Show the new row where it belongs, even if the parent was folded.
    if (_collapsed.remove(parent.id)) {
      await repo.db.setMeta('ui.collapsed', _collapsed.join(','));
    }
    await _load();
  }

  Future<void> _moveTask(Task task) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final byId = {for (final t in _tasks) t.id: t};
    // A task cannot move under itself or one of its own descendants.
    final forbidden = <String>{task.id};
    for (final candidate in _tasks) {
      var parent = candidate.parentId;
      for (var depth = 0; parent != null && depth < 64; depth++) {
        if (parent == task.id) {
          forbidden.add(candidate.id);
          break;
        }
        parent = byId[parent]?.parentId;
      }
    }
    final candidates = [
      for (final candidate in _tasks)
        if (!forbidden.contains(candidate.id) &&
            !candidate.isCompleted &&
            candidate.projectId == task.projectId)
          candidate,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.vertical_align_top_rounded),
                title: Text(l10n.t('Top level')),
                trailing: task.parentId == null
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop('__top'),
              ),
              const Divider(height: 1),
              if (candidates.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.t('No other task in this project can be the parent.'),
                  ),
                ),
              for (final candidate in candidates)
                ListTile(
                  title: Text(
                    candidate.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: candidate.parentId == null
                      ? null
                      : Text(l10n.t('Subtask')),
                  trailing: task.parentId == candidate.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(candidate.id),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    try {
      await repo.setParent(task, choice == '__top' ? null : choice);
      if (choice != '__top' && _collapsed.remove(choice)) {
        await repo.db.setMeta('ui.collapsed', _collapsed.join(','));
      }
      await _load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errorText(e))));
      }
    }
  }

  String _errorText(Object error) => error is ApiException
      ? error.message
      : l10n.t('That move was not possible.');

  Future<void> _open(Task task) async {
    final repo = widget.state.repo;
    if (repo == null) return;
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
    await _load();
  }

  Future<void> _add({String? projectId}) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final projects = await repo.projects();
    if (!mounted) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => NewTaskSheet(
        repo: repo,
        projects: projects,
        initialProjectId: projectId,
      ),
    );
    if (created == true) await _load();
  }

  Future<void> _refresh() async {
    if (widget.state.isLocalOnly || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.state.syncNow();
      await _load();
      if (!mounted) return;
      // A successful sync says so for two seconds; a failure stays in the header.
      setState(() => _syncFlash = true);
      _syncTimer?.cancel();
      _syncTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _syncFlash = false);
      });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _showSyncDetails() => showSyncSheet(
    context,
    state: widget.state,
    syncing: _refreshing,
    onSyncNow: _refresh,
    onFix: _fixRejected,
  );

  /// Opens the item a refused change belongs to, so the person can correct
  /// what the server objected to (an impossible date, say). Warnings for fields
  /// that were changed go away; one that still holds the refused value stays.
  Future<void> _fixRejected(RejectedChange change) async {
    final state = widget.state;
    final repo = state.repo;
    if (repo == null) return;
    switch (change.entity) {
      case 'task':
        final task = await repo.task(change.entityId);
        if (task != null && !task.isDeleted && mounted) await _open(task);
      case 'note':
        final note = await repo.note(change.entityId);
        if (note != null && mounted) {
          await openNoteEditor(
            context,
            state,
            entity: 'note',
            id: note.id,
            title: note.raw['title']?.toString() ?? '',
            body: note.description,
          );
        }
      case 'project':
        final row = await repo.db.entity('project', change.entityId);
        if (row != null && row['deleted_at'] == null && mounted) {
          await openNoteEditor(
            context,
            state,
            entity: 'project',
            id: change.entityId,
            title: row['name']?.toString() ?? '',
            body: row['description']?.toString() ?? '',
          );
        }
      default:
        // Nothing to open for this kind: clearing is all that is possible.
        await state.resolveRejected(change.entity, change.entityId);
        return;
    }
    await state.resolveFixedRejections(change.entity, change.entityId);
    // The correction is queued; send it now rather than at the next check.
    unawaited(state.syncNow());
  }

  Future<void> _loadNewNoteMode() async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final mode = await loadNewNoteMode(repo);
    if (mounted) setState(() => _newNoteMode = mode);
  }

  void _closeFab() {
    if (_fabOpen) setState(() => _fabOpen = false);
  }

  Future<void> _fabNewTask() async {
    _closeFab();
    await _add();
  }

  Future<void> _fabNewNote() async {
    _closeFab();
    await startNewNote(context, widget.state);
    if (mounted) setState(() => _notesTick++);
  }

  Future<void> _openStats() async {
    if (!_reviewsEnabled) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => StatsScreen(state: widget.state)));
    await _load();
  }

  Future<void> _createProject(Map<String, Object?> fields) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final active = _workspaces
        .where((workspace) => workspace.id == _workspaceId)
        .firstOrNull;
    final created = await repo.createProject(
      fields['name'] as String? ?? '',
      color: fields['color'] as String?,
      icon: fields['icon'] as String?,
      workspaceId: active == null || active.isDefault ? null : active.id,
    );
    await _load();
    if (!mounted) return;
    _go(TaskView.project, projectId: created.id);
  }

  Future<void> _publicLinks(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicLinksScreen(
          state: widget.state,
          projectId: id,
          projectName: _projectNames[id] ?? l10n.t('Project'),
        ),
      ),
    );
  }

  Future<void> _shareProject(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProjectSharingScreen(
          state: widget.state,
          projectId: id,
          projectName: _projectNames[id] ?? l10n.t('Project'),
        ),
      ),
    );
    await _load();
  }

  Future<void> _updateProject(String id, Map<String, Object?> fields) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    await repo.updateProject(id, fields);
    await _load();
  }

  /// Projects are tombstoned one by one; the tasks keep their project id, which is
  /// what the server does with a deleted project too.
  Future<void> _deleteProjects(List<String> projectIds) async {
    final repo = widget.state.repo;
    if (repo == null) return;
    for (final id in projectIds) {
      await repo.trashProject(id);
    }
    if (_projectId != null && projectIds.contains(_projectId)) {
      _projectId = null;
      _view = TaskView.today;
    }
    await _load();
  }

  Future<void> _setShowAssignedToOthers(bool value) async {
    await widget.state.repo?.setUserPref(
      'today_assignees',
      value ? 'all' : 'mine',
    );
    if (!mounted) return;
    setState(() => _showAssignedToOthers = value);
    await _load();
  }

  bool get _canGroupByDeadline =>
      _view == TaskView.inbox ||
      _view == TaskView.today ||
      _view == TaskView.project;

  bool get _canViewOptions =>
      _view == TaskView.inbox ||
      _view == TaskView.today ||
      _view == TaskView.upcoming ||
      _view == TaskView.anytime ||
      _view == TaskView.someday ||
      _view == TaskView.project;

  bool get _hasViewOptions =>
      _showAssignedToOthers ||
      _groupByDeadline ||
      _quickFilter != null ||
      _activeQuery != null;

  Future<void> _showListOptions() async {
    final repo = widget.state.repo;
    if (repo == null) return;
    final expected = _rawQueries;
    final choices = _queries;
    final editable =
        !widget.state.isLocalOnly &&
        canEditQueries(widget.state.server?.version, expected);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => ListOptionsSheet(
        groupByDeadline: _groupByDeadline,
        canGroupByDeadline: _canGroupByDeadline,
        activeFilter: _quickFilter,
        activeQuery: _activeQuery,
        queries: choices,
        onSaveQuery: !editable
            ? null
            : (original, replacement) async {
                if (replacement != null) {
                  final labels = await repo.labels();
                  if (!mounted) return;
                  if (compileQuickQuery(
                        replacement.query,
                        today: _today,
                        projects: _workspaceProjects,
                        labels: labels,
                        userId: widget.state.account?.userId,
                      ) ==
                      null) {
                    throw const FormatException(
                      'Check your query. Some filters are unavailable in Odot.',
                    );
                  }
                }
                final current = (await repo.userPrefs())['quick_queries'];
                if (!mounted ||
                    widget.state.repo != repo ||
                    widget.state.isLocalOnly) {
                  throw const FormatException(
                    'Account changed. Reopen View options.',
                  );
                }
                final raw = changeQuery(
                  version: widget.state.server?.version,
                  expected: expected,
                  current: current,
                  original: original,
                  replacement: replacement,
                );
                await repo.setUserPref('quick_queries', raw);
                if (!mounted) return;
                if (original != null && _activeQuery == original)
                  _activeQuery = replacement;
                await _load();
              },
        onQuery: (choice) async {
          await repo.db.setMeta('ui.quick_filter', '');
          if (mounted)
            setState(() {
              _quickFilter = null;
              _activeQuery = choice;
            });
        },
        layout: _quickFilterLayout,
        rawLayout: _quickFilterRaw,
        showAssignedToOthers: _showAssignedToOthers,
        showAssignment: _isPersonalView,
        onGroup: (value) async {
          await repo.db.setMeta('ui.group_deadline', value ? '1' : '0');
          if (mounted) setState(() => _groupByDeadline = value);
        },
        onFilter: (value) async {
          await repo.db.setMeta('ui.quick_filter', value?.id ?? '');
          if (mounted)
            setState(() {
              _quickFilter = value;
              _activeQuery = null;
            });
        },
        onLayout: (entries, raw) async {
          await repo.setUserPref('quick_filters', raw);
          if (!mounted) return;
          setState(() {
            _quickFilterRaw = raw;
            _quickFilterLayout = entries;
            if (_quickFilter != null &&
                !entries.any((e) => e.kind == _quickFilter && e.shown)) {
              _quickFilter = null;
            }
          });
          if (_quickFilter == null)
            await repo.db.setMeta('ui.quick_filter', '');
        },
        onAssignment: _setShowAssignedToOthers,
      ),
    );
  }

  void _go(TaskView view, {String? projectId}) {
    final target = view == TaskView.calendar && !_calendarEnabled
        ? TaskView.today
        : view;
    setState(() {
      _fabOpen = false;
      if (target != TaskView.project ||
          (projectId != null && projectId != _projectId)) {
        _projectNotesTab = false;
        _showArchivedSections = false;
      }
      _view = target;
      _projectId = projectId ?? _projectId;
      if (target != TaskView.search) {
        _searchField.clear();
        _query = '';
      }
      if (target == TaskView.calendar && _calendarDay.isEmpty)
        _calendarDay = _today;
    });
    // Close the sidebar when it is what navigated; never pop the screen itself.
    _scaffoldKey.currentState?.closeDrawer();
  }

  Future<void> _chooseWorkspace() async {
    // The sheet is a full screen now: switching is one tap, but creating,
    // renaming, members, groups, leaving and transferring live there too.
    final chosen = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            WorkspacesScreen(state: widget.state, activeId: _workspaceId),
      ),
    );
    if (!mounted) return;
    if (chosen != null) setState(() => _workspaceId = chosen);
    await _load();
  }

  static Map<TaskView, String> get _titles => {
    TaskView.today: l10n.t('Today'),
    TaskView.inbox: l10n.t('Inbox'),
    TaskView.upcoming: l10n.t('Upcoming'),
    TaskView.search: l10n.t('Search'),
    TaskView.calendar: l10n.t('Calendar'),
    TaskView.anytime: l10n.t('Anytime'),
    TaskView.someday: l10n.t('Someday'),
    TaskView.history: l10n.t('History'),
  };

  String get _title => _view == TaskView.project
      ? (_projectNames[_projectId] ?? l10n.t('Project'))
      : _titles[_view]!;

  /// Today's list splits into what slipped and what is due now; Upcoming groups
  /// by day and ends with Anytime. Inside each group a task whose parent is also
  /// in the group goes under it; a child whose parent is not in the group stays
  /// at the top level, with no write.
  List<Object> _entries(List<Task> tasks) {
    final today = _today;
    final canPin =
        _view == TaskView.inbox ||
        _view == TaskView.today ||
        _view == TaskView.upcoming ||
        _view == TaskView.anytime ||
        _view == TaskView.someday ||
        _view == TaskView.project;
    final pinned = canPin
        ? tasks.where((t) => !t.isCompleted && _pinned.contains(t.id)).toList()
        : <Task>[];
    pinned.sort((a, b) {
      if (_undatedFirst && (a.dueDate == null) != (b.dueDate == null)) {
        return a.dueDate == null ? -1 : 1;
      }
      final ak = '${a.dueDate ?? '9999'}${a.dueTime ?? '99:99'}';
      final bk = '${b.dueDate ?? '9999'}${b.dueTime ?? '99:99'}';
      final byDate = ak.compareTo(bk);
      return byDate != 0 ? byDate : _position(a).compareTo(_position(b));
    });
    final rest = pinned.isEmpty
        ? tasks
        : [
            for (final task in tasks)
              if (!pinned.any((p) => p.id == task.id)) task,
          ];
    final prefix = <Object>[
      if (pinned.isNotEmpty) ...[l10n.msg('Pinned'), ..._nest(pinned)],
    ];
    if (_groupByDeadline &&
        (_view == TaskView.inbox ||
            _view == TaskView.today ||
            _view == TaskView.project)) {
      return [...prefix, ..._deadlineEntries(rest, today)];
    }
    if (_view == TaskView.inbox) {
      final done =
          rest.where((t) => t.isCompleted && _finishedToday(t, today)).toList()
            ..sort(
              (a, b) => (b.completedAt ?? 0).compareTo(a.completedAt ?? 0),
            );
      final open = rest.where((t) => !t.isCompleted).toList();
      final todayTasks = <Task>[];
      final upcoming = <(String?, Task)>[];
      final anytime = <Task>[];
      final someday = <Task>[];
      for (final task in open) {
        if (inSomedayView(task.raw)) {
          someday.add(task);
        } else if (inToday(task.raw, today, hold: _startTimeHold)) {
          todayTasks.add(task);
        } else {
          final day = _nextScheduledDay(task, today);
          if (day != null) {
            upcoming.add((day, task));
          } else if (inAnytime(task.raw, today)) {
            anytime.add(task);
          } else {
            // A sector-only task is still part of "everything"; keep it in the
            // scheduled block with no date rather than dropping it.
            upcoming.add((null, task));
          }
        }
      }
      todayTasks.sort((a, b) {
        final ak =
            '${a.dueDate ?? a.deadline ?? '9999'}${a.dueTime ?? '99:99'}';
        final bk =
            '${b.dueDate ?? b.deadline ?? '9999'}${b.dueTime ?? '99:99'}';
        return ak.compareTo(bk);
      });
      upcoming.sort((a, b) {
        final ak = '${a.$1 ?? '9999'}${a.$2.dueTime ?? '99:99'}';
        final bk = '${b.$1 ?? '9999'}${b.$2.dueTime ?? '99:99'}';
        return ak.compareTo(bk);
      });
      _inboxDays = {
        for (final entry in upcoming)
          if (entry.$1 != null) entry.$2.id: entry.$1!,
      };
      return [
        ...prefix,
        if (_inboxUndatedFirst && anytime.isNotEmpty) ...[
          'Anytime',
          ..._nest(anytime),
        ],
        if (todayTasks.isNotEmpty) ...[l10n.msg('Today'), ..._nest(todayTasks)],
        if (upcoming.isNotEmpty) ...[
          'Upcoming',
          ..._nest([for (final entry in upcoming) entry.$2]),
        ],
        if (!_inboxUndatedFirst && anytime.isNotEmpty) ...[
          'Anytime',
          ..._nest(anytime),
        ],
        if (someday.isNotEmpty) ...[l10n.msg('Someday'), ..._nest(someday)],
        if (done.isNotEmpty) ...[l10n.msg('Done today'), ..._nest(done)],
      ];
    }
    if (_view == TaskView.today) {
      final open = rest.where((t) => !t.isCompleted).toList();
      final done = rest.where((t) => t.isCompleted).toList();
      final overdue = open
          .where((t) => (t.dueDate ?? '9999').compareTo(today) < 0)
          .toList();
      final remaining = open.where((t) => !overdue.contains(t)).toList();
      return [
        ...prefix,
        if (overdue.isNotEmpty) ...[l10n.msg('Overdue'), ..._nest(overdue)],
        if (remaining.isNotEmpty) ...[l10n.msg('Today'), ..._nest(remaining)],
        if (done.isNotEmpty) ...[l10n.msg('Done today'), ..._nest(done)],
      ];
    }
    if (_view == TaskView.upcoming) {
      final out = <Object>[...prefix];
      final grouped = <String, List<Task>>{};
      for (final task in rest) {
        final day = _upcomingDays[task.id] ?? task.dueDate;
        if (day == null) continue;
        grouped.putIfAbsent(day, () => []).add(task);
      }
      for (final entry in grouped.entries) {
        out.add(friendlyDate(entry.key, today));
        out.addAll(_nest(entry.value));
      }
      final anytime = [
        for (final task in rest)
          if (_upcomingDays[task.id] == null && inAnytime(task.raw, today))
            task,
      ];
      if (anytime.isNotEmpty) {
        out.add('Anytime');
        out.addAll(_nest(anytime));
      }
      return out;
    }
    return [...prefix, ..._nest(rest)];
  }

  /// Deadline grouping for Inbox, Today and a project: open tasks split by
  /// deadline, with completed-today rows first. The group order is Earlier,
  /// Today, Tomorrow, later dates and No deadline.
  List<Object> _deadlineEntries(List<Task> tasks, String today) {
    final done =
        tasks.where((t) => t.isCompleted && _finishedToday(t, today)).toList()
          ..sort((a, b) => (b.completedAt ?? 0).compareTo(a.completedAt ?? 0));
    final groups = <String, List<Task>>{};
    for (final task in tasks) {
      if (task.isCompleted) continue;
      groups.putIfAbsent(deadlineBucket(task, today), () => []).add(task);
    }
    final labels = groups.keys.toList()
      ..sort(
        (a, b) =>
            compareDeadlineBuckets(a, b, today, undatedFirst: _undatedFirst),
      );
    for (final list in groups.values) {
      list.sort((a, b) {
        final byDeadline = (a.deadline ?? '9999').compareTo(
          b.deadline ?? '9999',
        );
        if (byDeadline != 0) return byDeadline;
        final byTime = (a.dueTime ?? '99:99').compareTo(b.dueTime ?? '99:99');
        return byTime != 0 ? byTime : _position(a).compareTo(_position(b));
      });
    }
    return [
      for (final label in labels) ...[
        label == 'Earlier' ||
                label == 'Today' ||
                label == 'Tomorrow' ||
                label == 'No deadline'
            ? label
            : friendlyDate(label, today),
        ..._nest(groups[label]!),
      ],
      if (done.isNotEmpty) ...[l10n.msg('Done today'), ..._nest(done)],
    ];
  }

  /// Depth-first rows for one group: roots keep the list's order, children go
  /// under their parent by position, folded parents hide their subtree.
  /// The parent's title for a subtask drawn as a top-level row, which happens when
  /// its parent is not in the same group (another day, or not listed at all).
  String? _orphanParentTitle(Task task) {
    final parent = task.parentId;
    if (parent == null || parent.isEmpty || parent == task.id) return null;
    return _tasks.where((t) => t.id == parent).firstOrNull?.title;
  }

  List<_TaskRowEntry> _nest(List<Task> tasks) {
    final byId = {for (final task in tasks) task.id: task};
    final rank = {for (var i = 0; i < tasks.length; i++) tasks[i].id: i};
    final children = <String, List<Task>>{};
    final roots = <Task>[];
    for (final task in tasks) {
      final parent = task.parentId;
      if (parent != null && parent != task.id && byId.containsKey(parent)) {
        children.putIfAbsent(parent, () => []).add(task);
      } else {
        roots.add(task);
      }
    }
    roots.sort((a, b) => (rank[a.id] ?? 0).compareTo(rank[b.id] ?? 0));
    for (final list in children.values) {
      list.sort((a, b) {
        final byPosition = _position(a).compareTo(_position(b));
        if (byPosition != 0) return byPosition;
        return (a.createdAt ?? 0).compareTo(b.createdAt ?? 0);
      });
    }
    final out = <_TaskRowEntry>[];
    final seen = <String>{};
    void walk(Task task, int depth) {
      if (!seen.add(task.id)) return;
      final kids = children[task.id] ?? const <Task>[];
      final collapsed = _collapsed.contains(task.id);
      out.add(_TaskRowEntry(task, depth, kids.isNotEmpty, collapsed));
      if (collapsed) return;
      for (final child in kids) {
        walk(child, depth + 1);
      }
    }

    for (final root in roots) {
      walk(root, 0);
    }
    // A cycle (only possible in a damaged log) still shows every row once.
    for (final task in tasks) {
      if (!seen.contains(task.id)) walk(task, 0);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visible = _visible;
    final match = _canViewOptions ? _queries[_activeQuery] : null;
    final tasks = match != null
        ? visible.where(match).toList()
        : _quickFilter == null
        ? visible
        : visible.where((task) => _quickFilter!.matches(task)).toList();
    final split = _view == TaskView.project && _archivedSections.isNotEmpty
        ? splitArchivedSections(tasks, _archivedSections)
        : null;
    final entries = _entries(split?.active ?? tasks);
    final archived = split?.archived ?? const <Task>[];
    if (archived.isNotEmpty) {
      entries.add(
        ListTile(
          title: Text(
            l10n.t('Archived sections ({v0})', {'v0': archived.length}),
          ),
          trailing: Icon(
            _showArchivedSections ? Icons.expand_less : Icons.expand_more,
          ),
          onTap: () =>
              setState(() => _showArchivedSections = !_showArchivedSections),
        ),
      );
      if (_showArchivedSections) entries.addAll(_nest(archived));
    }

    return PopScope(
      // Back goes to Today from anywhere and only leaves the app from Today; a
      // drawer that is open eats the gesture first.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final scaffold = _scaffoldKey.currentState;
        if (scaffold?.isDrawerOpen ?? false) {
          scaffold!.closeDrawer();
          return;
        }
        if (_fabOpen) {
          setState(() => _fabOpen = false);
          return;
        }
        if (_view == TaskView.today) {
          SystemNavigator.pop();
          return;
        }
        _go(TaskView.today);
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: AppDrawer(
          appVersion: _appVersion,
          state: widget.state,
          view: _view,
          workspaces: _workspaces,
          workspaceId: _workspaceId,
          projects: _projectNames,
          projectColors: _projectColors,
          projectIcons: _projectIcons,
          projectCounts: {
            for (final project in _projectNames.keys)
              project: _tasks
                  .where(
                    (t) =>
                        !t.isCompleted &&
                        !t.isDeleted &&
                        t.projectId == project,
                  )
                  .length,
          },
          projectId: _projectId,
          onOpen: _go,
          onProject: (id) => _go(TaskView.project, projectId: id),
          onCreateProject: _createProject,
          onUpdateProject: _updateProject,
          onShareProject: _shareProject,
          onPublicLinks: _publicLinks,
          sharedProjects: _sharedProjects,
          onDeleteProjects: _deleteProjects,
          onWorkspace: _chooseWorkspace,
          showCalendar: _calendarEnabled,
          showReviews: _reviewsEnabled,
        ),
        body: Stack(
          children: [
            RefreshIndicator(
              notificationPredicate: (_) => !widget.state.isLocalOnly,
              onRefresh: _refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverAppBar(
                    pinned: true,
                    title: _view == TaskView.search
                        ? TextField(
                            controller: _searchField,
                            autofocus: true,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: l10n.t('Search tasks'),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                            ),
                            style: theme.textTheme.titleMedium,
                          )
                        : Text(
                            _title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontVariations: alloWeightOrNull(FontWeight.w800),
                              letterSpacing: -0.6,
                            ),
                          ),
                    actions: [
                      if (_canViewOptions)
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            tooltip: l10n.t('View options'),
                            onPressed: _showListOptions,
                            icon: Icon(
                              _hasViewOptions
                                  ? Icons.filter_alt
                                  : Icons.filter_alt_outlined,
                              color: _hasViewOptions ? scheme.primary : null,
                            ),
                          ),
                        ),
                      if (!widget.state.isLocalOnly)
                        HomeSyncButton(
                          state: widget.state,
                          syncing: _refreshing,
                          onTap: _showSyncDetails,
                        ),
                      IconButton(
                        tooltip: l10n.t('Settings'),
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  SettingsScreen(state: widget.state),
                            ),
                          );
                          // The New note button's label follows the setting.
                          await _loadNewNoteMode();
                        },
                        icon: const Icon(Icons.tune_rounded),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                  SliverToBoxAdapter(
                    child: _Header(
                      subtitle: _view == TaskView.today
                          ? longToday(DateTime.now())
                          : (_view == TaskView.calendar
                                ? friendlyDate(_calendarDay, _today)
                                : (_view == TaskView.inbox
                                      ? l10n.t('Everything, in one place')
                                      : null)),
                      state: widget.state,
                      shown: _isPersonalView
                          ? tasks.where(_isMyTask).length
                          : tasks.length,
                      showSync: _syncFlash && !widget.state.isLocalOnly,
                    ),
                  ),
                  if (_view == TaskView.today &&
                      _reviewsEnabled &&
                      _showWeekStats &&
                      _weekStats != null)
                    SliverToBoxAdapter(
                      child: _WeekCard(stats: _weekStats!, onTap: _openStats),
                    ),
                  if (_view == TaskView.today &&
                      _showDailyNoteCard &&
                      widget.state.repo != null)
                    SliverToBoxAdapter(
                      child: DailyNoteCard(
                        state: widget.state,
                        day: _today,
                        reloadKey: (_notesTick, widget.state.lastSync),
                      ),
                    ),
                  if (_view == TaskView.project &&
                      _projectId != null &&
                      widget.state.repo != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: false,
                              icon: const Icon(
                                Icons.checklist_rounded,
                                size: 18,
                              ),
                              label: Text(l10n.t('Tasks')),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: const Icon(
                                Icons.sticky_note_2_outlined,
                                size: 18,
                              ),
                              label: Text(l10n.t('Notes')),
                            ),
                          ],
                          selected: {_projectNotesTab},
                          onSelectionChanged: (value) =>
                              setState(() => _projectNotesTab = value.first),
                        ),
                      ),
                    ),
                  if (_view == TaskView.calendar)
                    SliverToBoxAdapter(
                      child: MonthCalendar(
                        // A repeating task appears once per occurrence, so the grid's
                        // dots count what actually falls on each day.
                        tasks: [
                          for (final entry in _calendarOccurrences)
                            Task(entry.$2.id, {
                              ...entry.$2.raw,
                              'due': {'date': entry.$1},
                            }),
                        ],
                        initialMonth: DateTime.now(),
                        onDaySelected: (day) => setState(() {
                          _calendarDay =
                              '${day.year.toString().padLeft(4, '0')}-'
                              '${day.month.toString().padLeft(2, '0')}-'
                              '${day.day.toString().padLeft(2, '0')}';
                        }),
                      ),
                    ),
                  if (_view == TaskView.calendar &&
                      _showDailyNoteCard &&
                      _calendarDay.isNotEmpty &&
                      widget.state.repo != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: DailyNoteCard(
                          state: widget.state,
                          day: _calendarDay,
                          reloadKey: (_notesTick, widget.state.lastSync),
                        ),
                      ),
                    ),
                  if (_view == TaskView.project &&
                      _projectNotesTab &&
                      _projectId != null &&
                      widget.state.repo != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 96),
                        child: ProjectNotesPanel(
                          key: ValueKey('project-notes-$_projectId'),
                          state: widget.state,
                          projectId: _projectId!,
                          projectName:
                              _projectNames[_projectId] ?? l10n.t('Project'),
                          reloadKey: (_notesTick, widget.state.lastSync),
                        ),
                      ),
                    )
                  else if (_loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (tasks.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(view: _view),
                    )
                  else ...[
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final entry = entries[index];
                        if (entry is Widget) return entry;
                        if (entry is String) {
                          return SectionLabel(
                            l10n.t(entry),
                            color: entry == 'Overdue'
                                ? scheme.error
                                : (entry == 'Pinned' ? scheme.primary : null),
                            icon: entry == 'Pinned'
                                ? Icons.push_pin_rounded
                                : null,
                          );
                        }
                        final row = entry as _TaskRowEntry;
                        final task = row.task;
                        final recurrenceRule = recurrenceFor(task, _tasks);
                        return Dismissible(
                          key: ValueKey(
                            'swipe-${task.id}-${row.depth}-${task.isCompleted}',
                          ),
                          // A completed row can only be swiped back open; rescheduling
                          // something already done made it disappear from Done Today.
                          direction: task.isCompleted
                              ? DismissDirection.startToEnd
                              : DismissDirection.horizontal,
                          background: _swipeBackground(
                            context,
                            Alignment.centerLeft,
                            task.isCompleted
                                ? Icons.undo_rounded
                                : Icons.check_rounded,
                            task.isCompleted
                                ? l10n.t('Reopen')
                                : l10n.t('Complete'),
                            scheme.primary,
                          ),
                          secondaryBackground: _swipeBackground(
                            context,
                            Alignment.centerRight,
                            Icons.event_rounded,
                            l10n.t('Tomorrow'),
                            scheme.secondary,
                          ),
                          onDismissed: (direction) => unawaited(
                            _swipeTask(
                              task,
                              direction == DismissDirection.startToEnd
                                  ? _SwipeAction.complete
                                  : _SwipeAction.schedule,
                            ),
                          ),
                          child: _TaskRow(
                            key: ValueKey(task.id),
                            task: task,
                            today: _today,
                            depth: row.depth,
                            hasChildren: row.hasChildren,
                            collapsed: row.collapsed,
                            progress: _subtaskProgress[task.id],
                            details: widget.state.rowDetails,
                            compact: widget.state.compact,
                            recurrenceRule: recurrenceRule,
                            // Descendant rows still need their own project name.
                            projectName:
                                task.projectId == null ||
                                    (_view == TaskView.project &&
                                        task.projectId == _projectId)
                                ? null
                                : _projectNames[task.projectId],
                            projectColor: task.projectId == null
                                ? null
                                : _projectColors[task.projectId],
                            dueOverride: switch (_view) {
                              TaskView.upcoming => _upcomingDays[task.id],
                              TaskView.inbox => _inboxDays[task.id],
                              TaskView.calendar => _calendarDay,
                              _ => null,
                            },
                            // Upcoming lists a repeating task on its next occurrence, which
                            // is not done even though today's was.
                            showDone:
                                !(_view == TaskView.upcoming &&
                                    recurrenceRule.isNotEmpty),
                            showTodayLabel: _view != TaskView.today,
                            parentTitle: row.depth == 0
                                ? _orphanParentTitle(task)
                                : null,
                            hasNotes:
                                task.raw['description']
                                    ?.toString()
                                    .trim()
                                    .isNotEmpty ==
                                true,
                            onToggle: () => _toggle(task),
                            onOpen: () => _open(task),
                            onMenu: () => _taskMenu(task),
                            onToggleCollapse: () => _toggleCollapse(task.id),
                          ),
                        );
                      }, childCount: entries.length),
                    ),
                    // Room for the add button to clear the last row.
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  ],
                ],
              ),
            ),
            // Tapping the dimmed page folds the add button away.
            if (_fabOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeFab,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.scrim
                        .withValues(alpha: 0.45),
                  ),
                ),
              ),
          ],
        ),
        floatingActionButton:
            _view == TaskView.project &&
                _projectNotesTab &&
                _projectId != null &&
                widget.state.repo != null
            ? FloatingActionButton.extended(
                onPressed: () async {
                  await openNewNote(
                    context,
                    widget.state,
                    projectId: _projectId,
                  );
                  if (mounted) setState(() => _notesTick++);
                },
                tooltip: l10n.t('New note'),
                icon: const Icon(Icons.edit_note_rounded),
                label: Text(l10n.t('New note')),
              )
            : SpeedDialFab(
                open: _fabOpen,
                onToggle: () => setState(() => _fabOpen = !_fabOpen),
                onNewTask: () => unawaited(_fabNewTask()),
                onNewNote: () => unawaited(_fabNewNote()),
                taskLabel: l10n.t('Add task'),
                noteLabel: _newNoteMode == 'daily'
                    ? l10n.t("Today's note")
                    : l10n.t('New note'),
              ),
        bottomNavigationBar: _BottomBar(view: _view, onSelect: _go),
      ),
    );
  }
}

/// A compact "this week" card on Today: the completion count and a week of
/// bars. It opens the full Statistics screen.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.stats, required this.onTap});

  final Stats stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busiest = stats.busiest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Icon(Icons.insights_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stats.completed == 1
                            ? l10n.t('1 task done this week')
                            : l10n.t('{v0} tasks done this week', {
                                'v0': stats.completed,
                              }),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontVariations: alloWeightOrNull(FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 18,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final day in stats.perDay)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 2),
                                  child: Container(
                                    height: day.count == 0
                                        ? 2
                                        : 4 +
                                              (14 *
                                                  day.count /
                                                  (busiest == 0 ? 1 : busiest)),
                                    decoration: BoxDecoration(
                                      color: day.count == 0
                                          ? scheme.surfaceContainerHighest
                                          : scheme.primary,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.state,
    required this.shown,
    this.subtitle,
    this.showSync = false,
  });

  final String? subtitle;
  final AppState state;
  final int shown;

  /// True for a couple of seconds after a sync that worked.
  final bool showSync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
      fontVariations: alloWeightOrNull(FontWeight.w500),
    );
    final last = state.lastSync;
    final error = state.syncError;
    final sync = [
      last == null
          ? l10n.t('not synced yet')
          : l10n.t('synced {v0}', {'v0': _ago(last)}),
      if (state.pending > 0)
        l10n.t('{v0} waiting to send', {'v0': state.pending}),
    ].join(' · ');
    final count = shown == 1
        ? l10n.t('1 task')
        : l10n.t('{v0} tasks', {'v0': shown});

    return Padding(
      padding: const EdgeInsets.fromLTRB(listLeftEdge, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle == null ? count : '$subtitle · $count', style: muted),
          if (!state.isLocalOnly && (error != null || showSync)) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  error != null
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_done_outlined,
                  size: 14,
                  color: error != null ? scheme.error : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    error ?? sync,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: error != null
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _ago(DateTime when) {
    final d = DateTime.now().difference(when);
    if (d.inSeconds < 60) return l10n.t('just now');
    if (d.inMinutes < 60) return l10n.t('{v0}m ago', {'v0': d.inMinutes});
    if (d.inHours < 24) return l10n.t('{v0}h ago', {'v0': d.inHours});
    return l10n.t('{v0}d ago', {'v0': d.inDays});
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.view});

  final TaskView view;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, title, hint) = switch (view) {
      TaskView.today => (
        Icons.wb_sunny_outlined,
        l10n.t('Nothing due today'),
        l10n.t('Enjoy the quiet, or add something with +.'),
      ),
      TaskView.inbox => (
        Icons.inbox_outlined,
        l10n.t('No tasks yet'),
        l10n.t('Every task from every project will show up here.'),
      ),
      TaskView.upcoming => (
        Icons.date_range_outlined,
        l10n.t('Nothing coming up'),
        l10n.t('Tasks with a future date show up here.'),
      ),
      TaskView.search => (
        Icons.search,
        l10n.t('Search your tasks'),
        l10n.t('Type above to look through titles and notes.'),
      ),
      TaskView.calendar => (
        Icons.calendar_month_outlined,
        l10n.t('Nothing this day'),
        l10n.t('Pick another day above.'),
      ),
      TaskView.project => (
        Icons.folder_open_outlined,
        l10n.t('Nothing open here'),
        l10n.t('This project has no open tasks.'),
      ),
      TaskView.anytime => (
        Icons.layers_outlined,
        l10n.t('Nothing waiting'),
        l10n.t('Tasks with no date show up here.'),
      ),
      TaskView.someday => (
        Icons.bedtime_outlined,
        l10n.t('Nothing in Someday'),
        l10n.t('Park ideas here for later.'),
      ),
      TaskView.history => (
        Icons.history_rounded,
        l10n.t('Nothing done yet'),
        l10n.t('Occurrences you finish or skip show up here.'),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 80),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Two soft rings round the icon so the empty page still has a focal point.
          Container(
            width: 104,
            height: 104,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.18),
                ),
              ),
              child: Icon(icon, size: 32, color: scheme.primary),
            ),
          ),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            hint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of a nested list: the task, how deep it is, and whether it has
/// children in this group and is folded.
class _TaskRowEntry {
  const _TaskRowEntry(this.task, this.depth, this.hasChildren, this.collapsed);

  final Task task;
  final int depth;
  final bool hasChildren;
  final bool collapsed;
}

/// How far each level of subtasks is pushed in.
const _indentStep = 28.0;

enum _SwipeAction { complete, schedule }

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    super.key,
    required this.task,
    required this.today,
    required this.onToggle,
    required this.onOpen,
    required this.onMenu,
    this.depth = 0,
    this.hasChildren = false,
    this.collapsed = false,
    this.onToggleCollapse,
    this.progress,
    this.details = 'all',
    this.compact = false,
    this.recurrenceRule,
    this.projectName,
    this.projectColor,
    this.dueOverride,
    this.showDone = true,
    this.showTodayLabel = true,
    this.parentTitle,
    this.hasNotes = false,
  });

  final Task task;
  final String today;

  /// The task has a note; a small mark says so without opening it.
  final bool hasNotes;
  final int depth;
  final bool hasChildren;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;

  /// "2/3" over direct children, or null when there are none.
  final String? progress;

  /// all, dates or minimal: how much of the row's metadata to show.
  final String details;
  final bool compact;
  final String? recurrenceRule;

  /// The day to show instead of `due` (Upcoming projects a repeating task).
  final String? dueOverride;

  /// Draw the task as finished when it is. False for a future occurrence of a
  /// repeating task, which is open even when the one before it was done.
  final bool showDone;

  /// Write "Today" for a task due today with no time. False on the Today view,
  /// where every row is today's and the word is only noise.
  final bool showTodayLabel;

  /// The title of this task's parent when the parent is not in the list (so the
  /// row cannot sit under it): a subtask on its own says whose it is.
  final String? parentTitle;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onMenu;
  final String? projectName;
  final Color? projectColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = dueOverride ?? task.dueDate;
    final days = date == null ? null : daysBetween(today, date);
    final overdue = days != null && days < 0;
    final estimate = task.estimateMinutes;
    final done = task.isCompleted && showDone;
    final muted = scheme.onSurfaceVariant;

    // The right-hand side carries the details: the date on top, in the colour that
    // says how urgent it is, and the small facts under it. The title gets the rest
    // of the row to itself.
    String? dateLabel;
    if (date != null && details != 'minimal') {
      dateLabel = days == 0
          ? (task.dueTime ?? (showTodayLabel ? l10n.t('Today') : null))
          : [friendlyDate(date, today), ?task.dueTime].join(' ');
    }
    final dateColor = done
        ? muted
        : (overdue ? scheme.error : (days == 0 ? scheme.primary : muted));

    final small = theme.textTheme.labelSmall?.copyWith(
      color: muted,
      fontWeight: FontWeight.w600,
      fontVariations: alloWeightOrNull(FontWeight.w600),
    );
    final facts = <Widget>[
      if (hasNotes && details != 'minimal')
        Icon(Icons.notes_rounded, size: 13, color: muted),
      if (progress != null && details != 'minimal') ...[
        Icon(Icons.account_tree_outlined, size: 12, color: muted),
        Text(progress!, style: small),
      ],
      if (details == 'all') ...[
        if (recurrenceRule != null && recurrenceRule!.isNotEmpty)
          Icon(Icons.repeat_rounded, size: 13, color: muted),
        if (estimate != null) Text(durationLabel(estimate), style: small),
        if (projectName != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 88),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: projectColor ?? scheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                Flexible(
                  child: Text(
                    projectName!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: small,
                  ),
                ),
              ],
            ),
          ),
      ],
    ];
    final hasDetails = dateLabel != null || facts.isNotEmpty;

    final leftInset = 6.0 + depth * _indentStep;
    final vertical = compact ? 0.0 : 3.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onOpen,
            onLongPress: onMenu,
            child: Stack(
              children: [
                // A rail for each level of nesting, like the bar beside a nested
                // list, so a subtask reads as belonging to the task above it.
                for (var level = 0; level < depth; level++)
                  Positioned(
                    left: 6.0 + level * _indentStep + 14,
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: ColoredBox(
                      color: scheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    leftInset,
                    vertical,
                    16,
                    vertical,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        TaskCheck(
                          done: done,
                          priority: task.priority,
                          onChanged: onToggle,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  task.title,
                                  maxLines: compact ? 1 : 2,
                                  // Next to the fold arrow a long title fades out
                                  // instead of running into it.
                                  overflow: hasChildren
                                      ? TextOverflow.fade
                                      : TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontSize: depth > 0 ? 15 : null,
                                    fontWeight: FontWeight.w500,
                                    fontVariations: alloWeightOrNull(
                                      FontWeight.w500,
                                    ),
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                    decorationColor: muted,
                                    color: done ? muted : scheme.onSurface,
                                  ),
                                ),
                                if (parentTitle != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons
                                              .subdirectory_arrow_right_rounded,
                                          size: 13,
                                          color: muted,
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            parentTitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: small,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (hasChildren)
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton(
                              tooltip: collapsed
                                  ? l10n.t('Show subtasks')
                                  : l10n.t('Hide subtasks'),
                              padding: EdgeInsets.zero,
                              iconSize: 22,
                              icon: Icon(
                                collapsed
                                    ? Icons.chevron_right_rounded
                                    : Icons.expand_more_rounded,
                                color: muted,
                              ),
                              onPressed: onToggleCollapse,
                            ),
                          ),
                        if (hasDetails) ...[
                          SizedBox(width: hasChildren ? 4 : 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (dateLabel != null)
                                  Text(
                                    dateLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: dateColor,
                                          fontWeight: FontWeight.w600,
                                          fontVariations: alloWeightOrNull(
                                            FontWeight.w600,
                                          ),
                                        ),
                                  ),
                                if (facts.isNotEmpty)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: dateLabel != null ? 2 : 0,
                                    ),
                                    child: Wrap(
                                      alignment: WrapAlignment.end,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 2,
                                      children: facts,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _sidebarRowPadding = EdgeInsets.symmetric(horizontal: 16);

/// The sidebar: the workspace at the top (tap to switch), then the destinations
/// the bottom bar has no room for, then this workspace's projects.
/// The sidebar. It takes what it shows rather than reading the app state, so
/// `test/sidebar_account_test.dart` can pump it on its own: the account card's
/// alignment is a layout fact that only a built drawer shows.
class AppDrawer extends StatelessWidget {
  /// The drawer with an empty account, for that test.
  @visibleForTesting
  static Widget forTest({required AppState state}) => AppDrawer(
    state: state,
    appVersion: '',
    view: TaskView.today,
    workspaces: const [],
    workspaceId: '',
    projects: const {},
    projectColors: const {},
    projectIcons: const {},
    projectCounts: const {},
    projectId: null,
    onOpen: (_) {},
    onProject: (_) {},
    onCreateProject: (_) {},
    onUpdateProject: (_, _) {},
    onShareProject: (_) {},
    onPublicLinks: (_) {},
    sharedProjects: const {},
    onDeleteProjects: (_) {},
    onWorkspace: () {},
    showCalendar: true,
    showReviews: false,
  );

  const AppDrawer({
    super.key,
    required this.state,
    required this.appVersion,
    required this.view,
    required this.workspaces,
    required this.workspaceId,
    required this.projects,
    required this.projectColors,
    required this.projectIcons,
    required this.projectCounts,
    required this.projectId,
    required this.onOpen,
    required this.onProject,
    required this.onCreateProject,
    required this.onUpdateProject,
    required this.onShareProject,
    required this.onPublicLinks,
    required this.sharedProjects,
    required this.onDeleteProjects,
    required this.onWorkspace,
    required this.showCalendar,
    required this.showReviews,
  });

  final AppState state;
  final String appVersion;
  final TaskView view;
  final List<Workspace> workspaces;
  final String? workspaceId;
  final Map<String, String> projects;
  final Map<String, Color> projectColors;
  final Map<String, String> projectIcons;
  final Map<String, int> projectCounts;

  /// The project currently open, so its row is the selected one.
  final String? projectId;
  final void Function(TaskView) onOpen;
  final void Function(String projectId) onProject;
  final void Function(Map<String, Object?> fields) onCreateProject;
  final void Function(String projectId, Map<String, Object?> fields)
  onUpdateProject;
  final void Function(String projectId) onShareProject;
  final void Function(String projectId) onPublicLinks;
  final Set<String> sharedProjects;
  final void Function(List<String> projectIds) onDeleteProjects;
  final VoidCallback onWorkspace;
  final bool showCalendar;
  final bool showReviews;

  /// `v1.5.0` reads as `v1.5.0`, not `vv1.5.0`.
  static String _versionLabel(String? version) => serverVersionLabel(version);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = workspaces.where((w) => w.id == workspaceId).firstOrNull;
    final workspaceName = current?.name ?? l10n.t('Workspace');
    // The sidebar follows the same Density choice as the rest of the app; it used
    // to be permanently compact, which made it feel like a different product.
    final rowDensity = state.compact
        ? const VisualDensity(horizontal: 0, vertical: -3)
        : VisualDensity.standard;
    final rowMinPadding = state.compact ? 2.0 : 6.0;

    // Rows are inset from the drawer edge and highlighted as rounded pills.
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: child,
    );

    // Every leading is the same 24px box: a project dot, a project icon, a
    // destination icon and the selection checkbox then all start their title at
    // the same x.
    Widget mark(Widget child) =>
        SizedBox(width: 24, height: 24, child: Center(child: child));

    Widget destination(TaskView target, IconData icon, String label) {
      final selected = view == target;
      return inset(
        ListTile(
          dense: true,
          visualDensity: rowDensity,
          contentPadding: _sidebarRowPadding,
          minVerticalPadding: rowMinPadding,
          leading: mark(Icon(icon, size: 20)),
          title: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontVariations: alloWeightOrNull(
                selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          selected: selected,
          selectedColor: scheme.primary,
          onTap: () => onOpen(target),
        ),
      );
    }

    const rule = Divider(height: 8, indent: 20, endIndent: 20);

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onWorkspace,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                child: Row(
                  children: [
                    Builder(
                      builder: (context) {
                        // The owner picks an icon and a colour for each workspace;
                        // show theirs rather than one generic glyph.
                        final accent =
                            parseHexColor(current?.color) ?? scheme.primary;
                        return Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            workspaceIcon(current?.icon ?? ''),
                            size: 18,
                            color: accent,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        workspaceName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontVariations: alloWeightOrNull(FontWeight.w800),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: scheme.field,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            rule,
            destination(TaskView.search, Icons.search, l10n.t('Search')),
            destination(
              TaskView.upcoming,
              Icons.date_range_outlined,
              l10n.t('Upcoming'),
            ),
            if (showCalendar)
              destination(
                TaskView.calendar,
                Icons.calendar_month_outlined,
                l10n.t('Calendar'),
              ),
            rule,
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _ProjectSection(
                    projects: projects,
                    colors: projectColors,
                    icons: projectIcons,
                    counts: projectCounts,
                    currentId: view == TaskView.project ? projectId : null,
                    onOpen: onProject,
                    onCreate: onCreateProject,
                    onUpdate: onUpdateProject,
                    onShare: onShareProject,
                    onPublicLinks: onPublicLinks,
                    sharedProjects: sharedProjects,
                    onDelete: onDeleteProjects,
                    inset: inset,
                    compact: state.compact,
                  ),
                  destination(
                    TaskView.anytime,
                    Icons.layers_outlined,
                    l10n.t('Anytime'),
                  ),
                  destination(
                    TaskView.someday,
                    Icons.bedtime_outlined,
                    l10n.t('Someday'),
                  ),
                  destination(
                    TaskView.history,
                    Icons.history_rounded,
                    l10n.t('History'),
                  ),
                ],
              ),
            ),
            rule,
            inset(
              ListTile(
                dense: true,
                visualDensity: rowDensity,
                contentPadding: _sidebarRowPadding,
                minVerticalPadding: rowMinPadding,
                leading: mark(const Icon(Icons.timeline_rounded, size: 20)),
                title: Text(
                  l10n.t('Activity'),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontVariations: alloWeightOrNull(FontWeight.w500),
                  ),
                ),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute(
                      builder: (_) => ActivityScreen(state: state),
                    ),
                  );
                },
              ),
            ),
            inset(
              ListTile(
                dense: true,
                visualDensity: rowDensity,
                contentPadding: _sidebarRowPadding,
                minVerticalPadding: rowMinPadding,
                leading: mark(
                  const Icon(Icons.sticky_note_2_outlined, size: 20),
                ),
                title: Text(
                  l10n.t('Notes'),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontVariations: alloWeightOrNull(FontWeight.w500),
                  ),
                ),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute(
                      builder: (_) => NotesScreen(state: state),
                    ),
                  );
                },
              ),
            ),
            inset(
              ListTile(
                dense: true,
                visualDensity: rowDensity,
                contentPadding: _sidebarRowPadding,
                minVerticalPadding: rowMinPadding,
                leading: mark(const Icon(Icons.mail_outline_rounded, size: 20)),
                title: Text(
                  l10n.t('Invitations'),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontVariations: alloWeightOrNull(FontWeight.w500),
                  ),
                ),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute(
                      builder: (_) => InvitationsScreen(state: state),
                    ),
                  );
                },
              ),
            ),
            if (showReviews)
              inset(
                ListTile(
                  dense: true,
                  visualDensity: rowDensity,
                  contentPadding: _sidebarRowPadding,
                  minVerticalPadding: rowMinPadding,
                  leading: mark(const Icon(Icons.insights_rounded, size: 20)),
                  title: Text(
                    l10n.t('Statistics'),
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontVariations: alloWeightOrNull(FontWeight.w500),
                    ),
                  ),
                  onTap: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(
                      MaterialPageRoute(
                        builder: (_) => StatsScreen(state: state),
                      ),
                    );
                  },
                ),
              ),
            inset(
              ListTile(
                dense: true,
                visualDensity: rowDensity,
                contentPadding: _sidebarRowPadding,
                minVerticalPadding: rowMinPadding,
                leading: mark(
                  const Icon(Icons.delete_outline_rounded, size: 20),
                ),
                title: Text(
                  l10n.t('Trash'),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontVariations: alloWeightOrNull(FontWeight.w500),
                  ),
                ),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute(
                      builder: (_) => TrashScreen(state: state),
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 18, indent: 20, endIndent: 20),
            // The account card is drawn rather than left to ListTile, but it uses
            // the exact geometry of the rows above: the same 16 px side padding,
            // the same 24 px leading box and the same 16 px gap to the text. The
            // avatar is larger than the box, so it overflows it equally on both
            // sides and stays centred on the icons' column, and the name starts at
            // the same x as every row title.
            inset(
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: state.isLocalOnly
                    ? null
                    : () async {
                        if (!await confirmSignOut(context, state)) return;
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                        await state.signOut();
                      },
                child: Padding(
                  padding: _sidebarRowPadding.add(
                    const EdgeInsets.symmetric(vertical: 6),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 40,
                        // Tight on both axes: with only the width pinned the
                        // row's 40 px height was passed down and stretched the
                        // picture into an ellipse.
                        child: OverflowBox(
                          minWidth: 28,
                          maxWidth: 28,
                          minHeight: 28,
                          maxHeight: 28,
                          child: AccountAvatar(state: state, size: 28),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              state.account?.displayName ?? l10n.t('Signed in'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontVariations: alloWeightOrNull(
                                  FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              state.isLocalOnly
                                  ? (appVersion.isEmpty
                                        ? 'Odot'
                                        : 'Odot $appVersion')
                                  : 'OpenTodo ${_versionLabel(state.server?.version)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!state.isLocalOnly)
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            tooltip: l10n.t('Sign out'),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.logout_rounded, size: 20),
                            onPressed: () async {
                              if (!await confirmSignOut(context, state)) return;
                              if (!context.mounted) return;
                              Navigator.of(context).pop();
                              await state.signOut();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// The bottom bar: the four destinations the web app has. Views opened from the
/// sidebar highlight nothing here, which a NavigationBar cannot express.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.view, required this.onSelect});

  final TaskView view;
  final void Function(TaskView) onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = [
      (TaskView.inbox, Icons.inbox_outlined, Icons.inbox, l10n.t('Inbox')),
      (
        TaskView.today,
        Icons.wb_sunny_outlined,
        Icons.wb_sunny,
        l10n.t('Today'),
      ),
      (
        TaskView.upcoming,
        Icons.date_range_outlined,
        Icons.date_range,
        l10n.t('Upcoming'),
      ),
      (TaskView.search, Icons.search_outlined, Icons.search, l10n.t('Search')),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.card,
        border: Border(top: BorderSide(color: scheme.cardBorder)),
      ),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final item in items)
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelect(item.$1),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // The selected destination sits in a soft pill.
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            width: 52,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: view == item.$1
                                  ? scheme.primary.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              view == item.$1 ? item.$3 : item.$2,
                              size: 22,
                              color: view == item.$1
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.$4,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: view == item.$1
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontVariations: alloWeightOrNull(
                                view == item.$1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                              color: view == item.$1
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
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

/// The project list in the sidebar: open one, add one, edit one by holding it,
/// or select several and delete them together (with a confirmation, because a
/// tombstone is a delete).
class _ProjectSection extends StatefulWidget {
  const _ProjectSection({
    required this.projects,
    required this.colors,
    required this.icons,
    required this.counts,
    required this.currentId,
    required this.onOpen,
    required this.onCreate,
    required this.onUpdate,
    required this.onShare,
    required this.onPublicLinks,
    required this.sharedProjects,
    required this.onDelete,
    required this.inset,
    required this.compact,
  });

  final Map<String, String> projects;
  final Map<String, Color> colors;
  final Map<String, String> icons;
  final Map<String, int> counts;
  final String? currentId;
  final void Function(String projectId) onOpen;
  final void Function(Map<String, Object?> fields) onCreate;
  final void Function(String projectId, Map<String, Object?> fields) onUpdate;
  final void Function(String projectId) onShare;
  final void Function(String projectId) onPublicLinks;
  final Set<String> sharedProjects;
  final void Function(List<String> projectIds) onDelete;
  final Widget Function(Widget child) inset;
  final bool compact;

  @override
  State<_ProjectSection> createState() => _ProjectSectionState();
}

class _ProjectSectionState extends State<_ProjectSection> {
  bool _selecting = false;
  final Set<String> _selected = {};

  /// A palette rather than a colour wheel: enough to tell projects apart, and the
  /// same names the web app uses.
  static const _palette = [
    '#64748b',
    '#3b82f6',
    '#6366f1',
    '#8b5cf6',
    '#ec4899',
    '#ef4444',
    '#f59e0b',
    '#10b981',
    '#14b8a6',
    '#0ea5e9',
  ];

  Future<void> _edit({String? id}) async {
    final hue = id == null
        ? _palette[1]
        : _hexOf(widget.colors[id]) ?? _palette[1];
    final result = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ProjectEditor(
        name: id == null ? '' : (widget.projects[id] ?? ''),
        color: hue,
        icon: id == null ? '' : (widget.icons[id] ?? ''),
        palette: _palette,
        editing: id != null,
      ),
    );
    if (result == null) return;
    if (id == null) {
      widget.onCreate(result);
    } else {
      widget.onUpdate(id, result);
    }
  }

  static String? _hexOf(Color? color) {
    if (color == null) return null;
    final value = color.toARGB32() & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0')}';
  }

  /// Holding a project offers what you would want to do with it.
  Future<void> _menu(String id) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                widget.projects[id] ?? l10n.t('Project'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontVariations: alloWeightOrNull(FontWeight.w700),
                ),
              ),
              subtitle: Text(l10n.t('Hold to edit, share or delete')),
              dense: true,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: Text(l10n.t('Share project…')),
              onTap: () => Navigator.of(context).pop('share'),
            ),
            ListTile(
              leading: const Icon(Icons.public_rounded),
              title: Text(l10n.t('Public link…')),
              subtitle: Text(
                l10n.t('A read-only page for people without an account'),
              ),
              onTap: () => Navigator.of(context).pop('public'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.t('Edit project')),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: Text(l10n.t('Delete project')),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _edit(id: id);
    } else if (action == 'share') {
      widget.onShare(id);
    } else if (action == 'public') {
      widget.onPublicLinks(id);
    } else {
      await _confirmDelete([id]);
    }
  }

  Future<void> _confirmDelete([List<String>? only]) async {
    final ids = only ?? _selected.where(widget.projects.containsKey).toList();
    final names = [
      for (final id in ids)
        if (widget.projects[id] != null) widget.projects[id]!,
    ];
    if (names.isEmpty) return;
    final shown = names.take(5).join(', ');
    final more = names.length > 5 ? ' and ${names.length - 5} more' : '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          names.length == 1
              ? l10n.t('Delete this project?')
              : l10n.t('Delete {v0} projects?', {'v0': names.length}),
        ),
        content: Text(
          '$shown$more',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.t('Keep')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.t('Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    widget.onDelete(ids);
  }

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rowDensity = widget.compact
        ? const VisualDensity(horizontal: 0, vertical: -3)
        : VisualDensity.standard;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.t('PROJECTS ({v0})', {'v0': widget.projects.length}),
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w800,
                    fontVariations: alloWeightOrNull(FontWeight.w800),
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                tooltip: _selecting
                    ? l10n.t('Done selecting')
                    : l10n.t('Delete projects'),
                visualDensity: VisualDensity.compact,
                onPressed: widget.projects.isEmpty
                    ? null
                    : () => setState(() {
                        _selecting = !_selecting;
                        _selected.clear();
                      }),
                icon: Icon(
                  _selecting
                      ? Icons.close_rounded
                      : Icons.delete_outline_rounded,
                  size: 18,
                ),
              ),
              IconButton(
                tooltip: l10n.t('New project'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded, size: 18),
              ),
            ],
          ),
        ),
        if (_selecting && _selected.any(widget.projects.containsKey))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.errorContainer,
                foregroundColor: scheme.onErrorContainer,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_rounded, size: 16),
              label: Text(
                l10n.t('Delete {v0}', {
                  'v0': _selected.where(widget.projects.containsKey).length,
                }),
              ),
            ),
          ),
        for (final entry in widget.projects.entries)
          widget.inset(
            ListTile(
              dense: true,
              visualDensity: rowDensity,
              contentPadding: _sidebarRowPadding,
              minVerticalPadding: widget.compact ? 2.0 : 6.0,
              selected: !_selecting && widget.currentId == entry.key,
              leading: _selecting
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: Transform.scale(
                          scale: 0.85,
                          child: Checkbox(
                            value: _selected.contains(entry.key),
                            onChanged: (_) => _toggle(entry.key),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    )
                  : SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: _ProjectMark(
                          color: widget.colors[entry.key] ?? scheme.primary,
                          icon: widget.icons[entry.key] ?? '',
                        ),
                      ),
                    ),
              title: Text(
                entry.value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: widget.currentId == entry.key
                      ? FontWeight.w700
                      : FontWeight.w500,
                  fontVariations: alloWeightOrNull(
                    widget.currentId == entry.key
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              trailing:
                  (widget.counts[entry.key] ?? 0) == 0 &&
                      !widget.sharedProjects.contains(entry.key)
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.sharedProjects.contains(entry.key))
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.group_outlined,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        if ((widget.counts[entry.key] ?? 0) != 0)
                          Text(
                            '${widget.counts[entry.key]}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
              onTap: () =>
                  _selecting ? _toggle(entry.key) : widget.onOpen(entry.key),
              onLongPress: () => _menu(entry.key),
            ),
          ),
      ],
    );
  }
}

/// A project's mark: its chosen icon, or the colour dot it falls back to.
class _ProjectMark extends StatelessWidget {
  const _ProjectMark({required this.color, required this.icon});

  final Color color;
  final String icon;

  @override
  Widget build(BuildContext context) {
    if (icon.isEmpty) {
      return Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 5),
          ],
        ),
      );
    }
    return Icon(workspaceIcon(icon), size: 18, color: color);
  }
}

/// Creates or edits a project: name, colour and icon, the three fields the server
/// lets a project carry.
class _ProjectEditor extends StatefulWidget {
  const _ProjectEditor({
    required this.name,
    required this.color,
    required this.icon,
    required this.palette,
    required this.editing,
  });

  final String name;
  final String color;
  final String icon;
  final List<String> palette;
  final bool editing;

  @override
  State<_ProjectEditor> createState() => _ProjectEditorState();
}

class _ProjectEditorState extends State<_ProjectEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  late String _color = widget.color;
  late String _icon = widget.icon;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(<String, Object?>{
      'name': name,
      'color': _color,
      'icon': _icon.isEmpty ? null : _icon,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final icons = workspaceIconNames;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.editing ? l10n.t('Edit project') : l10n.t('New project'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontVariations: alloWeightOrNull(FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              autofocus: !widget.editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.t('Name')),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            Text(l10n.t('Colour'), style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final hex in widget.palette)
                  InkWell(
                    onTap: () => setState(() => _color = hex),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: parseHexColor(hex) ?? scheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: _color == hex
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(l10n.t('Icon'), style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                InkWell(
                  onTap: () => setState(() => _icon = ''),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _icon.isEmpty
                            ? scheme.primary
                            : scheme.cardBorder,
                        width: _icon.isEmpty ? 2 : 1,
                      ),
                    ),
                    child: Icon(
                      Icons.circle,
                      size: 10,
                      color: parseHexColor(_color) ?? scheme.primary,
                    ),
                  ),
                ),
                for (final name in icons)
                  InkWell(
                    onTap: () => setState(() => _icon = name),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _icon == name
                              ? scheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        workspaceIcon(name),
                        size: 18,
                        color: _icon == name
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.t('Cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    child: Text(
                      widget.editing ? l10n.t('Save') : l10n.t('Create'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
