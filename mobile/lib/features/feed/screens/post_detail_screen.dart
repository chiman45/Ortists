import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/router.dart';
import '../../create/screens/edit_post_screen.dart';
import '../../gallery/widgets/buy_block.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/ort_icons.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../core/widgets/image_viewer.dart';
import '../../../data/models/comment.dart';
import '../../../data/models/post.dart';
import '../../../data/repositories/post_repository.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../profile/providers/profile_providers.dart';
import '../providers/feed_providers.dart';
import '../widgets/post_card.dart';
import '../widgets/post_slides.dart';
import '../wall_preview.dart';
import '../widgets/reaction_button.dart';
import 'feed_screen.dart';
import '../../../app/navigation.dart';

/// One artwork: image, reactions, save, share, the artist with Follow,
/// details, comments, and "More like this". Guests can read everything.
class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _commentFocus = FocusNode();
  final _comment = TextEditingController();
  bool? _saved; // null until the user taps (then it overrides the loaded value)

  @override
  void dispose() {
    _commentFocus.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _snack(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _toggleSave(bool current) async {
    if (!requireLogin(context, ref, action: 'save artwork')) return;
    setState(() => _saved = !current);
    try {
      await ref.read(postRepositoryProvider).setSaved(widget.postId, saved: !current);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saved = current);
      _snack(e.message);
    }
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    if (!requireLogin(context, ref, action: 'comment')) return;
    // The comment appears straight away; if it fails the text comes back to the box
    _comment.clear();
    _commentFocus.unfocus();
    setState(() {}); // the send button greys out
    try {
      await ref.read(commentsProvider(widget.postId).notifier).add(text);
    } on ApiException catch (e) {
      if (mounted) {
        if (_comment.text.isEmpty) _comment.text = text;
        _snack(e.message);
      }
    }
  }

  /// The pictures full screen, followed by the artwork on the walls of the
  /// rooms in `assets/rooms/`. [index] past the pictures opens a room.
  Future<void> _openViewer(Post post, int index) async {
    final rooms = await loadRooms();
    if (!mounted) return;
    final art = post.images.first;
    openImageGallery(
      context,
      post.images,
      initialIndex: index,
      title: post.title,
      extras: [
        for (final room in rooms)
          (
            title: 'On the wall · ${room.label}',
            caption: wallCaption(post.dimensions),
            child: WallPreview(room: room, artUrl: art, dimensions: post.dimensions),
          ),
      ],
    );
  }

  void _share(Post post) => SharePlus.instance.share(
    ShareParams(
      uri: Uri.parse('${Env.siteUrl}/feed/${post.id}'),
      subject: '${post.title} by ${post.authorName} on Ortists',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final detail = ref.watch(postDetailProvider(widget.postId));
    final mine = detail.value != null && detail.value!.post.userId == ref.watch(viewerIdProvider);
    final top = MediaQuery.paddingOf(context).top;
    // No top bar: the artwork runs up to the status bar and Back floats over it (like Pinterest)
    final page = detail.when(
      skipLoadingOnReload: true,
      loading: () => Padding(
        padding: EdgeInsets.only(top: top + 56),
        child: const PostDetailSkeleton(),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Insets.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                e is ApiException && e.isNotFound
                    ? 'This artwork is no longer available.'
                    : (e is ApiException ? e.message : 'Could not load this artwork.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text3),
              ),
              const SizedBox(height: Insets.lg),
              SecondaryButton(label: 'Try again', onPressed: () => ref.invalidate(postDetailProvider(widget.postId))),
            ],
          ),
        ),
      ),
      data: (d) => _body(d, mine: mine),
    );
    return PopScope(
      // Opened from a link or after publishing with nothing underneath: Back goes to the feed
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.feed);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(child: page),
              Positioned(
                // 8 in from the artwork's top and left edges, so its circle sits
                // concentric with the artwork's corner (Radii.artwork = 21 + 8)
                top: top + Insets.xs + Insets.sm,
                left: Insets.sm + Insets.sm,
                child: _FloatingButton(
                  key: const Key('post-back'),
                  glyph: OrtGlyph.back,
                  tooltip: 'Back',
                  onTap: () => context.canPop() ? context.pop() : context.go(Routes.feed),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit() async {
    final result = await context.push<EditPostResult>(Routes.editPost(widget.postId));
    // The post is gone: leave its page too
    if (result == EditPostResult.deleted && mounted) context.pop();
  }

  Widget _body(PostDetail d, {required bool mine}) {
    final c = context.colors;
    final post = d.post;
    final saved = _saved ?? d.saved;
    final meta = [post.displayCategory, post.medium, post.dimensions, post.location].nonNulls.join(' · ');
    final related = ref.watch(relatedPostsProvider(post.id));

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // With no picture, the details start below the floating Back button
              SizedBox(height: MediaQuery.paddingOf(context).top + (post.images.isEmpty ? 58 : Insets.xs)),
              // Pictures, then the artwork on real walls (assets/rooms), swiped in one place.
              // Tapping opens the full screen viewer (zoom lives there: inside the scrolling page it fought the scroll).
              if (post.images.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
                  child: PostSlides(
                    images: post.images,
                    rooms: ref.watch(roomsProvider).value ?? const [],
                    dimensions: post.dimensions,
                    radius: Radii.artwork,
                    onOpen: (i) => _openViewer(post, i),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(Insets.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ReactionButton(postId: post.id, initial: d.reactions),
                        const SizedBox(width: Insets.sm),
                        _RoundIcon(
                          key: const Key('comment-button'),
                          glyph: OrtGlyph.comment,
                          tooltip: 'Comment',
                          onTap: _commentFocus.requestFocus,
                        ),
                        const SizedBox(width: Insets.sm),
                        _RoundIcon(glyph: OrtGlyph.share, tooltip: 'Share', onTap: () => _share(post)),
                        if (mine) ...[
                          const SizedBox(width: Insets.sm),
                          _RoundIcon(
                            key: const Key('edit-post'),
                            glyph: OrtGlyph.edit,
                            tooltip: 'Edit post',
                            onTap: _edit,
                          ),
                        ],
                        const Spacer(),
                        _RoundIcon(
                          key: const Key('save-button'),
                          glyph: saved ? OrtGlyph.bookmarkFilled : OrtGlyph.bookmark,
                          tooltip: saved ? 'Saved' : 'Save',
                          color: saved ? c.accentText : null,
                          onTap: () => _toggleSave(saved),
                        ),
                      ],
                    ),
                    const SizedBox(height: Insets.lg),
                    _ArtistRow(post: post),
                    const SizedBox(height: Insets.lg),
                    Text(post.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                    if (post.descriptionText != null) ...[
                      const SizedBox(height: Insets.sm),
                      Text(post.descriptionText!, style: TextStyle(color: c.text3, height: 1.45)),
                    ],
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: Insets.sm),
                      Text(
                        meta,
                        style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                    if (post.price != null) ...[
                      const SizedBox(height: Insets.lg),
                      BuyBlock(post: post), // buyer price, Add to Cart, Buy Now
                    ],
                    const SizedBox(height: Insets.xl),
                    if (post.allowComments)
                      _comments(post)
                    else
                      Text('Comments are off for this post.', style: TextStyle(color: c.text4)),
                    const SizedBox(height: Insets.xl),
                    const Text('More like this', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        ),
        related.when(
          loading: () => const SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: Insets.md),
            sliver: PostGridSkeleton(count: 4),
          ),
          error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
          data: (posts) => SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.md),
            sliver: PostGrid(posts: posts),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Insets.xxl)),
      ],
    );
  }

  Widget _comments(Post post) {
    final c = context.colors;
    final comments = ref.watch(commentsProvider(post.id));
    final count = comments.value?.length ?? post.commentsCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comments ($count)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: Insets.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('comment-input'),
                controller: _comment,
                focusNode: _commentFocus,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Add a comment…', counterText: ''),
              ),
            ),
            const SizedBox(width: Insets.sm),
            IconButton.filled(
              key: const Key('comment-send'),
              tooltip: 'Post comment',
              onPressed: _comment.text.trim().isEmpty ? null : _sendComment,
              icon: const OrtIcon(OrtGlyph.send, size: 18),
            ),
          ],
        ),
        const SizedBox(height: Insets.md),
        comments.when(
          loading: () => const ListSkeleton(count: 3, avatarSize: 32, scrollable: false),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(commentsProvider(post.id)),
            child: const Text('Could not load comments. Try again'),
          ),
          data: (list) => list.isEmpty
              ? Text('No comments yet. Say something nice!', style: TextStyle(color: c.text4, fontSize: 13))
              : Column(children: [for (final cm in list) _CommentTile(comment: cm)]),
        ),
      ],
    );
  }
}

