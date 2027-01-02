import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/comment.dart';
import '../../../data/models/post.dart';
import '../../../data/repositories/post_repository.dart';
import '../../auth/widgets/login_prompt.dart';
import '../providers/feed_providers.dart';
import '../widgets/post_card.dart';
import '../widgets/reaction_button.dart';
import 'feed_screen.dart';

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
  bool _sending = false;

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
    if (text.isEmpty || _sending) return;
    if (!requireLogin(context, ref, action: 'comment')) return;
    setState(() => _sending = true);
    try {
      await ref.read(commentsProvider(widget.postId).notifier).add(text);
      _comment.clear();
      _commentFocus.unfocus();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
    return Scaffold(
      appBar: AppBar(),
      body: detail.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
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
                  style: OrtistsType.body.copyWith(color: c.text3),
                ),
                const SizedBox(height: Insets.lg),
                SecondaryButton(
                  label: 'Try again',
                  onPressed: () => ref.invalidate(postDetailProvider(widget.postId)),
                ),
              ],
            ),
          ),
        ),
        data: (d) => _body(d),
      ),
    );
  }

  Widget _body(PostDetail d) {
    final c = context.colors;
    final post = d.post;
    final saved = _saved ?? d.saved;
    final meta = [post.medium, post.dimensions, post.location].nonNulls.join('  ·  ');
    final label = [post.displayCategory ?? 'Art', if (post.isForSale) 'Original'].join('  ·  ');
    final related = ref.watch(relatedPostsProvider(post.id));
    final commentCount = ref.watch(commentsProvider(post.id)).value?.length ?? post.commentsCount;

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The work at its own shape, square corners, no mat. Pinch to zoom.
                for (final url in post.images)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Insets.sm),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.art),
                      child: InteractiveViewer(maxScale: 4, child: ArtworkImage(url: url, placeholderHeight: 320)),
                    ),
                  ),
                // Actions belong to the work, so they sit under it.
                Row(
                  children: [
                    ReactionButton(postId: post.id, initial: d.reactions),
                    const SizedBox(width: Insets.sm),
                    _QuietAction(
                      key: const Key('comment-button'),
                      icon: Icons.mode_comment_outlined,
                      label: commentCount > 0 ? '$commentCount' : 'Comment',
                      onTap: _commentFocus.requestFocus,
                    ),
                    const SizedBox(width: Insets.sm),
                    _QuietAction(icon: Icons.ios_share_rounded, label: 'Share', onTap: () => _share(post)),
                    const Spacer(),
                    _QuietAction(
                      key: const Key('save-button'),
                      icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      label: saved ? 'Saved' : 'Save',
                      outlined: true,
                      onTap: () => _toggleSave(saved),
                    ),
                  ],
                ),
                const SizedBox(height: Insets.xxl),

                // The wall label: category, title, artist.
                WallLabel(label),
                const SizedBox(height: Insets.md),
                Text(
                  post.title,
                  style: const TextStyle(fontSize: 30, height: 1.05, letterSpacing: -0.75, fontWeight: FontWeight.w400),
                ),
                const SizedBox(height: Insets.lg),
                Row(
                  children: [
                    Avatar(url: post.authorAvatar, size: 40),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OrtistsType.body.copyWith(fontWeight: FontWeight.w500, height: 1.3),
                          ),
                          if (post.authorUsername.isNotEmpty)
                            Text(
                              '@${post.authorUsername.replaceFirst('@', '')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OrtistsType.small.copyWith(color: c.text5),
                            ),
                        ],
                      ),
                    ),
                    FollowChip(userId: post.userId),
                  ],
                ),
                if (post.descriptionText != null) ...[
                  const SizedBox(height: Insets.xl),
                  Text(post.descriptionText!, style: OrtistsType.body.copyWith(color: c.text2)),
                ],
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: Insets.md),
                  Text(meta, style: OrtistsType.small.copyWith(color: c.text4)),
                ],

                // Price: the acquire moment.
                if (post.price != null) ...[
                  const SizedBox(height: Insets.xl),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: Insets.xl),
                    decoration: BoxDecoration(
                      border: Border.symmetric(horizontal: BorderSide(color: c.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                post.price!,
                                style: const TextStyle(
                                  fontSize: 32,
                                  height: 1,
                                  letterSpacing: -0.64,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            Text(
                              'Original artwork\nDelivery added at checkout',
                              textAlign: TextAlign.right,
                              style: OrtistsType.small.copyWith(color: c.text5),
                            ),
                          ],
                        ),
                        const SizedBox(height: Insets.lg),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: 10),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(Radii.ui),
                          ),
                          child: Text(
                            'Buying in the app is coming soon. You can buy this work on ortist.art.',
                            style: OrtistsType.small.copyWith(color: c.text2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: Insets.xxl),
                if (post.allowComments)
                  _comments(post)
                else
                  Text('Comments are off for this post.', style: OrtistsType.body.copyWith(color: c.text4)),
                const SizedBox(height: Insets.xxxl),
                WallLabel(post.displayCategory == null ? 'More like this' : 'More in ${post.displayCategory}'),
                const SizedBox(height: Insets.lg),
              ],
            ),
          ),
        ),
        related.when(
          loading: () => const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(Insets.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
          data: (posts) => SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('Comments', style: OrtistsType.body.copyWith(fontWeight: FontWeight.w500)),
            if (count > 0) ...[
              const SizedBox(width: Insets.sm),
              Text('$count', key: const Key('comments-count'), style: OrtistsType.small.copyWith(color: c.text5)),
            ],
          ],
        ),
        const SizedBox(height: Insets.lg),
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
              onPressed: _comment.text.trim().isEmpty || _sending ? null : _sendComment,
              style: IconButton.styleFrom(
                backgroundColor: c.buyBg,
                foregroundColor: c.buyText,
                disabledBackgroundColor: c.subtle,
                disabledForegroundColor: c.text6,
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.ui)),
              ),
              icon: _sending
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.buyText),
                    )
                  : const Icon(Icons.arrow_upward_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: Insets.md),
        comments.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(Insets.lg),
            child: Center(
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          ),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(commentsProvider(post.id)),
            child: const Text('Could not load comments. Try again'),
          ),
          data: (list) => list.isEmpty
              ? Text('No comments yet. Say something nice!', style: OrtistsType.small.copyWith(color: c.text4))
              : Column(children: [for (final cm in list) _CommentTile(comment: cm)]),
        ),
      ],
    );
  }
}

/// Follow / Following button for one user. Hidden on your own posts.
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
                Text(comment.authorName, style: OrtistsType.small.copyWith(fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(comment.text, style: OrtistsType.body.copyWith(color: c.text2, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Website artwork-page action: 36px, control corners, faint fill (or a
/// hairline outline for Save), icon and a short label.
class _QuietAction extends StatelessWidget {
  const _QuietAction({super.key, required this.icon, required this.label, required this.onTap, this.outlined = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = outlined ? c.text1 : c.text3;
    return Material(
      color: outlined ? Colors.transparent : c.subtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.ui),
        side: outlined ? BorderSide(color: c.borderCard) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.ui),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.md),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: OrtistsType.small.copyWith(
                    fontSize: 14,
                    color: fg,
                    fontWeight: outlined ? FontWeight.w500 : FontWeight.w400,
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
