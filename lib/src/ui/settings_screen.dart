import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../app_state.dart';
import '../auth/mfa_service.dart';
import '../data/repo.dart';
import '../i18n/catalog.dart' as l10n;
import '../reminders/debug_log.dart';
import '../reminders/service.dart';
import '../security/app_lock.dart';
import '../system_bridge.dart';
import '../widget/widget_settings.dart';
import 'admin_view.dart';
import 'connect_screen.dart';
import 'encryption_settings.dart';
import 'export_screen.dart';
import 'font_variations.dart';
import 'format.dart';
import 'notes_screen.dart' show loadNewNoteMode, newNoteModeKey, newNoteModes;
import 'reauth.dart';
import 'settings/local_backup_card.dart';
import 'settings_rows.dart';
import 'sign_out_dialog.dart';
import 'theme.dart';
import 'trash_screen.dart';
import 'widgets.dart';

/// The account's settings: the synced preferences that follow the person to every
/// device, plus who they are signed in as and how.
///
/// Preferences live in the operation log under `user_prefs`/`me`, so changing one
/// here works offline and reaches the other devices on the next exchange. The
/// value `system` means "follow the device", which is what an unset field does.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, Object?> _prefs = const {};
  bool _loading = true;
  String _newNoteMode = 'daily';

  Repo? get _repo => widget.state.repo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await _repo?.userPrefs() ?? const <String, Object?>{};
    final noteMode = _repo == null ? 'daily' : await loadNewNoteMode(_repo!);
    if (!mounted) return;
    setState(() {
      _newNoteMode = noteMode;
      _prefs = prefs;
      _loading = false;
    });
  }

  String _value(String field, String fallback) {
    final value = _prefs[field]?.toString() ?? '';
    return value.isEmpty ? fallback : value;
  }

  Future<void> _set(String field, Object? value) async {
    await _repo?.setUserPref(field, value);
    if (mounted) setState(() => _prefs = {..._prefs, field: value});
  }

  Future<void> _openSignIn() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ConnectScreen(state: widget.state)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = widget.state.account;
    final server = widget.state.server;

    final isAdmin = const {
      'owner',
      'admin',
    }.contains(widget.state.account?.userRole);
    final client = widget.state.client;

    return DefaultTabController(
      length: isAdmin ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          // Bigger than the tab labels below it, which it read as smaller than.
          title: Text(
            l10n.t('Settings'),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontVariations: alloWeightOrNull(FontWeight.w700),
            ),
          ),
          bottom: isAdmin
              ? TabBar(
                  tabs: [
                    Tab(text: l10n.t('You')),
                    Tab(text: l10n.t('Server')),
                  ],
                )
              : null,
        ),
        body: TabBarView(
          children: [
            _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      if (widget.state.isLocalOnly)
                        _Section(
                          title: l10n.t('Offline account'),
                          children: [
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              leading: const Icon(
                                Icons.cloud_off_rounded,
                                size: 20,
                              ),
                              title: Text(l10n.t('This device only')),
                              subtitle: Text(
                                l10n.t(
                                  'No server, no account, no sync. Everything stays in the local replica.',
                                ),
                              ),
                            ),
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              leading: const Icon(
                                Icons.login_rounded,
                                size: 20,
                              ),
                              title: Text(l10n.t('Sign in to sync')),
                              subtitle: Text(
                                l10n.t(
                                  'Connect a server and choose whether to merge or replace local data.',
                                ),
                              ),
                              onTap: () => _openSignIn(),
                            ),
                          ],
                        )
                      else
                        _Section(
                          title: l10n.t('Account'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                16,
                                16,
                                12,
                              ),
                              child: Row(
                                children: [
                                  AccountAvatar(state: widget.state, size: 44),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          account?.displayName ?? '',
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        Text(
                                          account?.userEmail ?? '',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SettingsRow(
                              label: l10n.t('Email'),
                              value: account?.userEmail ?? '',
                            ),
                            SettingsRow(
                              label: l10n.t('Role'),
                              value: account?.userRole ?? '',
                            ),
                            SettingsRow(
                              label: l10n.t('Signed in with'),
                              value: account?.method.name == 'token'
                                  ? l10n.t('API token')
                                  : l10n.t('Password (session)'),
                            ),
                            SettingsRow(
                              label: l10n.t('Server'),
                              value: Uri.parse(account?.serverUrl ?? '').host,
                            ),
                            SettingsRow(
                              label: l10n.t('Server version'),
                              value: server?.version ?? '',
                            ),
                          ],
                        ),
                      if (!widget.state.isLocalOnly)
                        _Section(
                          title: l10n.t('Two-factor authentication'),
                          children: [_TwoFactorCard(state: widget.state)],
                        ),
                      _Section(
                        title: l10n.t('Dates and times'),
                        children: [
                          SettingsChoiceRow(
                            label: l10n.t('Week starts on'),
                            value: _value('week_start', 'system'),
                            options: {
                              'system': l10n.t('Device'),
                              'mon': l10n.t('Monday'),
                              'sun': l10n.t('Sunday'),
                              'sat': l10n.t('Saturday'),
                            },
                            onChanged: (value) => _set('week_start', value),
                          ),
                          SettingsChoiceRow(
                            label: l10n.t('Date format'),
                            value: _value('date_format', 'system'),
                            options: {
                              'system': l10n.t('Device'),
                              'day-month': l10n.t('Day first'),
                              'month-day': l10n.t('Month first'),
                              'iso': 'ISO (2026-11-18)',
                            },
                            onChanged: (value) => _set('date_format', value),
                          ),
                          SettingsChoiceRow(
                            label: l10n.t('Time format'),
                            value: _value('time_format', 'system'),
                            options: {
                              'system': l10n.t('Device'),
                              '12h': l10n.t('12-hour'),
                              '24h': l10n.t('24-hour'),
                            },
                            onChanged: (value) => _set('time_format', value),
                          ),
                        ],
                      ),
                      _Section(
                        title: l10n.t('Lists'),
                        children: [
                          SettingsChoiceRow(
                            label: l10n.t('Row layout'),
                            value: _value('row_layout', 'line'),
                            options: {
                              'line': l10n.t('One line'),
                              'detailed': l10n.t('Detailed'),
                            },
                            onChanged: (value) => _set('row_layout', value),
                          ),
                          if (_repo != null)
                            SettingsChoiceRow(
                              label: l10n.t('New note button'),
                              value: _newNoteMode,
                              options: newNoteModes,
                              onChanged: (value) async {
                                await _repo!.db.setMeta(newNoteModeKey, value);
                                if (mounted) {
                                  setState(() => _newNoteMode = value);
                                }
                              },
                            ),
                          SwitchListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            title: Text(
                              l10n.t('Complete subtasks with parent'),
                            ),
                            subtitle: Text(
                              l10n.t(
                                'Off keeps open subtasks in the completed task instead of ticking them',
                              ),
                            ),
                            value:
                                _prefs['complete_subtasks']?.toString() !=
                                'keep',
                            onChanged: (value) => _set(
                              'complete_subtasks',
                              value ? 'complete' : 'keep',
                            ),
                          ),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            leading: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                            ),
                            title: Text(
                              l10n.t('Trash'),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontSize: 13),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    TrashScreen(state: widget.state),
                              ),
                            ),
                          ),
                        ],
                      ),
                      _Section(
                        title: l10n.t('This device'),
                        children: [
                          SettingsRow(
                            label: l10n.t('Sync'),
                            value: widget.state.isLocalOnly
                                ? l10n.t('Offline only')
                                : (widget.state.syncError ??
                                      l10n.t('Connected')),
                          ),
                          SettingsRow(
                            label: l10n.t('Waiting to send'),
                            value: widget.state.isLocalOnly
                                ? l10n.t('Not syncing')
                                : (widget.state.pending == 0
                                      ? l10n.t('Nothing')
                                      : '${widget.state.pending} change(s)'),
                          ),
                          if (!widget.state.isLocalOnly)
                            SettingsChoiceRow(
                              label: l10n.t('Check for changes'),
                              value: '${widget.state.syncIntervalSeconds}',
                              options: {
                                '30': l10n.t('Every 30 seconds'),
                                '60': l10n.t('Every minute'),
                                '300': l10n.t('Every 5 minutes'),
                                '900': l10n.t('Every 15 minutes'),
                              },
                              onChanged: (value) => unawaited(
                                widget.state.setSyncInterval(
                                  int.tryParse(value) ?? 30,
                                ),
                              ),
                            ),
                          if (!widget.state.isLocalOnly) ...[
                            SettingsRow(
                              label: l10n.t('Rejected changes'),
                              value: widget.state.rejectedCount == 0
                                  ? l10n.t('None')
                                  : '${widget.state.rejectedCount}: ${widget.state.rejectionReason}',
                            ),
                            SettingsRow(
                              label: l10n.t('Quarantined ops'),
                              value: widget.state.quarantineCount == 0
                                  ? l10n.t('None')
                                  : '${widget.state.quarantineCount}',
                            ),
                          ],
                        ],
                      ),
                      _Section(
                        title: l10n.t('App lock'),
                        children: [_AppLockCard(state: widget.state)],
                      ),
                      _Section(
                        title: l10n.t('End-to-end encryption'),
                        children: widget.state.isLocalOnly
                            ? [
                                Opacity(
                                  opacity: 0.45,
                                  child: IgnorePointer(
                                    child: EncryptionSettingsCard(
                                      state: widget.state,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: Text(
                                    l10n.t(
                                      'Sign in to use end-to-end encryption. App lock remains available.',
                                    ),
                                  ),
                                ),
                              ]
                            : [EncryptionSettingsCard(state: widget.state)],
                      ),
                      _Section(
                        title: l10n.t('Notifications'),
                        children: [_NotificationsCard(state: widget.state)],
                      ),
                      _Section(
                        title: l10n.t('Home screen widget'),
                        children: [const _WidgetCard()],
                      ),
                      _Section(
                        title: l10n.t('Your data'),
                        children: [
                          LocalBackupCard(state: widget.state),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            leading: const Icon(
                              Icons.download_rounded,
                              size: 20,
                            ),
                            title: Text(
                              l10n.t('Export your account'),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontSize: 13),
                            ),
                            subtitle: Text(
                              l10n.t(
                                'ZIP with attachments, or a JSON document',
                              ),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ExportScreen(state: widget.state),
                              ),
                            ),
                          ),
                        ],
                      ),
                      _Section(
                        title: l10n.t('Appearance'),
                        children: [
                          LanguageRow(state: widget.state),
                          SettingsChoiceRow(
                            label: l10n.t('Theme'),
                            value: widget.state.themeChoice,
                            options: {
                              'system': l10n.t('System'),
                              'light': l10n.t('Light'),
                              'dark': l10n.t('Dark'),
                            },
                            onChanged: (value) =>
                                widget.state.setThemeChoice(value),
                          ),
                          SettingsChoiceRow(
                            label: l10n.t('Dark style'),
                            value: widget.state.darkStyle,
                            options: {
                              'dark': l10n.t('Dark grey'),
                              'amoled': l10n.t('AMOLED black'),
                            },
                            onChanged: (value) =>
                                widget.state.setDarkStyle(value),
                          ),
                          _AccentRow(state: widget.state),
                          SettingsChoiceRow(
                            label: l10n.t('Density'),
                            value: widget.state.density,
                            options: {
                              'comfortable': l10n.t('Comfortable'),
                              'compact': l10n.t('Compact'),
                            },
                            onChanged: (value) =>
                                widget.state.setDensity(value),
                          ),
                          _AppTextScaleRow(state: widget.state),
                          SettingsChoiceRow(
                            label: l10n.t('Task row'),
                            value: widget.state.rowDetails,
                            options: {
                              'all': l10n.t('Everything'),
                              'dates': l10n.t('Dates and priority only'),
                              'minimal': l10n.t('Title only'),
                            },
                            onChanged: (value) =>
                                widget.state.setRowDetails(value),
                          ),
                          AnimatedBuilder(
                            animation: widget.state,
                            builder: (context, _) => SwitchListTile(
                              dense: true,
                              title: Text(l10n.t('Weekly progress card')),
                              subtitle: Text(
                                l10n.t(
                                  'Show “tasks done this week” on Today; Stats stays in the sidebar',
                                ),
                              ),
                              value: widget.state.showWeekStats,
                              onChanged: widget.state.setShowWeekStats,
                            ),
                          ),
                          AnimatedBuilder(
                            animation: widget.state,
                            builder: (context, _) => SwitchListTile(
                              dense: true,
                              title: Text(l10n.t('Daily note card')),
                              subtitle: Text(
                                l10n.t(
                                  'Show the note for the day on Today and Calendar; notes stay in the sidebar',
                                ),
                              ),
                              value: widget.state.showDailyNoteCard,
                              onChanged: widget.state.setShowDailyNoteCard,
                            ),
                          ),
                        ],
                      ),
                      _Section(
                        title: l10n.t('Font settings'),
                        children: [
                          SettingsChoiceRow(
                            label: l10n.t('Font'),
                            value: widget.state.useAllo ? 'allo' : 'system',
                            options: {
                              'system': l10n.t('System'),
                              'allo': 'Allo',
                            },
                            onChanged: (value) =>
                                widget.state.setUseAllo(value == 'allo'),
                          ),
                          // The three sliders only mean something for Allo: its
                          // variable font is the only bundled face with axes.
                          if (widget.state.useAllo) ...[
                            const _FontPreview(),
                            _FontSlider(
                              state: widget.state,
                              label: l10n.t('Weight'),
                              value: widget.state.font.weight.toDouble(),
                              min: 100,
                              max: 900,
                              divisions: 16,
                              low: l10n.t('Thin'),
                              high: l10n.t('Black'),
                              onChanged: (v) =>
                                  widget.state.setFontWeight(v.round()),
                            ),
                            _FontSlider(
                              state: widget.state,
                              label: l10n.t('Roundness'),
                              value: widget.state.font.roundness.toDouble(),
                              min: 0,
                              max: 100,
                              divisions: 10,
                              low: l10n.t('Sharp'),
                              high: l10n.t('Round'),
                              hint: l10n.t(
                                'Rounds the corners of capitals, a and digits. At body sizes that is about a pixel, so watch the sample above rather than the screen.',
                              ),
                              onChanged: (v) =>
                                  widget.state.setFontRoundness(v.round()),
                            ),
                            _FontSlider(
                              state: widget.state,
                              label: l10n.t('Optical size'),
                              value: widget.state.font.optical.toDouble(),
                              min: 9,
                              max: 32,
                              divisions: 23,
                              low: l10n.t('Small'),
                              high: l10n.t('Display'),
                              onChanged: (v) =>
                                  widget.state.setFontOptical(v.round()),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.t(
                          'Appearance is stored on this device. Preferences marked as synced follow your account and reach your other devices on the next sync.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _Section(
                        title: l10n.t('About'),
                        children: [const _AboutCard()],
                      ),
                      const SizedBox(height: 24),
                      if (!widget.state.isLocalOnly) ...[
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                          ),
                          leading: const Icon(
                            Icons.cloud_off_rounded,
                            size: 20,
                          ),
                          title: Text(l10n.t('Use without an account')),
                          subtitle: Text(
                            l10n.t(
                              'Keep this device’s data and stop syncing. The server copy is not changed.',
                            ),
                          ),
                          onTap: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text(l10n.t('Use the app offline?')),
                                content: Text(
                                  l10n.t(
                                    'The current tasks stay on this device. Sync, sharing and encryption stop until you sign in again.',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: Text(l10n.t('Cancel')),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: Text(l10n.t('Use offline')),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await widget.state.detachToLocal();
                              if (context.mounted) setState(() {});
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            if (!await confirmSignOut(context, widget.state))
                              return;
                            await widget.state.signOut();
                            if (context.mounted) Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: Text(l10n.t('Sign out')),
                        ),
                      ],
                    ],
                  ),
            if (isAdmin)
              client == null
                  ? Center(child: Text(l10n.t('Not signed in.')))
                  : AdminView(state: widget.state),
          ],
        ),
      ),
    );
  }
}

