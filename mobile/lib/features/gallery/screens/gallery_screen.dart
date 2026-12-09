import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/post.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/widgets/post_card.dart' show Avatar;
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import '../widgets/buy_style.dart';

enum _Sort {
  featured('Featured'),
  newest('Newest'),
  liked('Most liked'),
  priceAsc('Price: Low to High'),
  priceDesc('Price: High to Low');

  const _Sort(this.label);
  final String label;
}

int _time(Post p) => p.createdAt?.millisecondsSinceEpoch ?? 0;

/// The shop: artworks for sale (website `/gallery`). Category chips, the
/// most-liked work as a hero, three featured works, then everything on view.
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  static const _all = 'All';
  String _category = _all;
  _Sort _sort = _Sort.featured;

  void _open(Post p) => context.push(Routes.post(p.id));

  void _openCart() {
    if (!requireLogin(context, ref, action: 'see your cart')) return;
    context.push('/cart');
  }

  Future<void> _refresh() async {
    ref.invalidate(galleryPostsProvider);
    await settle(ref.read(galleryPostsProvider.future));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final async = ref.watch(galleryPostsProvider);
    final posts = async.value;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('Gallery', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          _CartButton(count: ref.watch(cartCountProvider), onTap: _openCart),
          const SizedBox(width: Insets.xs),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: c.accent,
        child: posts == null
            ? (async.hasError && !async.isLoading
                  ? _scrollable(
                      PageMessage(
                        icon: Icons.cloud_off_rounded,
                        title: "Couldn't load the gallery",
                        body: async.error is ApiException
                            ? (async.error! as ApiException).message
                            : 'Something went wrong. Please try again.',
                        action: SecondaryButton(label: 'Try again', onPressed: _refresh),
                      ),
                    )
                  : const _LoadingGrid())
            : posts.isEmpty
            ? _scrollable(
                const PageMessage(
                  icon: Icons.palette_outlined,
                  title: 'No artworks listed yet',
                  body: 'Gallery posts from artists will appear here.',
                ),
              )
            : _content(posts),
      ),
    );
  }

  /// Keeps pull-to-refresh working for the short full-page states.
  Widget _scrollable(Widget child) => LayoutBuilder(
    builder: (_, box) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: SizedBox(height: box.maxHeight, child: child),
    ),
  );

  Widget _content(List<Post> posts) {
    final c = context.colors;
    final categories = [
      _all,
      ...{for (final p in posts) ?p.displayCategory}.toList()..sort(),
    ];
    final category = categories.contains(_category) ? _category : _all;
    final filtering = category != _all || _sort != _Sort.featured;

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: _FilterRow(
          categories: categories,
          active: category,
          sort: _sort,
          onCategory: (v) => setState(() => _category = v),
          onSort: (v) => setState(() => _sort = v),
        ),
      ),
    ];

    if (filtering) {
      final list = [
        for (final p in posts)
          if (category == _all || p.displayCategory == category) p,
      ];
      const inf = 1 << 62;
      switch (_sort) {
        // Works without a price sort last in both price orders
        case _Sort.priceAsc:
          list.sort((a, b) => (buyerPriceAmount(a.price) ?? inf).compareTo(buyerPriceAmount(b.price) ?? inf));
        case _Sort.priceDesc:
          list.sort(
            (a, b) => (buyerPriceAmount(b.price) ?? -inf).compareTo(buyerPriceAmount(a.price) ?? -inf),
          );
        case _Sort.liked:
          list.sort((a, b) => b.likesCount.compareTo(a.likesCount));
        case _Sort.newest:
          list.sort((a, b) => _time(b).compareTo(_time(a)));
        case _Sort.featured:
          break;
      }
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.md),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Insets.md,
              runSpacing: Insets.xs,
              children: [
                Text(
                  '${list.length} result${list.length == 1 ? '' : 's'}'
                  '${category != _all ? ' in $category' : ''}',
                  style: TextStyle(color: c.text5, fontSize: 14),
                ),
                if (_sort != _Sort.featured)
                  Text(
                    'Sorted by ${_sort.label}',
                    style: TextStyle(color: c.accentText, fontSize: 12, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
          ),
        ),
      );
      slivers.add(_grid(list));
    } else {
      // Featured slots go to the most-liked works (newest wins ties); the rest stay newest-first
      final ranked = [...posts]
        ..sort((a, b) {
          final byLikes = b.likesCount.compareTo(a.likesCount);
          return byLikes != 0 ? byLikes : _time(b).compareTo(_time(a));
        });
      final hero = ranked.first;
      final featured = posts.length >= 4 ? ranked.sublist(1, 4) : const <Post>[];
      final shown = {hero.id, for (final p in featured) p.id};
      final rest = [
        for (final p in posts)
          if (!shown.contains(p.id)) p,
      ];

      slivers.add(
        SliverToBoxAdapter(
          child: _Hero(post: hero, onTap: () => _open(hero)),
        ),
      );
      if (featured.length == 3) {
        slivers.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, 0),
              child: Column(
                children: [
                  _FeatureCard(post: featured[0], height: 240, large: true, onTap: () => _open(featured[0])),
                  const SizedBox(height: Insets.md),
                  Row(
                    children: [
                      for (final (i, p) in featured.sublist(1).indexed) ...[
                        if (i > 0) const SizedBox(width: Insets.md),
                        Expanded(
                          child: _FeatureCard(post: p, height: 170, onTap: () => _open(p)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (rest.isNotEmpty) {
        slivers.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xxl, Insets.lg, Insets.lg),
              child: Text(
                'ON VIEW',
                style: TextStyle(color: c.text5, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2),
              ),
            ),
          ),
        );
        slivers.add(_grid(rest));
      }
    }

    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: Insets.xxl)));
    return CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: slivers);
  }

  Widget _grid(List<Post> posts) {
    if (posts.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 64),
          child: PageMessage(
            icon: Icons.palette_outlined,
            title: 'No artworks found',
            body: 'Try a different category',
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
      sliver: SliverMasonryGrid.count(
        crossAxisCount: 2,
        crossAxisSpacing: Insets.lg,
        mainAxisSpacing: Insets.xl,
        childCount: posts.length,
        itemBuilder: (_, i) => _ArtCard(post: posts[i], onTap: () => _open(posts[i])),
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      onPressed: onTap,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      tooltip: count == 0 ? 'Cart' : 'Cart, $count ${count == 1 ? 'artwork' : 'artworks'}',
      icon: Badge(
        isLabelVisible: count > 0,
        backgroundColor: c.accent,
        textColor: Colors.white,
        label: Text('$count'),
        child: const Icon(Icons.shopping_cart_outlined),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.categories,
    required this.active,
    required this.sort,
    required this.onCategory,
    required this.onSort,
  });

  final List<String> categories;
  final String active;
  final _Sort sort;
  final ValueChanged<String> onCategory;
  final ValueChanged<_Sort> onSort;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sorted = sort != _Sort.featured;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: 2),
              child: Row(
                children: [
                  for (final cat in categories)
                    Semantics(
                      button: true,
                      selected: cat == active,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onCategory(cat),
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                gradient: cat == active ? c.primaryGradient : null,
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: cat == active ? Colors.white : c.text4,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          PopupMenuButton<_Sort>(
            tooltip: 'Sort',
            initialValue: sort,
            onSelected: onSort,
            color: const Color(0xFF1C1C1C),
            constraints: const BoxConstraints(minWidth: 200),
            icon: Icon(Icons.tune_rounded, size: 18, color: sorted ? c.accentText : c.text4),
            itemBuilder: (_) => [
              for (final s in _Sort.values)
                PopupMenuItem(
                  value: s,
                  height: 44,
                  child: Text(
                    s.label,
                    style: TextStyle(color: s == sort ? c.accentText : c.text2, fontSize: 13),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PricePill extends StatelessWidget {
  const _PricePill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
    ),
    child: Text(
      label,
      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

class _Scrim extends StatelessWidget {
  const _Scrim({this.strength = 0.78});

  final double strength;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          stops: const [0, 0.6],
          colors: [
            Colors.black.withValues(alpha: strength),
            Colors.transparent,
          ],
        ),
      ),
    ),
  );
}

class _Likes extends StatelessWidget {
  const _Likes(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final col = Colors.white.withValues(alpha: 0.45);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.favorite_border_rounded, size: 11, color: col),
        const SizedBox(width: 4),
        Text('$count', style: TextStyle(color: col, fontSize: 11)),
      ],
    );
  }
}

/// The most-liked work, full width.
class _Hero extends StatelessWidget {
  const _Hero({required this.post, required this.onTap});

  final Post post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = buyerPriceLabel(post.price);
    final category = post.displayCategory;
    return Semantics(
      button: true,
      label: 'Featured work: ${post.title} by ${post.authorName}${price == null ? '' : ', $price'}',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          height: 400,
          child: Stack(
            children: [
              Positioned.fill(child: ArtThumb(url: coverImage(post), radius: 0)),
              const _Scrim(strength: 0.85),
              Positioned(
                top: 20,
                left: 20,
                // Dark pill so the label stays readable on light artwork
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                  child: const Text(
                    'FEATURED WORK',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 22,
                child: ExcludeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              post.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Avatar(url: post.authorAvatar, size: 20),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    post.authorName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            _Likes(post.likesCount),
                          ],
                        ),
                      ),
                      const SizedBox(width: Insets.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (price != null)
                            Text(
                              price,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          if (category != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                category,
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 11),
                              ),
                            ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(Radii.pill),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'View Work',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Icon(Icons.arrow_forward_rounded, size: 12, color: Colors.white),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Featured work: image with the title, artist and price over it.
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.post, required this.height, required this.onTap, this.large = false});

  final Post post;
  final double height;
  final VoidCallback onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final price = buyerPriceLabel(post.price);
    final pad = large ? 16.0 : 12.0;
    return Semantics(
      button: true,
      label: '${post.title} by ${post.authorName}${price == null ? '' : ', $price'}',
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.card),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(child: ArtThumb(url: coverImage(post), radius: 0)),
                const _Scrim(),
                Positioned(
                  left: pad,
                  right: pad,
                  bottom: pad,
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (price != null && !large) ...[_PricePill(price), const SizedBox(height: 6)],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                post.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: large ? 14 : 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (price != null && large) ...[const SizedBox(width: 8), _PricePill(price)],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          post.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: large ? 11 : 10,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _Likes(post.likesCount),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Portrait card of the "On view" grid: image, title, artist, buyer price.
class _ArtCard extends StatelessWidget {
  const _ArtCard({required this.post, required this.onTap});

  final Post post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final price = buyerPriceLabel(post.price);
    return Semantics(
      button: true,
      label: '${post.title} by ${post.authorName}${price == null ? '' : ', $price'}',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 3 / 4,
                child: Stack(
                  children: [
                    Positioned.fill(child: ArtThumb(url: coverImage(post), radius: 12)),
                    if (price != null) Positioned(right: 10, bottom: 10, child: _PricePill(price)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                post.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text1, fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Avatar(url: post.authorAvatar, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      post.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text3, fontSize: 11),
                    ),
                  ),
                ],
              ),
              if (price != null) ...[
                const SizedBox(height: 4),
                Text(
                  price,
                  style: TextStyle(color: c.text2, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingGrid extends StatelessWidget {
  const _LoadingGrid();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GridView.count(
      padding: const EdgeInsets.all(Insets.lg),
      crossAxisCount: 2,
      crossAxisSpacing: Insets.lg,
      mainAxisSpacing: Insets.xl,
      childAspectRatio: 3 / 4,
      children: [
        for (var i = 0; i < 6; i++)
          DecoratedBox(
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(12)),
          ),
      ],
    );
  }
}
