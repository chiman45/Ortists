import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/reaction.dart';
import '../../../data/repositories/post_repository.dart';
import '../../auth/widgets/login_prompt.dart';
import 'post_card.dart';
import '../../../core/theme/ort_icons.dart';

/// Like button (same as the website): tap to like, tap again to remove it.
/// Emoji reactions were removed — a reaction saved earlier counts as a like.
/// Updates at once and puts the old value back if saving fails.
class ReactionButton extends ConsumerStatefulWidget {
  const ReactionButton({super.key, required this.postId, required this.initial});

  final String postId;
  final ReactionState initial;

  @override
  ConsumerState<ReactionButton> createState() => _ReactionButtonState();
}

class _ReactionButtonState extends ConsumerState<ReactionButton> {
  late ReactionState _state = widget.initial;
  bool _pending = false;

  @override
  void didUpdateWidget(ReactionButton old) {
    super.didUpdateWidget(old);
    // Fresh data from the server (e.g. after logging in) replaces local state
    if (!identical(old.initial, widget.initial) && !_pending) _state = widget.initial;
  }

  Future<void> _toggle() async {
    if (_pending || !requireLogin(context, ref, action: 'like artwork')) return;
    unawaited(HapticFeedback.selectionClick());
    final before = _state;
    final next = before.mine == null ? Reaction.like.key : null;
    setState(() {
      _state = before.optimistic(next);
      _pending = true;
    });
    try {
      final saved = await ref.read(postRepositoryProvider).react(widget.postId, next);
      if (mounted) setState(() => _state = saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _state = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final liked = _state.mine != null;
    const likeColor = Color(0xFFF43F5E);
    final color = liked ? likeColor : c.text3;

    return Semantics(
      button: true,
      toggled: liked,
      label: liked ? 'Liked. Tap to unlike' : 'Like',
      child: Material(
        color: liked ? likeColor.withValues(alpha: 0.12) : c.subtle,
        shape: StadiumBorder(side: BorderSide(color: liked ? likeColor.withValues(alpha: 0.35) : c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('reaction-button'),
          onTap: _toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OrtIcon(liked ? OrtGlyph.heartFilled : OrtGlyph.heart, size: 18, color: color),
                  const SizedBox(width: 6),
                  Text(
                    compactCount(_state.count),
                    key: const Key('reaction-count'),
                    style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
