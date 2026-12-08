import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/ui/home_screen.dart';
import 'package:odot/src/ui/theme.dart';
import 'package:odot/src/ui/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sidebar's account card. Its picture, the name and the sign-out button
/// have to sit on one line, the picture centred on the same column as every
/// other row's icon, and the name starting where a row's title starts.
void main() {
  testWidgets('the account picture lines up with the sidebar icons', (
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
    // The drawer animates and the picture loads off-screen; awaiting the settle
    // lets the image attempt finish (see `docs/testing.md`).
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    final avatar = find.byType(AccountAvatar);
    expect(avatar, findsOneWidget);
    final avatarBox = tester.getRect(avatar);

    // Measurement while the geometry is settled: report every box that decides
    // the column, so a mismatch names the culprit instead of a number.
    final drawerRect = tester.getRect(find.byType(Drawer));
    final searchTile = tester.getRect(
      find.ancestor(
        of: find.byIcon(Icons.search),
        matching: find.byType(ListTile),
      ),
    );
    final nameRect = tester.getRect(find.text('Signed in'));
    // ignore: avoid_print
    print(
      'GEOMETRY drawer=$drawerRect avatar=$avatarBox '
      'searchTile=$searchTile '
      'searchIcon=${tester.getRect(find.byIcon(Icons.search))} '
      'signOut=${tester.getRect(find.byTooltip('Sign out'))} '
      'name=$nameRect',
    );

    // A destination row: 12 px drawer inset + 16 px tile padding + a 24 px icon
    // box, so its icon centres on 40. The 32 px picture is placed to centre on
    // the same 40.
    // Search is the first destination row and has no selected-state icon swap.
    final destinationIcon = tester.getRect(find.byIcon(Icons.search));
    expect(
      avatarBox.center.dx,
      closeTo(destinationIcon.center.dx, 1),
      reason: 'the picture is not centred on the icons column',
    );

    // The sign-out button shares the picture's centre line.
    final signOut = find.byTooltip('Sign out');
    if (signOut.evaluate().isNotEmpty) {
      final buttonBox = tester.getRect(signOut);
      expect(
        avatarBox.center.dy,
        closeTo(buttonBox.center.dy, 1),
        reason: 'the picture and the sign-out button are not on one line',
      );
    }

    // The name starts where a row's title starts: clear of the picture, never
    // touching it.
    final name = find.text('Signed in');
    expect(name, findsOneWidget);
    expect(
      tester.getRect(name).left,
      greaterThan(avatarBox.right + 8),
      reason: 'the name is too close to the picture',
    );
  });
}
