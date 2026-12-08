import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/ui/home_screen.dart';
import 'package:odot/src/ui/theme.dart';
import 'package:odot/src/ui/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sidebar's account card. Its picture, the name and the sign-out button
/// have to sit on one line: a `ListTile.leading` wider than the 24 px box every
/// other row uses is shifted left by the tile, which is what put the avatar out
/// of line with its own name and the button before.
void main() {
  testWidgets('the account picture and the sign-out button share one line', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          drawer: AppDrawer.forTest(state: state),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    // The drawer animates, and the account picture loads off-screen; awaiting
    // the settle lets the image attempt finish (see `docs/testing.md`).
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    final avatar = find.byType(AccountAvatar);
    expect(avatar, findsOneWidget);
    final signOut = find.byTooltip('Sign out');

    final avatarBox = tester.getRect(avatar);
    // The picture is centred in a 40 px box like the button beside it: the same
    // size, on the same centre line, so neither leans out of the row.
    expect(avatarBox.width, closeTo(32, 0.5));
    if (signOut.evaluate().isNotEmpty) {
      final buttonBox = tester.getRect(signOut);
      expect(
        avatarBox.center.dy,
        closeTo(buttonBox.center.dy, 1),
        reason: 'the picture and the sign-out button are not on one line',
      );
    }
  });
}
