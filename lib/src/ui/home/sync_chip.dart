import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/db.dart' show RejectedChange;
import '../../i18n/catalog.dart' as l10n;

/// What the sync icon and its sheet say about the replica right now.
class SyncStatus {
  const SyncStatus(this.label, this.icon, this.color, {this.badge = 0});

  final String label;
  final IconData icon;

  /// Null means the icon keeps the app bar's own colour (the all-clear case).
  final Color? color;

  /// A count shown on the icon: changes waiting or rejected.
  final int badge;

  static SyncStatus of(AppState state, ColorScheme scheme) {
    if (state.e2eeLocked.value) {
      return SyncStatus(
        l10n.t('Locked'),
        Icons.lock_outline_rounded,
        scheme.error,
      );
    }
    if (state.syncError != null) {
      return SyncStatus(
        state.pending > 0
            ? l10n.t('Offline · {v0} waiting', {'v0': state.pending})
            : l10n.t('Offline'),
        Icons.cloud_off_rounded,
        scheme.error,
        badge: state.pending,
      );
    }
    if (state.rejectedCount > 0) {
      return SyncStatus(
        l10n.t('{v0} rejected', {'v0': state.rejectedCount}),
        Icons.sync_problem_rounded,
        scheme.error,
        badge: state.rejectedCount,
      );
    }
    if (state.pending > 0) {
      return SyncStatus(
        '${state.pending} waiting',
        Icons.cloud_upload_outlined,
        scheme.tertiary,
        badge: state.pending,
      );
    }
    if (state.lastSync == null) {
      return SyncStatus(
        l10n.t('Syncing…'),
        Icons.sync_rounded,
        scheme.onSurfaceVariant,
      );
    }
    return SyncStatus(
      l10n.t('Synced {v0}', {'v0': relativeAgo(state.lastSync!)}),
      Icons.cloud_done_outlined,
      null,
    );
  }
}

/// "just now", "5 min ago", "3 h ago", "2 d ago".
String relativeAgo(DateTime when) {
  final delta = DateTime.now().difference(when);
  if (delta.inSeconds < 45) return l10n.t('just now');
  if (delta.inMinutes < 60)
    return l10n.t('{v0} min ago', {'v0': delta.inMinutes});
  if (delta.inHours < 24) return l10n.t('{v0} h ago', {'v0': delta.inHours});
  return l10n.t('{v0} d ago', {'v0': delta.inDays});
}

/// One app-bar icon for everything sync: it shows the state (spinner, offline,
/// rejected, waiting, all clear) and opens the sync sheet. It replaces the
/// status pill and the refresh button, which together squeezed the title.
class HomeSyncButton extends StatelessWidget {
  const HomeSyncButton({
    super.key,
    required this.state,
    required this.onTap,
    this.syncing = false,
  });

  final AppState state;
  final VoidCallback onTap;

  /// The person started a sync (button or pull to refresh) and it is running.
  final bool syncing;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final status = SyncStatus.of(state, scheme);
        // Only a sync the person asked for spins. The timer's quiet checks for
        // new changes must not make the icon look like it is retrying.
        final busy = syncing;
        return SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            tooltip: l10n.t('Sync · {v0}', {'v0': status.label}),
            onPressed: onTap,
            icon: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Badge(
                    isLabelVisible: status.badge > 0,
                    backgroundColor: status.color,
                    label: Text('${status.badge}'),
                    child: Icon(status.icon, color: status.color),
                  ),
          ),
        );
      },
    );
  }
}

/// The sync sheet: status, what is waiting, what the server refused (with a way
/// to ignore it) and a Sync now button.
Future<void> showSyncSheet(
  BuildContext context, {
  required AppState state,
  required Future<void> Function() onSyncNow,

  /// Opens the item a refused change belongs to so it can be corrected.
  required Future<void> Function(RejectedChange change) onFix,
  bool syncing = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final status = SyncStatus.of(state, scheme);
          final busy = syncing;
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(
                children: [
                  Icon(
                    status.icon,
                    color: status.color ?? scheme.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      status.label,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.cloud_queue_rounded),
                title: Text(l10n.t('Waiting to upload')),
                trailing: Text('${state.pending}'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_rounded),
                title: Text(l10n.t('Last sync')),
                trailing: Text(
                  state.lastSync == null
                      ? l10n.t('Never')
                      : relativeAgo(state.lastSync!),
                ),
              ),
              if (state.rejectedCount > 0)
                _RejectedList(
                  state: state,
                  onFix: (change) {
                    Navigator.of(sheetContext).pop();
                    unawaited(onFix(change));
                  },
                ),
              if (state.quarantineCount > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(l10n.t('Quarantined ops')),
                  subtitle: Text(
                    l10n.t('Kept locally for diagnosis; never uploaded.'),
                  ),
                  trailing: Text('${state.quarantineCount}'),
                ),
              if (state.syncError != null) ...[
                const SizedBox(height: 8),
                Text(state.syncError!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        Navigator.of(sheetContext).pop();
                        unawaited(onSyncNow());
                      },
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded),
                label: Text(busy ? l10n.t('Syncing…') : l10n.t('Sync now')),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The refused changes, one row per item, each with a Fix button that opens it.
class _RejectedList extends StatefulWidget {
  const _RejectedList({required this.state, required this.onFix});

  final AppState state;
  final void Function(RejectedChange change) onFix;

  @override
  State<_RejectedList> createState() => _RejectedListState();
}

class _RejectedListState extends State<_RejectedList> {
  late Future<List<RejectedChange>> _future = widget.state.rejectedChanges();
  int _count = 0;

  static String _kind(String entity) => switch (entity) {
    'task' => l10n.t('Task'),
    'project' => l10n.t('Project'),
    'note' => l10n.t('Note'),
    'label' => l10n.t('Label'),
    _ => entity,
  };

  /// Whether Fix can open this kind of item.
  static bool _openable(String entity) =>
      entity == 'task' || entity == 'project' || entity == 'note';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_count != widget.state.rejectedCount) {
      _count = widget.state.rejectedCount;
      _future = widget.state.rejectedChanges();
    }
    return FutureBuilder<List<RejectedChange>>(
      future: _future,
      builder: (context, snapshot) {
        final changes = snapshot.data ?? const <RejectedChange>[];
        // One row per item; its refused fields are listed together.
        final groups = <String, List<RejectedChange>>{};
        for (final change in changes) {
          groups
              .putIfAbsent('${change.entity}/${change.entityId}', () => [])
              .add(change);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.report_gmailerrorred_rounded,
                    color: scheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'The server refused '
                      '${widget.state.rejectedCount == 1 ? 'a change' : l10n.t('{v0} changes', {'v0': widget.state.rejectedCount})}. '
                      'Open the item, correct it, and it will sync again.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const Padding(
                padding: EdgeInsets.all(12),
                child: LinearProgressIndicator(),
              ),
            for (final group in groups.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                isThreeLine: true,
                title: Text(
                  group.first.title ??
                      l10n.t('{v0} (no longer here)', {
                        'v0': _kind(group.first.entity),
                      }),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    for (final change in group)
                      '${change.field}: ${change.reason}',
                  ].join('\n'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.error),
                ),
                trailing: FilledButton.tonal(
                  onPressed: () => widget.onFix(group.first),
                  child: Text(
                    group.first.title != null && _openable(group.first.entity)
                        ? l10n.t('Fix')
                        : l10n.t('Clear'),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => unawaited(widget.state.dismissRejected()),
                child: Text(l10n.t('Clear all warnings')),
              ),
            ),
          ],
        );
      },
    );
  }
}
