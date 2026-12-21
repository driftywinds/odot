import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../data/workspace_service.dart';
import '../i18n/catalog.dart' as l10n;
import 'widgets.dart';
import 'workspace_icon.dart';

/// The workspace directory: switch, create, rename, see members and groups,
/// move projects between workspaces, and leave or transfer one.
///
/// Reads come from the sync exchange; only the changes use the workspace routes.
/// Popping returns the id of a workspace to switch to, or null.
class WorkspacesScreen extends StatefulWidget {
  const WorkspacesScreen({super.key, required this.state, this.activeId});

  final AppState state;
  final String? activeId;

  @override
  State<WorkspacesScreen> createState() => _WorkspacesScreenState();
}

class _WorkspacesScreenState extends State<WorkspacesScreen> {
  static const _service = WorkspaceService();

  List<Workspace> _workspaces = const [];
  List<Project> _projects = const [];
  bool _loading = true;
  bool _busy = false;

  Repo? get _repo => widget.state.repo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = _repo;
    if (repo == null) return;
    final workspaces = await repo.workspaces();
    final projects = await repo.allProjects();
    if (!mounted) return;
    setState(() {
      _workspaces = workspaces;
      _projects = [
        for (final project in projects)
          if (!project.isDeleted) project,
      ];
      _loading = false;
    });
  }

  String get _defaultId =>
      _workspaces.where((w) => w.isDefault).map((w) => w.id).firstOrNull ??
      (_workspaces.isEmpty ? '' : _workspaces.first.id);

  Future<void> _syncAndLoad() async {
    await widget.state.syncNow();
    await _load();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _syncAndLoad();
    } on ApiException catch (e) {
      _say(_explain(e));
    } on Object catch (e) {
      _say('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _explain(ApiException e) => switch (e.code) {
    'default_workspace' => l10n.t(
      'The default workspace cannot be left, shared or renamed.',
    ),
    'owner_must_transfer' => l10n.t(
      'Transfer this workspace to another member before leaving it.',
    ),
    'forbidden' => l10n.t(
      'Your role in this workspace does not allow that change.',
    ),
    'not_found' => l10n.t('That workspace no longer exists.'),
    'limit_reached' => l10n.t('The server limit for workspaces is reached.'),
    'workspace_not_empty' => e.message,
    'network' ||
    'timeout' => l10n.t('Connect to the server to change a workspace.'),
    _ =>
      e.message.isEmpty ? l10n.t('That change was not accepted.') : e.message,
  };

  Future<void> _create() async {
    final name = await _askName(l10n.t('New workspace'), '');
    if (name == null || name.isEmpty) return;
    final client = widget.state.client;
    if (client == null) return;
    await _run(() => _service.create(client, name: name));
  }

  Future<void> _rename(Workspace workspace) async {
    if (workspace.isDefault) {
      _say(l10n.t('The default workspace cannot be renamed.'));
      return;
    }
    final name = await _askName(l10n.t('Rename workspace'), workspace.name);
    if (name == null || name == workspace.name) return;
    final client = widget.state.client;
    if (client == null) return;
    await _run(() => _service.rename(client, workspace.id, name));
  }

  Future<String?> _askName(String title, String initial) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: l10n.t('Name')),
          onSubmitted: (text) => Navigator.of(context).pop(text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.t('Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _leave(Workspace workspace) async {
    if (workspace.isDefault) {
      _say(l10n.t('The default workspace cannot be left.'));
      return;
    }
    if (workspace.isOwner) {
      _say(l10n.t('Transfer ownership to another member first.'));
      await _transfer(workspace);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('Leave “{v0}”?', {'v0': workspace.name})),
        content: Text(
          l10n.t(
            'Its projects disappear from this device until you are added back.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.t('Stay')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.t('Leave')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final client = widget.state.client;
    if (client == null) return;
    final wasActive = workspace.id == widget.activeId;
    await _run(() => _service.leave(client, workspace.id));
    if (wasActive && mounted) Navigator.of(context).pop();
  }

  Future<void> _transfer(Workspace workspace) async {
    if (!workspace.isOwner) return;
    final others = workspace.members
        .where((member) => member.userId != widget.state.account?.userId)
        .toList();
    if (others.isEmpty) {
      _say(l10n.t('Add another member before transferring ownership.'));
      return;
    }
    final chosen = await showModalBottomSheet<WorkspaceMember>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                l10n.t('Transfer “{v0}”', {'v0': workspace.name}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(
                l10n.t('The new owner can then remove or change members.'),
              ),
            ),
            const Divider(height: 1),
            for (final member in others)
              ListTile(
                leading: CircleAvatar(child: Text(_initials(member.name))),
                title: Text(member.name.isEmpty ? member.userId : member.name),
                subtitle: Text(member.role),
                onTap: () => Navigator.of(context).pop(member),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    final client = widget.state.client;
    if (chosen == null || client == null) return;
    await _run(() => _service.transfer(client, workspace.id, chosen.userId));
  }

  Future<void> _members(Workspace workspace) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(
            title: Text(
              l10n.t('Members of “{v0}”', {'v0': workspace.name}),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              l10n.t('{v0} member(s)', {'v0': workspace.memberCount}),
            ),
          ),
          const Divider(height: 1),
          for (final member in workspace.members)
            ListTile(
              leading: CircleAvatar(child: Text(_initials(member.name))),
              title: Text(member.name.isEmpty ? member.userId : member.name),
              subtitle: Text(member.role),
              trailing: member.userId == widget.state.account?.userId
                  ? Text(l10n.t('You'))
                  : null,
            ),
        ],
      ),
    ),
  );

  Future<void> _invite(Workspace workspace) async {
    final client = widget.state.client;
    if (client == null) return;
    final result = await showDialog<({String email, String role})>(
      context: context,
      builder: (context) => const _WorkspaceInviteDialog(),
    );
    if (result == null) return;
    await _run(() async {
      await _service.addMember(
        client,
        workspace.id,
        email: result.email,
        role: result.role,
      );
      final view = await _service.get(client, workspace.id);
      final members = (view['members'] as List?) ?? const [];
      final added = members.any(
        (raw) =>
            raw is Map &&
            raw['email']?.toString().toLowerCase() ==
                result.email.toLowerCase(),
      );
      _say(
        added
            ? l10n.t('Added {v0} to {v1}.', {
                'v0': result.email,
                'v1': workspace.name,
              })
            : l10n.t('Invitation sent to {v0}.', {'v0': result.email}),
      );
    });
  }

  Future<void> _pending(Workspace workspace) async {
    final client = widget.state.client;
    if (client == null) return;
    final view = await _service.get(client, workspace.id);
    final pending = WorkspaceService.pendingOf(view);
    if (!mounted) return;
    if (pending.isEmpty) {
      _say(l10n.t('No invitations are waiting.'));
      return;
    }
    final revoke = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                l10n.t('Waiting for an answer'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(workspace.name),
            ),
            const Divider(height: 1),
            for (final invite in pending)
              ListTile(
                leading: const Icon(Icons.mail_outline),
                title: Text(invite.email),
                subtitle: Text(l10n.t('As {v0}', {'v0': invite.role})),
                trailing: IconButton(
                  tooltip: l10n.t('Revoke invitation'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => Navigator.of(context).pop(invite.id),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (revoke == null) return;
    await _run(() => _service.cancelInvitation(client, workspace.id, revoke));
  }

  Future<void> _groups(Workspace workspace) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(
            title: Text(
              l10n.t('Groups in “{v0}”', {'v0': workspace.name}),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(l10n.t('Groups are used for project grants.')),
          ),
          const Divider(height: 1),
          if (workspace.groups.isEmpty)
            ListTile(title: Text(l10n.t('No groups yet.'))),
          for (final group in workspace.groups)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(group.name),
              subtitle: Text(
                group.members.isEmpty
                    ? l10n.t('No members')
                    : group.members
                          .map(
                            (id) =>
                                workspace.members
                                    .where((member) => member.userId == id)
                                    .map(
                                      (member) => member.name.isEmpty
                                          ? id
                                          : member.name,
                                    )
                                    .firstOrNull ??
                                id,
                          )
                          .join(', '),
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _moveProject(Workspace from, Project project) async {
    final targets = _workspaces
        .where((workspace) => workspace.id != from.id)
        .toList();
    if (targets.isEmpty) {
      _say(l10n.t('Create another workspace first.'));
      return;
    }
    final chosen = await showModalBottomSheet<Workspace>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                l10n.t('Move “{v0}”', {'v0': project.name}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(l10n.t('Its tasks and sections move with it.')),
            ),
            const Divider(height: 1),
            for (final workspace in targets)
              ListTile(
                leading: const Icon(Icons.workspaces_outline),
                title: Text(workspace.name),
                onTap: () => Navigator.of(context).pop(workspace),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    await _run(
      () => _repo!.setField(
        'project',
        project.id,
        'workspace_id',
        chosen.isDefault ? null : chosen.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('Workspaces')),
        actions: [
          IconButton(
            tooltip: l10n.t('New workspace'),
            onPressed: _busy ? null : _create,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  l10n.t(
                    'A workspace groups projects. Tap one to make it the active workspace; its projects and tasks are what the lists show.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final workspace in _workspaces)
                  if ((workspace.workspaceProjects(
                    _projects,
                    _defaultId,
                  )).isEmpty)
                    _workspaceCard(context, workspace, const [])
                  else
                    _workspaceCard(
                      context,
                      workspace,
                      workspace.workspaceProjects(_projects, _defaultId),
                    ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: _busy ? null : _create,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(l10n.t('New workspace')),
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _busy ? null : _create,
        tooltip: l10n.t('New workspace'),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Widget _workspaceCard(
    BuildContext context,
    Workspace workspace,
    List<Project> projects,
  ) {
    final theme = Theme.of(context);
    final accent = parseHexColor(workspace.color) ?? theme.colorScheme.primary;
    final active = workspace.id == widget.activeId;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => Navigator.of(context).pop(workspace.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      workspaceIcon(workspace.icon),
                      size: 19,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                workspace.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            if (workspace.isDefault)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text(
                                  l10n.t('Default'),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${workspace.role.isEmpty ? 'member' : workspace.role} · ${workspace.memberCount} member'
                          '${workspace.memberCount == 1 ? '' : 's'} · ${projects.length} project'
                          '${projects.length == 1 ? '' : 's'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (active)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                    ),
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: PopupMenuButton<String>(
                      tooltip: l10n.t('Workspace actions'),
                      enabled: !_busy,
                      iconSize: 20,
                      padding: EdgeInsets.zero,
                      onSelected: (value) {
                        switch (value) {
                          case 'rename':
                            _rename(workspace);
                          case 'members':
                            _members(workspace);
                          case 'invite':
                            _invite(workspace);
                          case 'pending':
                            _pending(workspace);
                          case 'groups':
                            _groups(workspace);
                          case 'leave':
                            _leave(workspace);
                          case 'transfer':
                            _transfer(workspace);
                        }
                      },
                      itemBuilder: (context) => [
                        if (!workspace.isDefault &&
                            (workspace.role == 'owner' ||
                                workspace.role == 'admin'))
                          PopupMenuItem(
                            value: 'rename',
                            child: Text(l10n.t('Rename')),
                          ),
                        PopupMenuItem(
                          value: 'members',
                          child: Text(l10n.t('Members')),
                        ),
                        if (!workspace.isDefault &&
                            (workspace.role == 'owner' ||
                                workspace.role == 'admin'))
                          PopupMenuItem(
                            value: 'invite',
                            child: Text(l10n.t('Invite a person…')),
                          ),
                        if (!workspace.isDefault &&
                            (workspace.role == 'owner' ||
                                workspace.role == 'admin'))
                          PopupMenuItem(
                            value: 'pending',
                            child: Text(l10n.t('Waiting invitations…')),
                          ),
                        PopupMenuItem(
                          value: 'groups',
                          child: Text(l10n.t('Groups')),
                        ),
                        if (workspace.isOwner && !workspace.isDefault)
                          PopupMenuItem(
                            value: 'transfer',
                            child: Text(l10n.t('Transfer ownership…')),
                          ),
                        if (!workspace.isDefault)
                          PopupMenuItem(
                            value: 'leave',
                            child: Text(l10n.t('Leave workspace')),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (projects.isNotEmpty) ...[
            const Divider(height: 1),
            for (final project in projects)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.fromLTRB(54, 0, 4, 0),
                leading: Icon(
                  Icons.folder_outlined,
                  size: 18,
                  color:
                      parseHexColor(project.color) ??
                      theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: _workspaces.length < 2
                    ? null
                    : SizedBox(
                        width: 36,
                        height: 36,
                        child: PopupMenuButton<String>(
                          tooltip: l10n.t('Move project'),
                          enabled: !_busy,
                          iconSize: 20,
                          padding: EdgeInsets.zero,
                          onSelected: (_) => _moveProject(workspace, project),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'move',
                              child: Text(l10n.t('Move to another workspace…')),
                            ),
                          ],
                        ),
                      ),
              ),
          ],
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

extension on Workspace {
  /// The projects shown under this workspace: its own id, or the default id
  /// when a project has no explicit workspace.
  List<Project> workspaceProjects(List<Project> projects, String defaultId) => [
    for (final project in projects)
      if ((project.workspaceId ?? defaultId) == id) project,
  ];
}

class _WorkspaceInviteDialog extends StatefulWidget {
  const _WorkspaceInviteDialog();

  @override
  State<_WorkspaceInviteDialog> createState() => _WorkspaceInviteDialogState();
}

class _WorkspaceInviteDialogState extends State<_WorkspaceInviteDialog> {
  final _email = TextEditingController();
  String _role = 'member';
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _email.text.trim();
    if (!email.contains('@') || email.length < 3) {
      setState(() => _error = l10n.t('Enter an email address.'));
      return;
    }
    Navigator.of(context).pop((email: email, role: _role));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.t('Invite a person')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.t('Email'),
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _role,
            decoration: InputDecoration(labelText: l10n.t('Role')),
            items: [
              DropdownMenuItem(value: 'member', child: Text(l10n.t('Member'))),
              DropdownMenuItem(
                value: 'admin',
                child: Text(l10n.t('Admin — can manage the workspace')),
              ),
            ],
            onChanged: (value) => setState(() => _role = value ?? 'member'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.t('Invite'))),
      ],
    );
  }
}
