import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import 'tokens.dart';

/// Skeleton screens: grey shapes in the layout of the real content, with a
/// light sweeping across them while the data loads.
///
/// Wrap a whole skeleton in one [Shimmer] and draw its parts with [Bone].
/// The shimmer stops when the system asks for reduced motion.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const _base = Color(0x12FFFFFF), _light = Color(0x29FFFFFF);

  @override
  Widget build(BuildContext context) {
    // Bones paint solid white inside a shimmer; the mask gives them their colour
    final child = Semantics(
      label: 'Loading',
      child: ExcludeSemantics(child: _ShimmerScope(child: widget.child)),
    );
    return AnimatedBuilder(
      animation: _c,
      child: child,
      builder: (context, child) {
        // A soft band of light moving left to right across the bones
        final t = _c.value * 3 - 1;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => _c.isAnimating
              ? LinearGradient(
                  colors: const [_base, _light, _base],
                  stops: [t - 0.35, t, t + 0.35].map((s) => s.clamp(0.0, 1.0)).toList(),
                ).createShader(rect)
              : const LinearGradient(colors: [_base, _base]).createShader(rect),
          child: child,
        );
      },
    );
  }
}

class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required super.child});

  @override
  bool updateShouldNotify(_ShimmerScope oldWidget) => false;
}

/// One grey shape of a skeleton.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 12, this.radius = 6});

  const Bone.circle({super.key, required double size}) : width = size, height = size, radius = 999;

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: context.dependOnInheritedWidgetOfExactType<_ShimmerScope>() != null ? Colors.white : context.colors.subtle,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

// Varied tile heights so the masonry skeleton looks like real artwork
const _tileHeights = [210.0, 150.0, 170.0, 230.0, 190.0, 140.0, 220.0, 160.0];

/// Masonry grid of placeholder post cards, as a sliver.
class PostGridSkeleton extends StatelessWidget {
  const PostGridSkeleton({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) => SliverMasonryGrid.count(
    crossAxisCount: 2,
    mainAxisSpacing: Insets.md,
    crossAxisSpacing: Insets.md,
    childCount: count,
    itemBuilder: (_, i) => Shimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Bone(height: _tileHeights[i % _tileHeights.length], radius: Radii.art),
          const SizedBox(height: 8),
          const Row(
            children: [
              Bone.circle(size: 20),
              SizedBox(width: 6),
              Expanded(child: Bone(height: 10)),
              SizedBox(width: 24),
              Bone(width: 22, height: 10),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Full-page version of [PostGridSkeleton] (feed, search).
class FeedSkeleton extends StatelessWidget {
  const FeedSkeleton({super.key, this.header = true});

  final bool header;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: const NeverScrollableScrollPhysics(),
    slivers: [
      if (header)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.lg),
            child: Shimmer(
              child: Row(
                children: [
                  Bone(width: 70, height: 20),
                  Spacer(),
                  Bone(width: 52, height: 14),
                  SizedBox(width: Insets.lg),
                  Bone(width: 60, height: 14),
                ],
              ),
            ),
          ),
        ),
      const SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: Insets.md),
        sliver: PostGridSkeleton(count: 8),
      ),
    ],
  );
}

/// Rows of avatar + two lines (notifications, followers, artists, commissions).
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 8, this.avatarSize = 44, this.trailing = false, this.scrollable = true});

  final int count;

  /// 0 leaves the circle out (settings switches).
  final double avatarSize;

  /// Adds a small button shape on the right (Follow, Hire…).
  final bool trailing;

  /// False when the skeleton sits inside another scroll view.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final rows = Shimmer(
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
              child: Row(
                children: [
                  if (avatarSize > 0) ...[Bone.circle(size: avatarSize), const SizedBox(width: Insets.md)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Lines of slightly different length look more natural
                        FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: i.isEven ? 0.7 : 0.55, child: const Bone(height: 12)),
                        const SizedBox(height: 8),
                        FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: i.isEven ? 0.45 : 0.6, child: const Bone(height: 10)),
                      ],
                    ),
                  ),
                  if (trailing) ...[const SizedBox(width: Insets.md), const Bone(width: 72, height: 32, radius: 10)],
                ],
              ),
            ),
        ],
      ),
    );
    if (!scrollable) return rows;
    return ListView(
      // Scrollable so pull-to-refresh still works around it
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: Insets.sm),
      children: [rows],
    );
  }
}

