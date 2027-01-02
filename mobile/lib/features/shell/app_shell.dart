import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';

/// Bottom navigation: Feed · Gallery · Create (+) · Hiring · Profile.
/// Switching tabs fades the new tab in with a slight rise, and the chosen
/// icon pops, so the dock feels like one surface instead of a hard cut.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const createIndex = 2;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with SingleTickerProviderStateMixin {
  late final AnimationController _tab = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _tab, curve: Curves.easeOut);
  late final Animation<Offset> _rise = Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(
    CurvedAnimation(parent: _tab, curve: Curves.easeOutCubic),
  );

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    if (old.shell.currentIndex != widget.shell.currentIndex) _tab.forward(from: 0);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shell = widget.shell;
    return Scaffold(
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _rise, child: shell),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
          height: 64,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: _Pop(Icon(Icons.home_rounded)),
              label: 'Feed',
            ),
            const NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: _Pop(Icon(Icons.storefront_rounded)),
              label: 'Gallery',
            ),
            NavigationDestination(
              icon: _CreateIcon(colors: c),
              label: 'Create',
            ),
            const NavigationDestination(
              icon: Icon(Icons.work_outline_rounded),
              selectedIcon: _Pop(Icon(Icons.work_rounded)),
              label: 'Hiring',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: _Pop(Icon(Icons.person_rounded)),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

/// The off-white "+" in the middle of the bar, like the website's Create button.
class _CreateIcon extends StatelessWidget {
  const _CreateIcon({required this.colors});
  final OrtistsColors colors;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(color: colors.ink, borderRadius: BorderRadius.circular(Radii.button)),
    child: Icon(Icons.add_rounded, color: colors.onInk),
  );
}

/// The selected dock icon springs up a little when its tab is chosen.
class _Pop extends StatelessWidget {
  const _Pop(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.75, end: 1),
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: child,
  );
}
