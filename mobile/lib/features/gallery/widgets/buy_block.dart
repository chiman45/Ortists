import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/commerce.dart';
import '../../../data/models/post.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/providers/feed_providers.dart';
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import 'buy_style.dart';
import '../../../app/navigation.dart';
import '../../../app/router.dart';

/// The price panel of a for-sale post (website: "Price & Buy" on `/feed/{id}`):
/// buyer price, then Add to Cart and Buy Now. Renders nothing when the post
/// has no price.
class BuyBlock extends ConsumerStatefulWidget {
  const BuyBlock({super.key, required this.post});

  final Post post;

  @override
  ConsumerState<BuyBlock> createState() => _BuyBlockState();
}

class _BuyBlockState extends ConsumerState<BuyBlock> {
  bool _busy = false;
  String? _error;

  Future<void> _addToCart(bool inCart) async {
    if (!requireLogin(context, ref, action: 'buy this artwork')) return;
    if (inCart) {
      context.openOnce(Routes.cart);
      return;
    }
    if (_busy) return;
    setState(() => _error = null);
    _busy = true;
    final post = widget.post;
    try {
      // Shows as added straight away; taken out again if the server refuses
      await ref.read(cartProvider.notifier).add(
        post.id,
        optimistic: CheckoutItem(
          postId: post.id,
          title: post.title,
          image: coverImage(post),
          artistName: post.authorName,
          dimensions: post.dimensions,
          medium: post.medium,
          sellerId: post.userId,
          pricePaise: (buyerPriceAmount(post.price) ?? 0) * 100,
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _busy = false;
    }
  }

  void _buyNow() {
    if (!requireLogin(context, ref, action: 'buy this artwork')) return;
    context.push('/checkout?buy=${widget.post.id}');
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final price = post.price;
    if (price == null || price.trim().isEmpty) return const SizedBox.shrink();

    final c = context.colors;
    final me = ref.watch(viewerIdProvider);
    final inCart = ref.watch(cartProvider.select((cart) => cart.value?.contains(post.id) ?? false));

    Widget note(String text) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: 10),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(Radii.button),
        border: Border.all(color: c.border),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: c.text4, fontSize: 12, height: 1.4),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('Price', color: c.text5),
                    const SizedBox(height: 6),
                    Text(
                      buyerPriceLabel(price) ?? price,
                      style: serif(context, size: 30).copyWith(height: 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Insets.md),
              Flexible(
                child: Text(
                  'Original artwork\nDelivery added at checkout',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: c.text5, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: Insets.md),
          if (me != null && me == post.userId)
            note('This is your own listing. Buyers see Add to Cart and Buy Now here.')
          else if (!isRupeePrice(price))
            note('Online payment is available only for artworks priced in ₹.')
          else ...[
            Row(
              children: [
                Expanded(
                  child: BuyOutlineButton(
                    label: inCart ? 'Go to Cart' : 'Add to Cart',
                    icon: inCart ? Icons.check_rounded : Icons.shopping_cart_outlined,
                    onPressed: () => _addToCart(inCart),
                  ),
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: BuyButton(
                    label: 'Buy Now',
                    icon: Icons.shopping_bag_outlined,
                    pill: false,
                    gilt: true,
                    onPressed: _buyNow,
                  ),
                ),
              ],
            ),
            if (_error != null) ...[const SizedBox(height: Insets.sm), ErrorBanner(_error!)],
          ],
        ],
      ),
    );
  }
}