/// App text size: a device choice, independent of the widget's own text size.
class _AppTextScaleRow extends StatelessWidget {
  const _AppTextScaleRow({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.t('Text size'), style: style)),
                Text(
                  '${(state.textScale * 100).round()}%',
                  style: style?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    fontVariations: alloWeightOrNull(FontWeight.w600),
                  ),
                ),
              ],
            ),
            Slider(
              value: state.textScale,
              min: 0.8,
              max: 1.4,
              divisions: 12,
              label: '${(state.textScale * 100).round()}%',
              onChanged: state.setTextScale,
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
                fontVariations: alloWeightOrNull(FontWeight.w800),
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: theme.colorScheme.softShadow,
            ),
            child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who this app is, with the logo and the build actually installed.
class _AboutCard extends StatelessWidget {
  const _AboutCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );

    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        final version = info == null
            ? '…'
            : '${info.version} (${info.buildNumber})';
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BrandMark(size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Odot',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontVariations: alloWeightOrNull(FontWeight.w700),
                          ),
                        ),
                        Text(
                          l10n.t('A client for OpenTodo servers'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              row(l10n.t('Version'), version),
              row(l10n.t('Package'), info?.packageName ?? 'com.dw.otda'),
              const Divider(height: 20),
              InkWell(
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Odot',
                  applicationVersion: info == null
                      ? null
                      : '${info.version} (${info.buildNumber})',
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.t('Open source licences'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                          ),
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
            ],
          ),
        );
      },
    );
  }
}

