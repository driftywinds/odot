import 'package:material_ui/material_ui.dart';

import '../../i18n/catalog.dart' as l10n;

/// The bottom-right add button. Tapping it fans out two actions above it, New
/// note and New task; tapping again (or the scrim the host draws) folds it away.
/// The host owns [open] so it can dim the page and close on back.
class SpeedDialFab extends StatelessWidget {
  const SpeedDialFab({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onNewTask,
    required this.onNewNote,
    required this.noteLabel,
    required this.taskLabel,
  });

  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onNewTask;
  final VoidCallback onNewNote;

  final String noteLabel;
  final String taskLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Reveal(
          open: open,
          child: FloatingActionButton.extended(
            heroTag: null,
            onPressed: onNewNote,
            icon: const Icon(Icons.edit_note_rounded),
            label: Text(noteLabel),
            backgroundColor: scheme.secondaryContainer,
            foregroundColor: scheme.onSecondaryContainer,
          ),
        ),
        const SizedBox(height: 12),
        _Reveal(
          open: open,
          child: FloatingActionButton.extended(
            heroTag: null,
            onPressed: onNewTask,
            icon: const Icon(Icons.check_rounded),
            label: Text(taskLabel),
            backgroundColor: scheme.secondaryContainer,
            foregroundColor: scheme.onSecondaryContainer,
          ),
        ),
        const SizedBox(height: 16),
        FloatingActionButton(
          heroTag: null,
          tooltip: open ? l10n.t('Close') : taskLabel,
          onPressed: onToggle,
          child: AnimatedRotation(
            turns: open ? 0.125 : 0,
            duration: const Duration(milliseconds: 180),
            child: const Icon(Icons.add_rounded, size: 28),
          ),
        ),
      ],
    );
  }
}

/// Fades and lifts its child in; while closed it takes no taps and is hidden
/// from screen readers.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(
      excluding: !open,
      child: IgnorePointer(
        ignoring: !open,
        child: ExcludeSemantics(
          excluding: !open,
          child: AnimatedSlide(
            offset: open ? Offset.zero : const Offset(0, 0.5),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