/// Yellow Follow / Following button for one user. Hidden on your own posts.
/// The artist under the pictures. Name, handle and photo come from their
/// profile as it is now; the copy saved on the post (which can be an old
/// sign-up handle) only shows until the profile loads or if it fails.
class _ArtistRow extends ConsumerWidget {
  const _ArtistRow({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final live = post.userId.isEmpty ? null : ref.watch(profileByHandleProvider(post.userId)).value;
    String pick(String? fresh, String saved) => (fresh ?? '').trim().isNotEmpty ? fresh!.trim() : saved;
    final name = pick(live?.displayName, post.authorName);
    final handle = pick(live?.username, post.authorUsername).replaceFirst('@', '');
    final avatar = pick(live?.avatarUrl, post.authorAvatar ?? '');
    void open() => context.openOnce(Routes.user(handle.isNotEmpty ? handle : post.userId));
    return Row(
      children: [
        // Tapping the artist opens their profile
        InkWell(
          customBorder: const CircleBorder(),
          onTap: open,
          child: Avatar(url: avatar.isEmpty ? null : avatar, size: 40),
        ),
        const SizedBox(width: Insets.md),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  key: const Key('artist-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (handle.isNotEmpty)
                  Text(
                    '@$handle',
                    key: const Key('artist-handle'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text4, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
        FollowChip(userId: post.userId),
      ],
    );
  }
}

class FollowChip extends ConsumerWidget {
  const FollowChip({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (userId.isEmpty || ref.watch(viewerIdProvider) == userId) return const SizedBox.shrink();
    final following = ref.watch(followProvider(userId)).value ?? false;
    return FollowButton(
      key: const Key('follow-button'),
      following: following,
      onPressed: () async {
        if (!requireLogin(context, ref, action: 'follow artists')) return;
        final messenger = ScaffoldMessenger.of(context);
        try {
          await ref.read(followProvider(userId).notifier).toggle();
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        }
      },
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment});

  final Comment comment;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(url: comment.authorAvatar, size: 28),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(comment.authorName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(comment.text, style: TextStyle(color: c.text2, fontSize: 14, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({super.key, required this.glyph, required this.tooltip, required this.onTap, this.color});

  final OrtGlyph glyph;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: OrtIcon(glyph, size: 20, color: color ?? c.text2),
      style: IconButton.styleFrom(
        backgroundColor: c.subtle,
        minimumSize: const Size(44, 44),
        side: BorderSide(color: c.border),
      ),
    );
  }
}

/// A round, frosted button that floats over the artwork (Back).
class _FloatingButton extends StatelessWidget {
  const _FloatingButton({super.key, required this.glyph, required this.tooltip, required this.onTap});

  final OrtGlyph glyph;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Material(
            color: Colors.black.withValues(alpha: 0.38),
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 42,
                child: Center(child: OrtIcon(glyph, size: 20, color: Colors.white)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