/// Reminders, made visible: whether they may fire, whether they are armed, and ways
/// to prove it from a plain notification up to a real task that fires while the
/// phone is locked.
class _NotificationsCard extends StatefulWidget {
  const _NotificationsCard({required this.state});

  final AppState state;

  @override
  State<_NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends State<_NotificationsCard>
    with WidgetsBindingObserver {
  bool? _allowed;
  bool? _exact;
  bool? _battery;
  bool? _vibration;
  bool? _sound;
  bool _reminderSound = true;
  bool _enabled = true;
  bool _alarmClock = true;
  String _time = '09:00';
  String _maker = '';
  int _armed = 0;
  bool _showArmed = false;
  Set<int> _priorities = {0, 1, 2, 3, 4};
  bool _showDiagnostics = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from a system settings screen: show what changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh(rearm: true);
  }

  Future<void> _refresh({bool rearm = false}) async {
    final service = ReminderService.instance;
    if (rearm) await widget.state.afterDataChanged();
    final allowed = await service.notificationsEnabled();
    final exact = await service.exactAlarmsAllowed();
    final armed = await service.armedCount();
    final battery = await SystemBridge.ignoringBatteryOptimizations();
    final enabled = await service.remindersEnabled();
    final alarmClock = await service.alarmClockMode();
    final time = await service.reminderTime();
    final priorities = await service.reminderPriorities();
    final maker = await SystemBridge.manufacturer();
    final sound = ReminderService.soundEnabled(
      await widget.state.repo?.userPrefs() ?? const {},
    );
    final channel = await service.reminderChannel(sound: sound);
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _exact = exact;
      _battery = battery;
      _vibration = channel?.enableVibration;
      _sound = channel?.playSound;
      _reminderSound = sound;
      _enabled = enabled;
      _alarmClock = alarmClock;
      _time = time;
      _maker = maker;
      _armed = armed;
      _priorities = priorities;
    });
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
      );
  }

  Future<void> _allow() async {
    final granted = await ReminderService.instance.requestPermission();
    if (!granted) {
      // Refused (or refused before): Android will not show the dialog again, so the
      // only way left is the system settings page.
      _say(
        l10n.t(
          'Turn on notifications for Odot in the screen that just opened.',
        ),
      );
      await SystemBridge.openNotificationSettings();
    }
    await _refresh(rearm: true);
  }

  Future<void> _pickPriorities() async {
    final chosen = await showDialog<Set<int>>(
      context: context,
      builder: (context) {
        final selected = {..._priorities};
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(l10n.t('Remind for priorities')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final priority in [1, 2, 3, 4, 0])
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: selected.contains(priority),
                    title: Text(_priorityName(priority)),
                    onChanged: (value) => setDialogState(() {
                      if (value == true) {
                        selected.add(priority);
                      } else {
                        selected.remove(priority);
                      }
                    }),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.t('Cancel')),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(selected),
                child: Text(l10n.t('Save')),
              ),
            ],
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    await ReminderService.instance.setReminderPriorities(chosen);
    await _refresh(rearm: true);
  }

  static String _priorityName(int priority) => switch (priority) {
    1 => l10n.t('Highest'),
    2 => l10n.t('High'),
    3 => l10n.t('Medium'),
    4 => l10n.t('Low'),
    _ => l10n.t('No priority'),
  };

  Future<void> _pickTime() async {
    final parts = _time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
      ),
    );
    if (picked == null) return;
    final value =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await ReminderService.instance.setReminderTime(value);
    await widget.state.afterDataChanged();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final service = ReminderService.instance;

    // SettingsAction insets 8px; the switch rows above use 16px. Pad the actions
    // by 8 more so every row in this card lines up with the other cards.
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: child,
    );

    Widget status(
      IconData icon,
      String label,
      String value, {
      bool good = true,
      VoidCallback? onTap,
    }) => inset(
      SettingsAction(
        icon: icon,
        title: label,
        subtitle: value,
        subtitleColor: good ? null : scheme.error,
        onTap: onTap,
      ),
    );

    Widget action(
      IconData icon,
      String title,
      String subtitle,
      Future<void> Function() run,
    ) => inset(
      SettingsAction(icon: icon, title: title, subtitle: subtitle, onTap: run),
    );

    const divider = Divider(height: 1, indent: 16, endIndent: 16);
    final repo = widget.state.repo;
    final next = service.lastPlan.toList();
    final xiaomiFamily =
        _maker.contains('xiaomi') ||
        _maker.contains('redmi') ||
        _maker.contains('poco');
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';

    return Column(
      children: [
        SwitchListTile(
          dense: true,
          value: _enabled,
          title: Text(l10n.t('Remind me about tasks'), style: style),
          subtitle: Text(l10n.t('A notification at each task\'s time')),
          onChanged: (value) async {
            setState(() => _enabled = value);
            await service.setRemindersEnabled(value);
            await widget.state.afterDataChanged();
            await _refresh();
          },
        ),
        divider,
        SwitchListTile(
          dense: true,
          value: _alarmClock,
          title: Text(
            l10n.t('Extra reliable (alarm-clock mode)'),
            style: style,
          ),
          subtitle: Text(
            l10n.t(
              'Fires on time even when the phone is strict about battery. Shows a small alarm icon',
            ),
          ),
          onChanged: (value) async {
            setState(() => _alarmClock = value);
            await service.setAlarmClockMode(value);
            await widget.state.afterDataChanged();
            await _refresh();
          },
        ),
        divider,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.t('SYSTEM ACCESS'),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
                fontVariations: alloWeightOrNull(FontWeight.w700),
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        status(
          Icons.notifications_outlined,
          l10n.t('Notifications'),
          _allowed == null
              ? '…'
              : (_allowed!
                    ? l10n.t('Allowed')
                    : l10n.t('Blocked — tap to allow')),
          good: _allowed ?? true,
          onTap: _allowed == true
              ? SystemBridge.openNotificationSettings
              : _allow,
        ),
        divider,
        status(
          Icons.alarm_outlined,
          l10n.t('Exact alarms'),
          _exact == null
              ? '…'
              : (_exact!
                    ? l10n.t('Allowed')
                    : l10n.t('Off, reminders may be late')),
          good: _exact ?? true,
          onTap: _exact == true ? null : SystemBridge.openExactAlarmSettings,
        ),
        divider,
        status(
          Icons.battery_saver_outlined,
          l10n.t('Battery'),
          _battery == null
              ? '…'
              : (_battery!
                    ? l10n.t('Unrestricted')
                    : l10n.t('Optimised, may delay reminders')),
          good: _battery ?? true,
          onTap: SystemBridge.openBatterySettings,
        ),
        if (xiaomiFamily) ...[
          divider,
          status(
            Icons.restart_alt_rounded,
            l10n.t('Autostart (Xiaomi)'),
            l10n.t('Turn on for Odot'),
            onTap: SystemBridge.openAutostart,
          ),
        ],
        divider,
        status(
          Icons.volume_up_outlined,
          l10n.t('Sound and pop-up'),
          !_reminderSound
              ? l10n.t('Quiet reminders · sound off in OpenTodo')
              : _sound == null
              ? l10n.t('Reminders channel')
              : (_sound!
                    ? l10n.t('Reminders channel')
                    : l10n.t('Off in Android settings')),
          onTap: () => SystemBridge.openChannelSettings(
            ReminderService.channelFor(_reminderSound),
          ),
        ),
        divider,
        status(
          Icons.vibration_rounded,
          l10n.t('Vibration'),
          _vibration == null
              ? '…'
              : (_vibration!
                    ? l10n.t('On')
                    : l10n.t('Off in Android settings')),
          good: _vibration ?? true,
          onTap: () => SystemBridge.openChannelSettings(
            ReminderService.channelFor(_reminderSound),
          ),
        ),
        divider,
        status(
          Icons.schedule_rounded,
          l10n.t('Time for tasks without one'),
          _time,
          onTap: _pickTime,
        ),
        divider,
        status(
          Icons.flag_outlined,
          l10n.t('Remind for priorities'),
          _priorities.length >= 5
              ? l10n.t('All priorities')
              : _priorities.isEmpty
              ? l10n.t('None')
              : ([
                  for (final p in _priorities.toList()..sort())
                    _priorityName(p),
                ]).join(', '),
          onTap: _pickPriorities,
        ),
        divider,
        status(
          Icons.notifications_active_outlined,
          l10n.t('Armed reminders'),
          _showArmed
              ? l10n.t('{v0} · tap to hide', {'v0': _armed})
              : l10n.t('{v0} · tap to show', {'v0': _armed}),
          onTap: () => setState(() => _showArmed = !_showArmed),
        ),
        if (_showArmed && next.isNotEmpty) ...[
          divider,
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.t('NEXT REMINDERS'),
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  fontVariations: alloWeightOrNull(FontWeight.w700),
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          for (final reminder in next)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reminder.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style?.copyWith(
                            fontWeight: FontWeight.w500,
                            fontVariations: alloWeightOrNull(FontWeight.w500),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${friendlyDate(reminder.day, today)} · '
                          '${reminder.at.hour.toString().padLeft(2, '0')}:'
                          '${reminder.at.minute.toString().padLeft(2, '0')}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (service.timeZoneFallback) ...[
          divider,
          status(
            Icons.public_off_rounded,
            l10n.t('Time zone unknown'),
            l10n.t(
              'Reminders may fire hours off until the device time zone is available.',
            ),
            good: false,
          ),
        ],
        if (service.lastError != null) ...[
          divider,
          status(
            Icons.error_outline_rounded,
            l10n.t('Last error'),
            service.lastError!,
            good: false,
          ),
        ],
        if (widget.state.widgetError != null) ...[
          divider,
          status(
            Icons.widgets_outlined,
            l10n.t('Widget error'),
            widget.state.widgetError!,
            good: false,
          ),
        ],
        divider,
        inset(
          SettingsAction(
            icon: Icons.science_outlined,
            title: l10n.t('Tests & diagnostics'),
            subtitle: l10n.t('Notification, alarm and log checks'),
            trailing: AnimatedRotation(
              turns: _showDiagnostics ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
            onTap: () => setState(() => _showDiagnostics = !_showDiagnostics),
          ),
        ),
        if (_showDiagnostics) ...[
          divider,
          action(
            Icons.notification_add_outlined,
            l10n.t('Show a test notification now'),
            l10n.t('Proves the permission and the sound'),
            () async {
              _say(await service.sendTestNow(sound: _reminderSound));
              await _refresh();
            },
          ),
          action(
            Icons.alarm_outlined,
            l10n.t('Test in 1 minute'),
            l10n.t(
              'Goes through the alarm clock. Lock the phone and swipe the app away',
            ),
            () async {
              _say(
                await service.scheduleTest(
                  const Duration(minutes: 1),
                  sound: _reminderSound,
                ),
              );
              await _refresh();
            },
          ),
          action(
            Icons.copy_all_outlined,
            l10n.t('Copy debug log'),
            l10n.t(
              'Permissions, what is armed, and recent events. Paste it to share',
            ),
            () async {
              var report = await service.debugReport();
              // The project rows are the evidence for "the same project twice":
              // one row rendered twice looks different from two ids.
              if (repo != null) {
                report = '$report\n${await repo.debugProjectRows()}';
              }
              await Clipboard.setData(ClipboardData(text: report));
              _say(
                l10n.t('Copied {v0} lines to the clipboard.', {
                  'v0': report.split('\n').length,
                }),
              );
            },
          ),
          action(
            Icons.delete_sweep_outlined,
            l10n.t('Clear debug log'),
            l10n.t('Start fresh before a test'),
            () async {
              await DebugLog.clear();
              _say(l10n.t('Log cleared.'));
            },
          ),
          if (repo != null)
            action(
              Icons.task_alt_outlined,
              l10n.t('Test with a real task in 2 minutes'),
              l10n.t(
                'Creates a task, arms it, and lets you try Complete and Snooze',
              ),
              () async {
                _say(await service.createRealTest(repo));
                await widget.state.afterDataChanged();
                await _refresh();
              },
            ),
        ],
      ],
    );
  }
}

