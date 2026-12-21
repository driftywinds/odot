import 'package:material_ui/material_ui.dart';

/// Floating bars clear the full speed dial, even its invisible actions.
/// Let Scaffold place Undo above navigation and lift the add button instead.
SnackBar taskUndoBar(String message, VoidCallback undo) => SnackBar(
  behavior: SnackBarBehavior.fixed,
  content: Text(message),
  action: SnackBarAction(label: 'Undo', onPressed: undo),
);
