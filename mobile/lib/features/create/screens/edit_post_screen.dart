import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/post.dart';
import '../../../data/repositories/post_repository.dart';
import '../../feed/providers/feed_providers.dart';
import '../post_form.dart';
import '../widgets/form_widgets.dart';

/// What [EditPostScreen] pops with, so the screen underneath can react
/// (e.g. leave the detail page of a post that no longer exists).
enum EditPostResult { saved, deleted }

/// Owner-only: change a post's title, description, category and — for
/// gallery posts — price and size, or delete it.
///
/// `PATCH /api/posts/{id}` only accepts `title`, `description` and `category`
/// (price and size live inside `description`), so photos, tags, medium and
/// style can't be changed here.
class EditPostScreen extends ConsumerStatefulWidget {
  const EditPostScreen({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends ConsumerState<EditPostScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _size = TextEditingController();
  final _categoryOther = TextEditingController();

  bool _loaded = false;
  bool _forSale = false;
  String _symbol = '₹';
  String _category = ''; // one of artworkTypes, or '' for "General"

  bool _saving = false;
  bool _deleting = false;
  String? _problem;
  String? _error;
  VoidCallback? _retry;

  bool get _busy => _saving || _deleting;

  @override
  void dispose() {
    for (final c in [_title, _desc, _price, _size, _categoryOther]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Copies the post into the form, once.
  void _fill(Post post) {
    if (_loaded) return;
    _loaded = true;
    _title.text = post.title;
    _desc.text = post.descriptionText ?? '';
    // Like the website, a post with a price counts as for sale even without the prefix
    _forSale = post.isForSale || post.price != null;
    final price = splitPrice(post.price);
    _symbol = price.symbol;
    _price.text = price.amount;
    _size.text = post.dimensions ?? '';

    final category = post.displayCategory ?? '';
    if (category.isEmpty || category == defaultCategory) {
      _category = '';
    } else if (artworkTypes.contains(category) && category != otherOption) {
      _category = category;
    } else {
      _category = otherOption;
      _categoryOther.text = category;
    }
    // Added after the text is set (this runs during build): typing a price
    // refreshes the "buyers see" line
    _price.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _problem = 'Add a title to continue.');
      return;
    }
    if (_forSale && (int.tryParse(_price.text) ?? 0) <= 0) {
      setState(() => _problem = 'Add a price to continue.');
      return;
    }

    setState(() {
      _saving = true;
      _problem = null;
      _error = null;
    });
    try {
      await ref.read(postRepositoryProvider).update(widget.postId, {
        'title': title,
        // null clears the description
        'description': buildDescription(
          forSale: _forSale,
          text: _desc.text.trim(),
          price: _price.text,
          dimensions: _size.text,
          symbol: _symbol,
        ),
        'category': buildCategory(
          forSale: _forSale,
          type: _category == otherOption ? _categoryOther.text : _category,
        ),
      });
      _done(EditPostResult.saved);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = "Couldn't save: ${e.message}";
          _retry = _save;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    if (_busy) return;
    final c = context.colors;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this post?'),
        content: Text(
          'It will be removed from your profile, the feed and the gallery, along with its likes and '
          "comments. This can't be undone.",
          style: TextStyle(color: c.text3, height: 1.35),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 44), foregroundColor: c.text2),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('confirm-delete'),
            style: TextButton.styleFrom(minimumSize: const Size(64, 44), foregroundColor: c.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _delete();
  }

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _problem = null;
      _error = null;
    });
    try {
      await ref.read(postRepositoryProvider).delete(widget.postId);
      _done(EditPostResult.deleted);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = "Couldn't delete: ${e.message}";
          _retry = _delete;
        });
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _done(EditPostResult result) {
    if (!mounted) {
      ref.invalidate(feedProvider);
      ref.invalidate(postDetailProvider(widget.postId));
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(result == EditPostResult.saved ? 'Post updated' : 'Post deleted')));
    // Leave first, so this screen doesn't flash a reload of the post
    context.pop(result);
    ref.invalidate(feedProvider);
    ref.invalidate(postDetailProvider(widget.postId));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final detail = ref.watch(postDetailProvider(widget.postId));
    final me = ref.watch(viewerIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Edit post')),
      body: detail.when(
        skipLoadingOnReload: true,
        loading: () => const FormSkeleton(fields: 5),
        error: (e, _) => _Message(
          icon: Icons.error_outline_rounded,
          text: e is ApiException ? e.message : "Couldn't load this post.",
          action: SecondaryButton(
            label: 'Try again',
            onPressed: () => ref.invalidate(postDetailProvider(widget.postId)),
          ),
        ),
        data: (d) {
          if (me == null || d.post.userId != me) {
            return _Message(
              icon: Icons.lock_outline_rounded,
              text: me == null ? 'Log in to edit your posts.' : 'You can only edit your own posts.',
              action: SecondaryButton(label: 'Go back', onPressed: () => context.pop()),
            );
          }
          _fill(d.post);
          return _form(c);
        },
      ),
    );
  }

  Widget _form(OrtistsColors c) {
    final price = int.tryParse(_price.text) ?? 0;
    return Column(
      children: [
        Expanded(
          child: AbsorbPointer(
            absorbing: _busy,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.xl),
              children: [
                const FieldLabel('Title', required: true),
                TextField(
                  key: const Key('title'),
                  controller: _title,
                  maxLength: maxTitleLength,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: "What's the piece called?"),
                ),
                const SizedBox(height: Insets.md),

                FieldLabel(_forSale ? 'Description' : 'Caption'),
                TextField(
                  key: const Key('description'),
                  controller: _desc,
                  minLines: 4,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _forSale
                        ? 'What is it, how was it made, anything a buyer should know.'
                        : "What's the story behind it?",
                  ),
                ),
                const SizedBox(height: Insets.xl),

                if (_forSale) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const FieldLabel('Your price', required: true),
                            TextField(
                              key: const Key('price'),
                              controller: _price,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(8),
                              ],
                              decoration: InputDecoration(prefixText: '$_symbol ', hintText: '0'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Insets.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const FieldLabel('Size'),
                            TextField(
                              key: const Key('size'),
                              controller: _size,
                              decoration: const InputDecoration(hintText: '40 × 60 cm, A3 print…'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Insets.sm),
                  if (price > 0)
                    BuyerPriceNote(
                      symbol: _symbol,
                      artistPrice: formatInr(price),
                      buyerPrice: formatInr(buyerPrice(price)),
                    ),
                  const SizedBox(height: 2),
                  Text('Payments always go through in ₹.', style: TextStyle(color: c.text5, fontSize: 11)),
                  const SizedBox(height: Insets.xl),
                ],

                const FieldLabel('Category'),
                OptionChips(
                  options: artworkTypes,
                  selected: [if (_category.isNotEmpty) _category],
                  onChanged: (v) => setState(() => _category = v.firstOrNull ?? ''),
                ),
                if (_category == otherOption)
                  Padding(
                    padding: const EdgeInsets.only(top: Insets.xs),
                    child: TextField(
                      key: const Key('category-other'),
                      controller: _categoryOther,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'What kind of work is it?'),
                    ),
                  ),
                const SizedBox(height: Insets.xl),

                Text(
                  "Photos, tags, medium and style can't be changed after posting.",
                  style: TextStyle(color: c.text5, fontSize: 12),
                ),
                const SizedBox(height: Insets.lg),
                OutlinedButton.icon(
                  key: const Key('delete-post'),
                  onPressed: _busy ? null : _confirmDelete,
                  icon: _deleting
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.danger),
                        )
                      : const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(_deleting ? 'Deleting…' : 'Delete post'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.danger,
                    minimumSize: const Size(44, 44),
                    side: BorderSide(color: c.danger.withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.bg,
            border: Border(top: BorderSide(color: c.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    ErrorBanner(
                      key: const Key('edit-error'),
                      message: _error!,
                      onRetry: _busy ? null : _retry,
                    ),
                    const SizedBox(height: Insets.sm),
                  ] else if (_problem != null) ...[
                    ErrorBanner(key: const Key('edit-problem'), message: _problem!),
                    const SizedBox(height: Insets.sm),
                  ],
                  PrimaryButton(
                    key: const Key('save-post'),
                    label: 'Save changes',
                    expand: true,
                    loading: _saving,
                    onPressed: _deleting ? null : _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.action});

  final IconData icon;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: c.text5),
            const SizedBox(height: Insets.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text3),
            ),
            const SizedBox(height: Insets.lg),
            action,
          ],
        ),
      ),
    );
  }
}