/// The home-screen widget's look: text size, spacing, theme, background and what it
/// lists. Kept on this device (the widget is per device), applied to the widget as
/// soon as a value changes.
class _WidgetCard extends StatefulWidget {
  const _WidgetCard();

  @override
  State<_WidgetCard> createState() => _WidgetCardState();
}

class _WidgetCardState extends State<_WidgetCard> {
  WidgetSettings _settings = const WidgetSettings();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetSettings.load().then((value) {
      if (mounted) {
        setState(() {
          _settings = value;
          _loaded = true;
        });
      }
    });
  }

  /// Shows the change now; writes it (and redraws the widget) when [save] is set,
  /// which a slider does only when the finger lifts.
  void _change(WidgetSettings next, {bool save = true}) {
    setState(() => _settings = next);
    if (save) next.save();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final s = _settings;
    const divider = Divider(height: 1, indent: 16, endIndent: 16);

    Widget slider({
      required String label,
      required String value,
      required double current,
      required double min,
      required double max,
      required int divisions,
      required void Function(double, {bool save}) onChange,
    }) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: style)),
              Text(
                value,
                style: style?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  fontVariations: alloWeightOrNull(FontWeight.w600),
                ),
              ),
            ],
          ),
          Slider(
            value: current.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: _loaded ? (v) => onChange(v, save: false) : null,
            onChangeEnd: _loaded ? (v) => onChange(v, save: true) : null,
          ),
        ],
      ),
    );

    Widget toggle(
      String label,
      String subtitle,
      bool value,
      WidgetSettings Function(bool) apply,
    ) => SwitchListTile(
      dense: true,
      value: value,
      title: Text(label, style: style),
      subtitle: Text(subtitle),
      onChanged: _loaded ? (v) => _change(apply(v)) : null,
    );

    return Column(
      children: [
        // What the text size will look like, at the size chosen.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.radio_button_unchecked,
                  size: 22 * (s.textScalePct / 100).clamp(0.9, 1.3).toDouble(),
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Call Sam',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16 * s.textScalePct / 100,
                      fontWeight: FontWeight.w500,
                      fontVariations: alloWeightOrNull(FontWeight.w500),
                    ),
                  ),
                ),
                if (s.showDue)
                  Text(
                    '15:00',
                    style: TextStyle(
                      fontSize: 14 * s.textScalePct / 100,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        slider(
          label: l10n.t('Text size'),
          value: '${s.textScalePct}%',
          current: s.textScalePct.toDouble(),
          min: WidgetSettings.minTextScale.toDouble(),
          max: WidgetSettings.maxTextScale.toDouble(),
          divisions:
              (WidgetSettings.maxTextScale - WidgetSettings.minTextScale) ~/ 5,
          onChange: (v, {bool save = true}) =>
              _change(s.copyWith(textScalePct: v.round()), save: save),
        ),
        divider,
        SettingsChoiceRow(
          label: l10n.t('Row spacing'),
          value: s.density,
          options: {
            'compact': l10n.t('Compact'),
            'standard': l10n.t('Standard'),
            'roomy': l10n.t('Roomy'),
          },
          onChanged: (v) => _change(s.copyWith(density: v)),
        ),
        divider,
        SettingsChoiceRow(
          label: l10n.t('Widget theme'),
          value: s.theme,
          options: {
            'system': l10n.t('Follow the phone'),
            'light': l10n.t('Light'),
            'dark': l10n.t('Dark'),
          },
          onChanged: (v) => _change(s.copyWith(theme: v)),
        ),
        divider,
        slider(
          label: l10n.t('Background opacity'),
          value: '${s.backgroundPct}%',
          current: s.backgroundPct.toDouble(),
          min: WidgetSettings.minBackground.toDouble(),
          max: WidgetSettings.maxBackground.toDouble(),
          divisions:
              (WidgetSettings.maxBackground - WidgetSettings.minBackground) ~/
              5,
          onChange: (v, {bool save = true}) =>
              _change(s.copyWith(backgroundPct: v.round()), save: save),
        ),
        divider,
        toggle(
          l10n.t('Section headings'),
          l10n.t('Overdue, Today, Tomorrow…'),
          s.showSections,
          (v) => s.copyWith(showSections: v),
        ),
        divider,
        toggle(
          l10n.t('Due time and date'),
          l10n.t('At the right of each task'),
          s.showDue,
          (v) => s.copyWith(showDue: v),
        ),
        divider,
        toggle(
          l10n.t('Completed tasks'),
          l10n.t('Keep ticked-off tasks in the list'),
          s.showCompleted,
          (v) => s.copyWith(showCompleted: v),
        ),
        divider,
        ListTile(
          dense: true,
          leading: Icon(Icons.restart_alt, size: 18, color: scheme.primary),
          title: Text(l10n.t('Reset widget look'), style: style),
          onTap: _loaded ? () => _change(const WidgetSettings()) : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            l10n.t(
              'Applies to every Odot widget on this phone. Changes show on the home screen right away.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// The account's encryption, where a person looks for it.
///
/// It states what the server has (a key record or not), whether this device holds
/// the key, and the two things worth doing here: unlock it, or lock it away again.
/// Turning encryption on or off stays on the server, because both re-write every
/// field and the safe place for that is the web sign-in with a fresh confirmation.
/// The accent swatches: the instance default (no choice) plus a short palette.
/// The choice is device-local, so it applies without a sync.
/// The interface language: `system` or one of the languages Odot reuses from
/// OpenTodo. Each is listed in its own language, so the list can be read
/// whatever the app currently says.
///
/// Keep experimental until the owner approves removing the marker.
class LanguageRow extends StatelessWidget {
  const LanguageRow({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    return AnimatedBuilder(
      animation: Listenable.merge([state, l10n.languageVersion]),
      builder: (context, _) {
        final value = state.languageChoice;
        final options = l10n.languageOptions();
        return InkWell(
          onTap: () async {
            final chosen = await showModalBottomSheet<String>(
              context: context,
              showDragHandle: true,
              builder: (context) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in options.entries)
                      ListTile(
                        title: Text(entry.value),
                        trailing: entry.key == value
                            ? Icon(
                                Icons.check_rounded,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(entry.key),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
            if (chosen != null) await state.setLanguage(chosen);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.t('Experimental'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.tertiary,
                          fontWeight: FontWeight.w700,
                          fontVariations: alloWeightOrNull(FontWeight.w700),
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        l10n.t('Language'),
                        style: style,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 6,
                  child: Text(
                    options[value] ?? value,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                      fontVariations: alloWeightOrNull(FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One of Allo's axes: a label, the current value, the slider, and what the two
/// ends mean in words, so "ROND 78" is not the only thing a person has to go on.
class _FontSlider extends StatelessWidget {
  const _FontSlider({
    required this.state,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.low,
    required this.high,
    required this.onChanged,
    this.hint,
  });

  final AppState state;
  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String low;
  final String high;
  final ValueChanged<double> onChanged;

  /// One line under the slider, for an axis whose effect is easy to miss.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final caption = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
                  ),
                ),
                Text(
                  '${value.round()}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                    fontVariations: alloWeightOrNull(FontWeight.w600),
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Slider(
                value: value < min ? min : (value > max ? max : value),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: onChanged,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(low, style: caption),
                  Text(high, style: caption),
                ],
              ),
            ),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  hint!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the three sliders do, shown with the app's own type: a heading, a task
/// row and a line of figures, all built from the live settings so moving a
/// slider redraws this card while the rest of the screen waits for the theme.
class _FontPreview extends StatelessWidget {
  const _FontPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    TextStyle sample(
      double size,
      FontWeight weight, {
      Color? color,
      double spacing = 0,
      bool italic = false,
    }) => TextStyle(
      fontFamily: alloFont,
      fontSize: size,
      height: 1.25,
      letterSpacing: spacing,
      color: color ?? scheme.onSurface,
      fontStyle: italic ? FontStyle.italic : null,
      fontWeight: weight,
      fontVariations: alloVariations(weight.value),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: scheme.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Aa S1',
                  style: sample(30, FontWeight.w700, spacing: -0.8),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Allo 1.2.4',
                    style: sample(
                      11,
                      FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'TODAY Sale 24',
              style: sample(17, FontWeight.w600, spacing: -0.2),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.radio_button_unchecked,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Send the launch note',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sample(14, FontWeight.w400),
                  ),
                ),
                Text(
                  '09:00',
                  style: sample(
                    11,
                    FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              l10n.t('Main · 24 tasks · P1 · 1h 30m'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sample(
                11,
                FontWeight.w400,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '0123456789 — Ég elska þig, ça va? 日本語',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sample(
                11,
                FontWeight.w400,
                color: scheme.onSurfaceVariant,
              ),
            ),
            Text(
              'Italic sample',
              style: sample(
                11,
                FontWeight.w400,
                color: scheme.onSurfaceVariant,
                italic: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentRow extends StatelessWidget {
  const _AccentRow({required this.state});

  final AppState state;

  static Map<String?, String> get _accents => {
    null: l10n.t('Instance'),
    '#5B5BD6': l10n.t('Indigo'),
    '#3E8BE0': l10n.t('Blue'),
    '#14B8A6': l10n.t('Teal'),
    '#22C55E': l10n.t('Green'),
    '#F59E0B': l10n.t('Amber'),
    '#EF4444': l10n.t('Red'),
    '#EC4899': l10n.t('Pink'),
    '#8B5CF6': l10n.t('Violet'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.t('Accent'), style: style),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final entry in _accents.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Tooltip(
                      message: entry.value,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => state.setAccent(entry.key),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: entry.key == null
                                ? theme.colorScheme.field
                                : parseHexColor(entry.key),
                            border: Border.all(
                              color: state.accentHex == entry.key
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.cardBorder,
                              width: state.accentHex == entry.key ? 2 : 1,
                            ),
                          ),
                          child: entry.key == null
                              ? Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                )
                              : state.accentHex == entry.key
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// turning it off. Every mutating route needs a recent password or code, so the
/// card asks for one when the server answers `reauth_required`.
class _AppLockCard extends StatefulWidget {
  const _AppLockCard({required this.state});

  final AppState state;

  @override
  State<_AppLockCard> createState() => _AppLockCardState();
}

class _AppLockCardState extends State<_AppLockCard> {
  bool _busy = false;
  String? _error;

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (value) {
        if (!await AppLock.instance.canAuthenticate()) {
          if (mounted) {
            setState(
              () => _error = l10n.t(
                'Set a screen lock on this device first, then try again.',
              ),
            );
          }
          return;
        }
        final result = await AppLock.instance.authenticate(
          reason: l10n.t('Turn on Odot app lock'),
        );
        if (!result.ok) {
          if (mounted) setState(() => _error = result.error);
          return;
        }
        await widget.state.setAppLockEnabled(true, lock: false);
      } else {
        final result = await AppLock.instance.authenticate(
          reason: l10n.t('Turn off Odot app lock'),
        );
        if (!result.ok) {
          if (mounted) setState(() => _error = result.error);
          return;
        }
        await widget.state.setAppLockEnabled(false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.state.appLockEnabled;
    return AnimatedBuilder(
      animation: Listenable.merge([widget.state, AppLock.instance]),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: Icon(
                enabled
                    ? Icons.phonelink_lock_rounded
                    : Icons.phonelink_lock_outlined,
                color: enabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(
                l10n.t('App lock'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontVariations: alloWeightOrNull(FontWeight.w600),
                ),
              ),
              subtitle: Text(
                enabled
                    ? l10n.t(
                        'On — asks after {v0} away, or on a fresh start.',
                        {
                          'v0': widget.state.appLockDelay.inSeconds == 0
                              ? 'leaving'
                              : '${widget.state.appLockDelay.inSeconds}s',
                        },
                      )
                    : l10n.t(
                        'Off — Odot opens without an authentication prompt.',
                      ),
              ),
              value: enabled,
              onChanged: _busy ? null : _toggle,
            ),
            if (enabled) ...[
              SettingsChoiceRow(
                label: l10n.t('Lock after'),
                value: '${widget.state.appLockDelay.inSeconds}',
                options: {
                  '0': l10n.t('Immediately'),
                  '30': '30 seconds',
                  '60': '1 minute',
                  '300': '5 minutes',
                },
                onChanged: (value) =>
                    widget.state.setAppLockDelay(int.parse(value)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(l10n.t('Hide content in recents')),
                subtitle: Text(
                  l10n.t('Uses FLAG_SECURE for the task-switcher thumbnail'),
                ),
                value: widget.state.hideRecents,
                onChanged: widget.state.setHideRecents,
              ),
              SettingsAction(
                icon: Icons.lock_rounded,
                title: l10n.t('Lock now'),
                subtitle: l10n.t('Require authentication again'),
                onTap: _busy ? null : AppLock.instance.lockNow,
              ),
            ],
            Text(
              l10n.t(
                'This locks the app interface. End-to-end encryption stays unlocked in the background so sync and reminders keep working.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TwoFactorCard extends StatefulWidget {
  const _TwoFactorCard({required this.state});

  final AppState state;

  @override
  State<_TwoFactorCard> createState() => _TwoFactorCardState();
}

class _TwoFactorCardState extends State<_TwoFactorCard> {
  static const _service = MfaService();

  MfaStatus? _status;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = widget.state.client;
    if (client == null) return;
    try {
      final status = await _service.status(client);
      if (mounted) setState(() => _status = status);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 404 ? null : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Runs a step-up route, asking for the password once when it has expired.
  Future<T> _sensitive<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (e) {
      if (!e.needsReauth) rethrow;
      final ok = await askReauth(
        context,
        widget.state,
        enrolled: _status?.enrolled ?? false,
      );
      if (!ok) throw const ApiException(0, 'cancelled', 'cancelled');
      return await action();
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _turnOn() async {
    final client = widget.state.client;
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final enrolment = await _sensitive(() => _service.enroll(client));
      if (!mounted) return;
      final confirmation = await _askForCode(client, enrolment);
      if (confirmation == null) return;
      await _showCodes(confirmation.recoveryCodes);
      await _load();
    } on ApiException catch (e) {
      if (e.code != 'cancelled') setState(() => _error = _explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<MfaConfirmation?> _askForCode(
    ApiClient client,
    TotpEnrollment enrolment,
  ) async {
    final code = TextEditingController();
    final busy = ValueNotifier<bool>(false);
    final error = ValueNotifier<String?>(null);
    final result = await showDialog<MfaConfirmation>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Add this key to your authenticator')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.t(
                  'In your authenticator app choose "enter a setup key", then type the six-digit code it shows.',
                ),
              ),
              const SizedBox(height: 14),
              SelectableText(
                enrolment.secret,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontFamily: 'monospace', letterSpacing: 1.5),
              ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: enrolment.secret),
                  );
                  _say(l10n.t('Key copied'));
                },
                child: Text(l10n.t('Copy key')),
              ),
              TextField(
                controller: code,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.t('Six-digit code'),
                ),
              ),
              ValueListenableBuilder<String?>(
                valueListenable: error,
                builder: (context, message, _) => message == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          message,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('Cancel')),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: busy,
            builder: (context, working, _) => FilledButton(
              onPressed: working
                  ? null
                  : () async {
                      busy.value = true;
                      error.value = null;
                      try {
                        final confirmed = await _service.confirm(
                          client,
                          code.text,
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop(confirmed);
                        }
                      } on ApiException catch (e) {
                        error.value = _explain(e);
                      } finally {
                        busy.value = false;
                      }
                    },
              child: Text(working ? l10n.t('Checking…') : l10n.t('Turn on')),
            ),
          ),
        ],
      ),
    );
    code.dispose();
    busy.dispose();
    error.dispose();
    return result;
  }

  Future<void> _showCodes(List<String> codes) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Save your recovery codes')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t(
                  'Shown once. Each code signs you in if the authenticator is lost.',
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                codes.join('\n'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontFamily: 'monospace',
                  letterSpacing: 1.2,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: codes.join('\n')));
              _say(l10n.t('Recovery codes copied'));
            },
            child: Text(l10n.t('Copy all')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('I saved them')),
          ),
        ],
      ),
    );
  }

  Future<void> _regenerate() async {
    final client = widget.state.client;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final codes = await _sensitive(
        () => _service.regenerateRecoveryCodes(client),
      );
      await _showCodes(codes);
      await _load();
    } on ApiException catch (e) {
      if (e.code != 'cancelled') _say(_explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _turnOff() async {
    final client = widget.state.client;
    if (client == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Turn off two-factor authentication?')),
        content: Text(
          l10n.t(
            'Signing in will need only the password. Remembered browsers and recovery codes stop working.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.t('Keep it')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.t('Turn off')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await _sensitive(() => _service.disable(client));
      _say(l10n.t('Two-factor authentication is off'));
      await _load();
    } on ApiException catch (e) {
      if (e.code != 'cancelled') {
        _say(
          e.code == 'mfa_required_by_policy'
              ? l10n.t('The server owner requires it for this account.')
              : _explain(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _devices() async {
    final client = widget.state.client;
    if (client == null) return;
    List<TrustedDevice> devices;
    try {
      devices = await _sensitive(() => _service.trustedDevices(client));
    } on ApiException catch (e) {
      if (e.code != 'cancelled') _say(_explain(e));
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l10n.t('Remembered browsers')),
          content: SizedBox(
            width: 420,
            child: devices.isEmpty
                ? Text(
                    l10n.t(
                      'None. A browser that ticked "trust this device" will appear here.',
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final device in devices)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            device.userAgent.isEmpty
                                ? l10n.t('Unknown browser')
                                : device.userAgent,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            l10n.t('Added {v0} · expires {v1}', {
                              'v0': _day(device.createdAt),
                              'v1': _day(device.expiresAt),
                            }),
                          ),
                          trailing: IconButton(
                            tooltip: l10n.t('Forget this browser'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () async {
                              try {
                                await _sensitive(
                                  () => _service.forgetTrustedDevice(
                                    client,
                                    device.id,
                                  ),
                                );
                                setDialogState(() => devices.remove(device));
                              } on ApiException catch (e) {
                                if (e.code != 'cancelled') _say(_explain(e));
                              }
                            },
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            if (devices.isNotEmpty)
              TextButton(
                onPressed: () async {
                  try {
                    await _sensitive(
                      () => _service.forgetAllTrustedDevices(client),
                    );
                    setDialogState(devices.clear);
                  } on ApiException catch (e) {
                    if (e.code != 'cancelled') _say(_explain(e));
                  }
                },
                child: Text(l10n.t('Forget all')),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.t('Close')),
            ),
          ],
        ),
      ),
    );
  }

  static String _day(int ms) {
    if (ms <= 0) return '—';
    final date = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _explain(ApiException e) => switch (e.code) {
    'mfa_code_invalid' => l10n.t(
      'That code did not match. Check the phone\'s clock.',
    ),
    'mfa_already_enrolled' => l10n.t(
      'Two-factor authentication is already on.',
    ),
    'mfa_not_enrolled' => l10n.t('Two-factor authentication is not on.'),
    'reauth_required' => l10n.t('Confirm your password to continue.'),
    'rate_limited' => l10n.t('Too many attempts. Wait a minute.'),
    'invalid_input' => l10n.t('That was not accepted. Try again.'),
    _ => e.message,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final status = _status;

    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final on = status?.enrolled ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                on ? Icons.verified_user_rounded : Icons.shield_outlined,
                size: 19,
                color: on
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  l10n.t('Two-factor authentication'),
                  style: style?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontVariations: alloWeightOrNull(FontWeight.w600),
                  ),
                ),
              ),
              SettingsStatusBadge(
                text: on ? l10n.t('On') : l10n.t('Off'),
                good: on,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            on
                ? '${status!.recoveryCodesRemaining} recovery code'
                      '${status.recoveryCodesRemaining == 1 ? '' : 's'} left. '
                      '${status.required ? l10n.t('The server owner requires it.') : l10n.t('Optional for this account.')}'
                : 'A six-digit code from an authenticator app, asked for after the password. '
                      '${status?.required == true ? l10n.t('The server owner requires it.') : l10n.t('Optional for this account.')}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 6),
          if (!on)
            SettingsAction(
              icon: Icons.shield_outlined,
              title: _busy
                  ? l10n.t('Starting…')
                  : l10n.t('Turn on two-factor authentication'),
              subtitle: l10n.t('Ask for a code after your password'),
              onTap: _busy ? null : _turnOn,
            )
          else ...[
            SettingsAction(
              icon: Icons.password_rounded,
              title: l10n.t('New recovery codes'),
              subtitle: l10n.t('Replace all {v0} remaining codes', {
                'v0': status!.recoveryCodesRemaining,
              }),
              onTap: _busy ? null : _regenerate,
            ),
            Divider(height: 1, color: theme.colorScheme.cardBorder),
            SettingsAction(
              icon: Icons.devices_rounded,
              title: l10n.t('Remembered browsers'),
              subtitle: l10n.t('Review devices that skip the code'),
              onTap: _busy ? null : _devices,
            ),
            Divider(height: 1, color: theme.colorScheme.cardBorder),
            SettingsAction(
              icon: Icons.shield_outlined,
              title: l10n.t('Turn off two-factor authentication'),
              subtitle: l10n.t('Return to password-only sign-in'),
              destructive: true,
              onTap: _busy ? null : _turnOff,
            ),
          ],
        ],
      ),
    );
  }
}
