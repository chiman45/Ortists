import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The opening animation shown over the app on a cold start:
/// the colour ring paints itself in with a brush sweep, "Ortists" writes
/// itself across the middle, a shine passes over, the tagline spreads in,
/// then the logo zooms towards you and fades into the app underneath.
///
/// The app loads behind it the whole time, so the splash adds no waiting.
/// Tap to skip.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

// Timeline (ms). Everything runs on one controller, so there are no timers.
const _total = 2400;
const _introEnd = 1700; // ring, writing, shine, tagline
const _exitStart = 2000; // a short hold, then zoom and fade out

Interval _at(int fromMs, int toMs, [Curve curve = Curves.linear]) =>
    Interval(fromMs / _total, toMs / _total, curve: curve);

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _total),
  );
  late bool _done = !widget.enabled;

  // Phases of the timeline
  late final _glow = CurvedAnimation(parent: _c, curve: _at(0, 900, Curves.easeOut));
  late final _paint = CurvedAnimation(parent: _c, curve: _at(80, 950, Curves.easeInOutCubic));
  late final _settle = CurvedAnimation(parent: _c, curve: _at(0, 1050, Curves.easeOutBack));
  late final _write = CurvedAnimation(parent: _c, curve: _at(750, 1400, Curves.easeInOut));
  late final _shine = CurvedAnimation(parent: _c, curve: _at(1250, _introEnd, Curves.easeInOut));
  late final _tagline = CurvedAnimation(parent: _c, curve: _at(1200, _introEnd + 100, Curves.easeOutCubic));
  late final _exit = CurvedAnimation(parent: _c, curve: _at(_exitStart, _total, Curves.easeInCubic));

  @override
  void initState() {
    super.initState();
    if (_done) return;
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _done = true);
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _skip() {
    if (_c.value < _exitStart / _total) _c.forward(from: _exitStart / _total);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => IgnorePointer(
              // Let the app take touches as soon as the splash starts leaving
              ignoring: _exit.value > 0,
              child: Opacity(
                opacity: 1 - _exit.value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _skip,
                  child: _frame(context),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _frame(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final logo = math.min(size.width * 0.62, 280.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: const Color(0xFF161513),
        child: Semantics(
          label: 'Ortists',
          child: Center(
            child: Transform.scale(
              scale: 1 + _exit.value * 0.6,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: logo,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [_glowLayer(logo), _ring(logo), _wordmark(logo)],
                    ),
                  ),
                  SizedBox(height: logo * 0.16),
                  _taglineText(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // The ring itself, blurred, behind the ring: a glow in the logo's own colours
  Widget _glowLayer(double logo) {
    final breathe = 1 + 0.06 * math.sin(_c.value * math.pi * 2);
    return Transform.scale(
      scale: 1.05 * breathe,
      child: Opacity(
        opacity: 0.55 * _glow.value * _paint.value,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: logo * 0.12, sigmaY: logo * 0.12, tileMode: TileMode.decal),
          child: Image.asset('assets/images/ortists_ring.png', width: logo, height: logo),
        ),
      ),
    );
  }

  // The ring paints itself clockwise from the top while turning into place
  Widget _ring(double logo) {
    final p = _paint.value;
    Widget ring = Image.asset('assets/images/ortists_ring.png', width: logo, height: logo, excludeFromSemantics: true);
    if (p < 1) {
      ring = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => SweepGradient(
          colors: const [Colors.white, Colors.white, Colors.transparent, Colors.transparent],
          // A soft leading edge, like wet paint
          stops: [0, p, math.min(p + 0.08, 1), 1],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect),
        child: ring,
      );
    }
    // A band of light sliding across the finished ring
    final s = _shine.value;
    if (s > 0 && s < 1) {
      final t = -0.4 + s * 1.8;
      ring = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [Color(0x00FFFFFF), Color(0x73FFFFFF), Color(0x00FFFFFF)],
          stops: [t - 0.12, t, t + 0.12].map((v) => v.clamp(0.0, 1.0)).toList(),
        ).createShader(rect),
        child: ring,
      );
    }
    return Transform.rotate(
      angle: (1 - _settle.value) * -0.9,
      child: Transform.scale(scale: 0.78 + 0.22 * _settle.value, child: ring),
    );
  }

  // "Ortists" writes itself from left to right, as if by hand
  Widget _wordmark(double logo) {
    final q = _write.value;
    if (q <= 0) return const SizedBox.shrink();
    Widget mark = Image.asset('assets/images/ortists_wordmark.png', width: logo * 0.6, excludeFromSemantics: true);
    if (q < 1) {
      mark = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          colors: const [Colors.white, Colors.white, Colors.transparent, Colors.transparent],
          stops: [0, q, math.min(q + 0.1, 1), 1],
        ).createShader(rect),
        child: mark,
      );
    }
    return Transform.translate(offset: Offset(0, (1 - q) * 6), child: mark);
  }

  // The tagline fades up with its letters closing in
  Widget _taglineText() {
    final t = _tagline.value;
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(0, (1 - t) * 10),
        child: Text(
          'ART & ARTISTS COMMUNITY',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            color: const Color(0x99EFE9DE),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 4 + (1 - t) * 6,
          ),
        ),
      ),
    );
  }
}
