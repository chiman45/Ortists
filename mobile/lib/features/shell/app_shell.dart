import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/ort_icons.dart';
import '../../core/theme/tokens.dart';

/// One dock tab: its icon and its name (read by screen readers, shown on iOS).
typedef DockTab = ({OrtGlyph glyph, String label});

const dockTabs = <DockTab>[
  (glyph: OrtGlyph.feed, label: 'Feed'),
  (glyph: OrtGlyph.gallery, label: 'Gallery'),
  (glyph: OrtGlyph.create, label: 'Create'),
  (glyph: OrtGlyph.hiring, label: 'Hiring'),
  (glyph: OrtGlyph.profile, label: 'Profile'),
];

/// Bottom navigation: Feed · Gallery · Create (+) · Hiring · Profile, with the
/// website's own icons. On iPhone it is Apple's native tab bar (Liquid Glass on
/// iOS 26+) floating over the page; on Android it is the Ortists dock.
/// Switching tabs fades the new tab in with a slight rise.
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
  late final Animation<Offset> _rise = Tween(
    begin: const Offset(0, 0.015),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _tab, curve: Curves.easeOutCubic));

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

  void _select(int i) => widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final glass = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      // On iPhone the pages scroll on under the glass dock
      extendBody: glass,
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _rise, child: widget.shell),
      ),
      bottomNavigationBar: glass
          ? GlassDock(selected: widget.shell.currentIndex, onSelected: _select)
          : _OrtistsDock(selected: widget.shell.currentIndex, onSelected: _select),
    );
  }
}

/// Android (and tests): the Ortists dock with the website's icons.
class _OrtistsDock extends StatelessWidget {
  const _OrtistsDock({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: NavigationBar(
        selectedIndex: selected,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        height: 64,
        onDestinationSelected: onSelected,
        destinations: [
          for (final (i, tab) in dockTabs.indexed)
            if (i == AppShell.createIndex)
              NavigationDestination(
                icon: _CreateIcon(colors: c),
                label: tab.label,
              )
            else
              NavigationDestination(
                icon: OrtIcon(tab.glyph, color: c.text4),
                selectedIcon: _Pop(OrtIcon(tab.glyph, color: c.text1)),
                label: tab.label,
              ),
        ],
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
    alignment: Alignment.center,
    child: OrtIcon(OrtGlyph.create, color: colors.onInk, size: 22),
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

/// iPhone: Apple's own UITabBar in a platform view (see `GlassDock` in
/// ios/Runner/AppDelegate.swift). iOS draws the glass; Flutter keeps the
/// selected tab and the routing, and sends our icons over as pictures.
class GlassDock extends StatefulWidget {
  const GlassDock({super.key, required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  /// Room above the bar for the glass rim and the lifted selection lens,
  /// which iOS draws a few points outside the bar itself.
  static const overhang = 14.0;

  /// The bar's own height above the home indicator.
  static const barHeight = 62.0;

  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock> {
  static Future<List<Uint8List>>? _icons; // drawn once per app run
  List<Uint8List>? _pngs;
  MethodChannel? _channel;

  @override
  void initState() {
    super.initState();
    (_icons ??= Future.wait([for (final t in dockTabs) _glyphPng(t.glyph)])).then((pngs) {
      if (mounted) setState(() => _pngs = pngs);
    });
  }

  @override
  void didUpdateWidget(GlassDock old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _channel?.invokeMethod('update', {'selected': widget.selected});
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final pngs = _pngs;
    return SizedBox(
      height: GlassDock.barHeight + GlassDock.overhang + bottom,
      child: pngs == null
          ? null
          : UiKitView(
              viewType: 'ortists/glass_dock',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: {
                'tabs': [
                  for (final (i, t) in dockTabs.indexed) {'label': t.label, 'icon': pngs[i]},
                ],
                'selected': widget.selected,
                'tint': c.text1.toARGB32(),
                'unselected': c.text4.toARGB32(),
                'dark': Theme.of(context).brightness == Brightness.dark,
              },
              gestureRecognizers: {const Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
              onPlatformViewCreated: (id) {
                _channel = MethodChannel('ortists/glass_dock_$id')
                  ..setMethodCallHandler((call) async {
                    if (call.method == 'select' && call.arguments is int) widget.onSelected(call.arguments as int);
                  });
              },
            ),
    );
  }
}

/// One glyph as a black 26pt @3x PNG; iOS tints it as a template image.
Future<Uint8List> _glyphPng(OrtGlyph glyph, {double points = 26, double scale = 3}) async {
  final info = await vg.loadPicture(SvgStringLoader(glyph.svg.replaceAll('currentColor', '#000000')), null);
  final px = (points * scale).round();
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..scale(px / info.size.width, px / info.size.height)
    ..drawPicture(info.picture);
  info.picture.dispose();
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
