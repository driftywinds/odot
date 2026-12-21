import 'package:material_ui/material_ui.dart';

import '../../i18n/catalog.dart' as l10n;

/// Floating bars clear the full speed dial, even its invisible actions.
/// Let Scaffold place Undo above navigation and lift the add button instead.
SnackBar taskUndoBar(String message, VoidCallback undo) => SnackBar(
  behavior: SnackBarBehavior.fixed,
  content: Text(message),
  action: SnackBarAction(label: l10n.t('Undo'), onPressed: undo),
);
