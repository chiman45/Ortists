import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/post.dart';
import '../providers/feed_providers.dart';
import '../widgets/post_card.dart';

enum _Tab { latest, popular }

/// Home feed: newest posts first (Latest) or most liked first (Popular), in a
/// two-column masonry grid. Pull down to refresh; more load as you scroll.
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _scroll = ScrollController();
  _Tab _tab = _Tab.latest;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) ref.read(feedProvider.notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final feed = ref.watch(feedProvider);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Insets.lg,
        title: Image.asset('assets/images/ortists-badge.png', width: 32, height: 32, semanticLabel: 'Ortists'),
        actions: [
          // Same quiet search field-button as the website header.
          Padding(
            padding: const EdgeInsets.only(right: Insets.lg),
            child: Material(
              color: c.subtle,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.ui),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                key: const Key('open-search'),
                borderRadius: BorderRadius.circular(Radii.ui),
                onTap: () => context.push(Routes.search),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.sm),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 18, color: c.text4, semanticLabel: 'Search'),
                      const SizedBox(width: Insets.sm),
                      Text('Search', style: OrtistsType.small.copyWith(color: c.text4)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: feed.when(
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Message(
          icon: Icons.cloud_off_rounded,
          text: e is ApiException ? e.message : 'Could not load the feed.',
          action: SecondaryButton(label: 'Try again', onPressed: () => ref.invalidate(feedProvider)),
        ),
        data: (state) {
          // Latest keeps the server order; Popular sorts what is loaded by likes
          final posts = _tab == _Tab.latest
              ? state.posts
              : ([...state.posts]..sort((a, b) => b.likesCount.compareTo(a.likesCount)));
          return RefreshIndicator(
            color: c.text1,
            backgroundColor: c.raised,
            onRefresh: () => ref.refresh(feedProvider.future),
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Feed', style: OrtistsType.h3.copyWith(fontSize: 22)),
                        const Spacer(),
                        _tabButton('Latest', _Tab.latest),
                        const SizedBox(width: Insets.lg),
                        _tabButton('Popular', _Tab.popular),
                      ],
                    ),
                  ),
                ),
                if (posts.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Message(
                      icon: Icons.palette_outlined,
                      text: 'No artwork yet. Be the first to post!',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                    sliver: PostGrid(posts: posts),
                  ),
                SliverToBoxAdapter(child: _footer(state)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tabButton(String label, _Tab tab) {
    final c = context.colors;
    final on = _tab == tab;
    // Website feed tabs: text in ink when current, with a 2px ink underline.
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        key: Key('tab-$label'),
        onTap: () => setState(() => _tab = tab),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: IntrinsicWidth(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: OrtistsType.small.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: on ? c.text1 : c.text5,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedOpacity(
                  opacity: on ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(color: c.text1, borderRadius: BorderRadius.circular(Radii.pill)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(FeedState state) {
    final c = context.colors;
    if (state.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.all(Insets.lg),
        child: Column(
          children: [
            Text(state.loadMoreError!, style: OrtistsType.small.copyWith(color: c.text4)),
            TextButton(
              onPressed: () => ref.read(feedProvider.notifier).loadMore(),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (state.loadingMore) {
      return Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: Insets.sm),
            Text('Loading more work', style: OrtistsType.small.copyWith(color: c.text5)),
          ],
        ),
      );
    }
    return const SizedBox(height: Insets.xl);
  }
}

/// Two-column masonry grid of posts (a sliver). Tapping a card opens the post.
class PostGrid extends StatelessWidget {
  const PostGrid({super.key, required this.posts});

  final List<Post> posts;

  @override
  Widget build(BuildContext context) => SliverMasonryGrid.count(
    crossAxisCount: 2,
    mainAxisSpacing: Insets.xl,
    crossAxisSpacing: Insets.md,
    childCount: posts.length,
    itemBuilder: (context, i) => PostCard(
      key: ValueKey(posts[i].id),
      post: posts[i],
      onTap: () => context.push(Routes.post(posts[i].id)),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: c.text5),
            const SizedBox(height: Insets.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: OrtistsType.body.copyWith(color: c.text3),
            ),
            if (action != null) ...[const SizedBox(height: Insets.lg), action!],
          ],
        ),
      ),
    );
  }
}
