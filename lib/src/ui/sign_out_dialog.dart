import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../i18n/catalog.dart' as l10n;

/// Confirms a sign-out that would strand queued edits. The DB keeps them, but a
/// different account cannot see or send them, so the person must choose.
Future<bool> confirmSignOut(BuildContext context, AppState state) async {
  final pending = state.pending;
  if (pending == 0) return true;
  final count = pending == 1 ? '1 change has' : '$pending changes have';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.t('Unsynced changes')),
      content: Text(
        '$count not reached the server yet. Sync first, or sign out anyway; '
        'the changes stay on this device but will not reach another account.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.t('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.t('Sign out anyway')),
        ),
      ],
    ),
  );
  return ok == true;
}
