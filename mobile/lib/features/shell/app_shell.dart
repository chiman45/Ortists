import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/nav_icons.dart';
import '../../core/theme/tokens.dart';

/// Bottom navigation: Feed · Gallery · Create (+) · Hiring · Profile, with the
/// website's icons and labels (`src/components/layout/BottomNav.tsx`).
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const createIndex = 2;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          height: 76,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            const NavigationDestination(icon: NavIcon(NavGlyph.feed), label: 'Feed'),
            const NavigationDestination(icon: NavIcon(NavGlyph.gallery), label: 'Gallery'),
            NavigationDestination(
              icon: _CreateButton(colors: c),
              label: '',
            ),
            const NavigationDestination(icon: NavIcon(NavGlyph.hiring), label: 'Hiring'),
            const NavigationDestination(icon: NavIcon(NavGlyph.profile), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}

/// The off-white "+" tile in the middle of the bar, like the website's Create button.
class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.colors});
  final OrtistsColors colors;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Create post',
    child: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: colors.buyBg, borderRadius: BorderRadius.circular(Radii.card)),
      alignment: Alignment.center,
      child: NavIcon(NavGlyph.create, color: colors.buyText),
    ),
  );
}
