import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../app_state.dart';
import '../data/models.dart';
import '../data/public_links_service.dart';
import '../i18n/catalog.dart' as l10n;
import 'font_variations.dart';

/// A project's public links: create one, copy the URL while it is shown, and
/// revoke it later. The list never repeats the secret, so an existing link
/// cannot be copied again.
class PublicLinksScreen extends StatefulWidget {
  const PublicLinksScreen({
    super.key,
    required this.state,
    required this.projectId,
    required this.projectName,
  });

  final AppState state;
  final String projectId;
  final String projectName;

  @override
  State<PublicLinksScreen> createState() => _PublicLinksScreenState();
}

class _PublicLinksScreenState extends State<PublicLinksScreen> {
  static const _service = PublicLinksService();

  List<PublicLink> _links = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = widget.state.client;
    if (client == null) return;
    try {
      final links = await _service.list(client, widget.projectId);
      if (!mounted) return;
      setState(() {
        _links = links;
        _loading = false;
      });
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _explain(ApiException e) => switch (e.code) {
    'encryption_enabled' => l10n.t(
      'Public links are not available for a personal project of an account with end-to-end encryption. Turn encryption off first.',
    ),
    'forbidden' => l10n.t(
      'Only the project’s owner and admins can manage public links.',
    ),
    'rate_limited' => l10n.t(
      'Too many links created just now. Try again in a little while.',
    ),
    'network' ||
    'timeout' => l10n.t('Connect to the server to manage public links.'),
    _ =>
      e.message.isEmpty ? l10n.t('That change was not accepted.') : e.message,
  };

  Future<void> _create() async {
    final client = widget.state.client;
    if (client == null) return;
    final options = await showDialog<_LinkOptions>(
      context: context,
      builder: (context) => const _CreateLinkDialog(),
    );
    if (options == null) return;
    setState(() => _busy = true);
    try {
      final link = await _service.create(
        client,
        widget.projectId,
        rights: options.rights,
        layout: options.layout,
        name: options.name,
        expiresInDays: options.expiresInDays,
      );
      await _load();
      if (!mounted) return;
      if (link.link != null) {
        await _showLink(
          context,
          link.link!,
          l10n.t('Anyone with this link can {v0} this project.', {
            'v0': options.rights == 'tick' ? 'view and tick' : 'view',
          }),
        );
      }
    } on ApiException catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_explain(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(PublicLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Revoke this link?')),
        content: Text(
          l10n.t(
            'The URL stops working immediately. Anyone using it loses access.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.t('Keep')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.t('Revoke')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final client = widget.state.client;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await _service.revoke(client, widget.projectId, link.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_explain(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('Public links'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _create,
        icon: const Icon(Icons.add_link_rounded),
        label: Text(l10n.t('New link')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                Text(
                  'A public link opens “${widget.projectName}” without an account. The URL is shown '
                  'once when it is created; the list never repeats it, so copy it then.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (_links.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        l10n.t('No public links yet.'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                for (final link in _links)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: Icon(
                        link.rights == 'tick'
                            ? Icons.checklist_rounded
                            : Icons.visibility_outlined,
                      ),
                      title: Text(
                        link.name.isEmpty ? l10n.t('Public link') : link.name,
                      ),
                      subtitle: Text(
                        [
                          link.rights == 'tick'
                              ? l10n.t('Can tick')
                              : l10n.t('View only'),
                          link.layout == 'board'
                              ? l10n.t('Board')
                              : l10n.t('List'),
                          if (link.expiresAt != null)
                            l10n.t('expires {v0}', {
                              'v0': MaterialLocalizations.of(context)
                                  .formatShortDate(
                                    DateTime.fromMillisecondsSinceEpoch(
                                      link.expiresAt!,
                                    ),
                                  ),
                            })
                          else
                            'no expiry',
                          if (link.createdByName.isNotEmpty)
                            l10n.t('by {v0}', {'v0': link.createdByName}),
                        ].join(' · '),
                      ),
                      trailing: IconButton(
                        tooltip: l10n.t('Revoke'),
                        onPressed: _busy ? null : () => _revoke(link),
                        icon: const Icon(Icons.link_off_rounded),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _LinkOptions {
  const _LinkOptions(this.name, this.rights, this.layout, this.expiresInDays);
  final String name;
  final String rights;
  final String layout;
  final int? expiresInDays;
}

Future<void> _showLink(
  BuildContext context,
  String link,
  String message,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.t('Link ready')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 10),
          SelectableText(
            link,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontVariations: alloWeightOrNull(FontWeight.w600),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.t('Copy it now: it will not be shown again.'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: link));
            if (context.mounted) Navigator.of(context).pop();
          },
          child: Text(l10n.t('Copy link')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('Done')),
        ),
      ],
    ),
  );
}

class _CreateLinkDialog extends StatefulWidget {
  const _CreateLinkDialog();

  @override
  State<_CreateLinkDialog> createState() => _CreateLinkDialogState();
}

class _CreateLinkDialogState extends State<_CreateLinkDialog> {
  final _name = TextEditingController();
  String _rights = 'view';
  String _layout = 'list';
  int? _days;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.t('New public link')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: l10n.t('Name (optional)'),
                hintText: 'Grandma',
              ),
            ),
            const SizedBox(height: 4),
            DropdownButtonFormField<String>(
              initialValue: _rights,
              decoration: InputDecoration(labelText: l10n.t('Rights')),
              items: [
                DropdownMenuItem(
                  value: 'view',
                  child: Text(l10n.t('View only')),
                ),
                DropdownMenuItem(
                  value: 'tick',
                  child: Text(l10n.t('View and tick items')),
                ),
              ],
              onChanged: (value) => setState(() => _rights = value ?? 'view'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _layout,
              decoration: InputDecoration(labelText: l10n.t('Layout')),
              items: [
                DropdownMenuItem(value: 'list', child: Text(l10n.t('List'))),
                DropdownMenuItem(value: 'board', child: Text(l10n.t('Board'))),
              ],
              onChanged: (value) => setState(() => _layout = value ?? 'list'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _days ?? 0,
              decoration: InputDecoration(labelText: l10n.t('Expiry')),
              items: [
                DropdownMenuItem(value: 0, child: Text(l10n.t('No expiry'))),
                DropdownMenuItem(value: 7, child: Text(l10n.t('7 days'))),
                DropdownMenuItem(value: 30, child: Text(l10n.t('30 days'))),
                DropdownMenuItem(value: 90, child: Text(l10n.t('90 days'))),
              ],
              onChanged: (value) =>
                  setState(() => _days = value == 0 ? null : value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            name: _name.text.trim(),
            rights: _rights,
            layout: _layout,
            days: _days,
          )),
          child: Text(l10n.t('Create')),
        ),
      ],
    );
  }
}