/// Stacked rounded cards (cart, orders, order detail, checkout, project).
class CardsSkeleton extends StatelessWidget {
  const CardsSkeleton({super.key, this.heights = const [132, 88, 88], this.scrollable = true});

  final List<double> heights;

  /// False when the skeleton sits inside another scroll view.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final cards = Shimmer(
      child: Column(
        children: [
          for (final h in heights)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.md),
              child: Bone(height: h, radius: Radii.card),
            ),
        ],
      ),
    );
    if (!scrollable) return cards;
    return ListView(
      // Scrollable so pull-to-refresh still works around it
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Insets.lg),
      children: [cards],
    );
  }
}

/// Placeholder for a post page: the artwork, the action row, the artist, the text.
class PostDetailSkeleton extends StatelessWidget {
  const PostDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    children: const [
      Shimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Bone(height: 360, radius: 0),
            Padding(
              padding: EdgeInsets.all(Insets.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Bone.circle(size: 40),
                      SizedBox(width: Insets.sm),
                      Bone.circle(size: 40),
                      SizedBox(width: Insets.sm),
                      Bone.circle(size: 40),
                      Spacer(),
                      Bone.circle(size: 40),
                    ],
                  ),
                  SizedBox(height: Insets.lg),
                  Row(
                    children: [
                      Bone.circle(size: 40),
                      SizedBox(width: Insets.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Bone(width: 130, height: 12),
                            SizedBox(height: 6),
                            Bone(width: 80, height: 10),
                          ],
                        ),
                      ),
                      Bone(width: 80, height: 34, radius: 10),
                    ],
                  ),
                  SizedBox(height: Insets.xl),
                  Bone(width: 220, height: 20),
                  SizedBox(height: Insets.md),
                  Bone(height: 11),
                  SizedBox(height: 8),
                  Bone(height: 11),
                  SizedBox(height: 8),
                  Bone(width: 180, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Placeholder for a profile page: banner, avatar, name, stats, then posts.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const CustomScrollView(
    physics: NeverScrollableScrollPhysics(),
    slivers: [
      SliverToBoxAdapter(
        child: Shimmer(
          child: Column(
            children: [
              SizedBox(
                height: 164,
                child: Stack(
                  children: [
                    Bone(height: 120, radius: 0),
                    Positioned(left: Insets.lg, bottom: 0, child: Bone.circle(size: 82)),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.all(Insets.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Bone(width: 160, height: 18),
                    SizedBox(height: 8),
                    Bone(width: 100, height: 12),
                    SizedBox(height: Insets.lg),
                    Bone(height: 11),
                    SizedBox(height: 8),
                    Bone(width: 200, height: 11),
                    SizedBox(height: Insets.lg),
                    Row(
                      children: [
                        Bone(width: 60, height: 28),
                        SizedBox(width: Insets.xl),
                        Bone(width: 60, height: 28),
                        SizedBox(width: Insets.xl),
                        Bone(width: 60, height: 28),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: Insets.md),
        sliver: PostGridSkeleton(count: 4),
      ),
    ],
  );
}

/// Chat bubbles on alternating sides.
class ChatSkeleton extends StatelessWidget {
  const ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const widths = [180.0, 120.0, 220.0, 150.0, 200.0];
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Insets.lg),
      children: [
        Shimmer(
          child: Column(
            children: [
              for (var i = 0; i < widths.length; i++)
                Align(
                  alignment: i.isEven ? Alignment.centerLeft : Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: Insets.md),
                    child: Bone(width: widths[i], height: i == 2 ? 56 : 38, radius: 14),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Label + field rows (account, address, settings, edit post).
class FormSkeleton extends StatelessWidget {
  const FormSkeleton({super.key, this.fields = 4});

  final int fields;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(Insets.lg),
    children: [
      Shimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < fields; i++) ...[
              const Bone(width: 90, height: 11),
              const SizedBox(height: 8),
              const Bone(height: 46, radius: Radii.input),
              const SizedBox(height: Insets.lg),
            ],
          ],
        ),
      ),
    ],
  );
}
