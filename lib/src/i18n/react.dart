// The widgets of the message layer, ported from `web/src/lib/i18n/react.ts` at
// OpenTodo v1.17.2: in Flutter the languages are pages of a small notifier
// instead of hooks.
import 'package:flutter/widgets.dart';

import 'catalog.dart';

/// Rebuilds [builder] when the interface language changes, so a screen follows
/// the language the moment it is switched instead of after a restart.
class T extends StatelessWidget {
  const T(this.builder, {super.key});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: languageVersion,
    builder: (context, _, _) => builder(context),
  );
}
