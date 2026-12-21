import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../app_state.dart';
import '../auth/auth_service.dart';
import '../diagnostics.dart';
import '../i18n/catalog.dart' as l10n;
import 'font_variations.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

/// A stored server is usually a valid URI, but a legacy or hand-edited value
/// must never take the sign-in card down while the history chips are built.
String _recentLabel(String server) {
  final host = Uri.tryParse(server)?.host ?? '';
  return host.isEmpty ? server : host;
}

/// Server address, then sign-in: password (primary) or an API token.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.state});

  final AppState state;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _server = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _token = TextEditingController();
  final _code = TextEditingController();

  Uri? _origin;
  ServerInfo? _info;
  bool _useToken = false;
  bool _remember = false;
  bool _busy = false;
  String? _error;
  MfaChallenge? _challenge;

  /// Servers this device has signed in to before, newest first.
  List<String> _recent = const [];
  String _lastDiagnostic = '';
  final _formCard = GlobalKey();
  bool _loggedLayout = false;

  @override
  void initState() {
    super.initState();
    Diagnostics.record('connect.init', 'opened');
    _loadRecentServers();
  }

  Future<void> _loadRecentServers() async {
    final recent = await widget.state.recentServers();
    Diagnostics.record(
      'connect.recent',
      'loaded=${recent.length} '
          '${recent.map((s) {
            final uri = Uri.tryParse(s);
            return 'host=${uri?.host ?? '<unparsable>'} '
                'scheme=${uri?.scheme ?? '<none>'} '
                'valid=${uri != null && uri.host.isNotEmpty}';
          }).join(' | ')}',
    );
    if (!mounted) return;
    setState(() {
      _recent = recent;
      // The address that worked last time is almost always the one wanted.
      if (_server.text.isEmpty && recent.isNotEmpty)
        _server.text = recent.first;
    });
  }

  @override
  void dispose() {
    for (final c in [_server, _email, _password, _token, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      setState(() => _error = _explain(e));
    } on Object catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _explain(ApiException e) => switch (e.code) {
    'invalid_credentials' => l10n.t('That email or password is wrong.'),
    'mfa_code_invalid' => l10n.t('That code is not valid.'),
    'mfa_challenge_invalid' => l10n.t('The sign-in timed out. Start again.'),
    'unauthorized' => l10n.t('The server did not accept this token.'),
    'insufficient_scope' => l10n.t(
      'This token is not allowed to read the account.',
    ),
    'rate_limited' => l10n.t('Too many attempts. Wait a minute.'),
    'invalid_server' || 'insecure_server' => e.message,
    'network' || 'timeout' => l10n.t(
      'Could not reach the server. Check the address and your connection.',
    ),
    'not_found' => l10n.t('That address is not an OpenTodo server.'),
    _ => e.message,
  };

  Future<void> _connect() => _run(() async {
    final origin = AuthService.parseServer(_server.text);
    final client = widget.state.newClient(origin);
    final info = await widget.state.probe(client);
    setState(() {
      _origin = origin;
      _info = info;
    });
  });

  Future<void> _signInPassword() => _run(() async {
    final client = widget.state.newClient(_origin!);
    final outcome = await widget.state.signInWithPassword(
      client,
      _email.text,
      _password.text,
    );
    final challenge = outcome.challenge;
    if (challenge != null) {
      setState(() => _challenge = challenge);
    } else {
      // Let the platform's password manager offer to save the credential.
      TextInput.finishAutofillContext();
      await _afterLocalSignIn();
    }
  });

  Future<void> _submitCode() => _run(() async {
    final client = widget.state.newClient(_origin!);
    await widget.state.finishMfa(
      client,
      _challenge!.challenge,
      code: _code.text.trim(),
      remember: _remember,
    );
    TextInput.finishAutofillContext();
    await _afterLocalSignIn();
  });

  Future<void> _signInToken() => _run(() async {
    final client = widget.state.newClient(_origin!);
    await widget.state.signInWithToken(client, _token.text.trim());
    TextInput.finishAutofillContext();
    await _afterLocalSignIn();
  });

  /// A local-only account has authenticated, but its replica must not sync
  /// until the person decides which side wins.
  Future<void> _afterLocalSignIn() async {
    if (!widget.state.localLoginPending || !mounted) return;
    final choice = await showDialog<LocalLoginChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('This device has local tasks')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.t('Choose what should happen before the first sync.')),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.merge_rounded),
              title: Text(l10n.t('Merge this device with the server')),
              subtitle: Text(
                l10n.t('Keep both; the field-level clock resolves duplicates.'),
              ),
              onTap: () => Navigator.of(context).pop(LocalLoginChoice.merge),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cloud_download_rounded),
              title: Text(l10n.t('Use the server’s data')),
              subtitle: Text(
                l10n.t('Discard the local tasks and open the server copy.'),
              ),
              onTap: () =>
                  Navigator.of(context).pop(LocalLoginChoice.replaceLocal),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: false,
              leading: const Icon(Icons.cloud_upload_rounded),
              title: Text(l10n.t('Replace the server with this device')),
              subtitle: Text(
                l10n.t(
                  'Not available yet: safely deleting a whole server account is not an atomic API operation.',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.state.cancelLocalSignIn();
              Navigator.of(context).pop();
            },
            child: Text(l10n.t('Cancel')),
          ),
        ],
      ),
    );
    if (choice == null) {
      widget.state.cancelLocalSignIn();
      return;
    }
    await widget.state.completeLocalSignIn(choice);
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _useOffline() => _run(() async {
    await widget.state.useOffline();
  });

  Future<void> _copyDiagnostics() async {
    Diagnostics.record('connect.copy', 'button pressed');
    final report = await Diagnostics.report();
    try {
      await Clipboard.setData(ClipboardData(text: report));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.t(
              'Debug logs copied ({v0} characters). Paste them into the issue.',
              {'v0': report.length},
            ),
          ),
        ),
      );
    } on Object catch (e) {
      Diagnostics.record('connect.copy', 'clipboard failed: $e');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.t('Debug logs')),
          content: SingleChildScrollView(child: SelectableText(report)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.t('Close')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.maybeOf(context);
    final connected = _info != null;
    final diagnostic =
        'connected=$connected localOnly=${widget.state.isLocalOnly} '
        'recent=${_recent.length} busy=$_busy error=${_error != null} '
        'origin=${_origin?.host ?? 'none'} '
        'card=${theme.colorScheme.card} page=${theme.colorScheme.surface} '
        'brightness=${theme.brightness} '
        'textScaler=${media?.textScaler} size=${media?.size}';
    if (diagnostic != _lastDiagnostic) {
      _lastDiagnostic = diagnostic;
      Diagnostics.record('connect.build', diagnostic);
    }
    if (!_loggedLayout) {
      _loggedLayout = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final card = _formCard.currentContext?.findRenderObject() as RenderBox?;
        Diagnostics.record(
          'connect.layout',
          'formCard=${card == null ? 'missing' : card.size.toString()} '
              'screen=${MediaQuery.maybeOf(context)?.size} '
              'recent=${_recent.length}',
        );
      });
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              // One group so a password manager sees the address, the email and
              // the password as one credential and offers to save it.
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: BrandMark(size: 72),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      connected
                          ? l10n.t('Connected to {v0} · {v1}', {
                              'v0': _origin!.host,
                              'v1': serverVersionLabel(_info!.version),
                            })
                          : l10n.t('Your tasks, your server.'),
                      style: connected
                          ? theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontVariations: alloWeightOrNull(FontWeight.w600),
                              color: theme.colorScheme.onSurfaceVariant,
                            )
                          : theme.textTheme.headlineMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                    ),
                    const SizedBox(height: 8),
                    if (Diagnostics.enabled)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const ValueKey('copy-diagnostics'),
                          onPressed: _copyDiagnostics,
                          icon: const Icon(Icons.copy_all_rounded, size: 18),
                          label: Text(l10n.t('Copy debug logs')),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Container(
                      key: _formCard,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.card,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: theme.colorScheme.cardBorder),
                        boxShadow: theme.colorScheme.softShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!connected)
                            ..._serverStep()
                          else
                            ..._credentialStep(),
                          if (_error != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 18,
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        color:
                                            theme.colorScheme.onErrorContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (!widget.state.isLocalOnly)
                      Column(
                        children: [
                          TextButton.icon(
                            onPressed: _busy ? null : _useOffline,
                            icon: const Icon(Icons.cloud_off_rounded, size: 18),
                            label: Text(l10n.t('Use the app offline')),
                          ),
                          Text(
                            l10n.t(
                              'No server needed. Everything stays on this device; you can sign in later and choose what to do with the data.',
                            ),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _serverStep() => [
    TextField(
      controller: _server,
      autocorrect: false,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      autofillHints: const [AutofillHints.url],
      decoration: InputDecoration(
        labelText: l10n.t('Server address'),
        hintText: 'todo.example.com',
        prefixIcon: const Icon(Icons.dns_outlined),
      ),
      onSubmitted: (_) => _connect(),
    ),
    if (_recent.length > 1) ...[
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final server in _recent)
            ActionChip(
              avatar: const Icon(Icons.history_rounded, size: 14),
              label: Text(
                _recentLabel(server),
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _server.text = server;
                      _error = null;
                    }),
            ),
        ],
      ),
    ],
    const SizedBox(height: 12),
    FilledButton(
      onPressed: _busy ? null : _connect,
      child: _busy ? const _Spinner() : Text(l10n.t('Connect')),
    ),
  ];

  List<Widget> _credentialStep() {
    if (_challenge != null) {
      return [
        Text(
          l10n.t('Two-factor code'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l10n.t('Authenticator code or recovery code'),
          ),
          onSubmitted: (_) => _submitCode(),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _remember,
          onChanged: (v) => setState(() => _remember = v ?? false),
          title: Text(l10n.t('Trust this device for 30 days')),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy ? null : _submitCode,
          child: _busy ? const _Spinner() : Text(l10n.t('Verify')),
        ),
      ];
    }

    final theme = Theme.of(context);
    return [
      if (_origin?.scheme == 'http')
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t(
                    'Not encrypted: this server uses plain HTTP. Use it only on a trusted local network.',
                  ),
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(
            value: false,
            label: Text(l10n.t('Password')),
            icon: const Icon(Icons.password),
          ),
          ButtonSegment(
            value: true,
            label: Text(l10n.t('API token')),
            icon: const Icon(Icons.key),
          ),
        ],
        selected: {_useToken},
        onSelectionChanged: (s) => setState(() {
          _useToken = s.first;
          _error = null;
        }),
      ),
      const SizedBox(height: 16),
      if (!_useToken) ...[
        TextField(
          controller: _email,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(
            labelText: l10n.t('Email'),
            prefixIcon: const Icon(Icons.mail_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(
            labelText: l10n.t('Password'),
            prefixIcon: const Icon(Icons.lock_outline_rounded),
          ),
          onSubmitted: (_) => _signInPassword(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _signInPassword,
          child: _busy ? const _Spinner() : Text(l10n.t('Sign in')),
        ),
      ] else ...[
        TextField(
          controller: _token,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: true,
          decoration: InputDecoration(
            labelText: l10n.t('API token'),
            hintText: 'ot_…',
            helperText: l10n.t('Settings → Integrations → API tokens'),
            prefixIcon: const Icon(Icons.key_rounded),
          ),
          onSubmitted: (_) => _signInToken(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _signInToken,
          child: _busy ? const _Spinner() : Text(l10n.t('Use token')),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
        onPressed: _busy
            ? null
            : () => setState(() {
                _info = null;
                _origin = null;
                _error = null;
              }),
        child: Text(l10n.t('Use another server')),
      ),
    ];
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 16,
    height: 16,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
