import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/commerce.dart';
import '../../feed/providers/feed_providers.dart';
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import '../widgets/buy_style.dart';
import '../../../app/navigation.dart';

/// The buyer's cart (website `/cart`): artworks, order summary, and more
/// for-sale works that can be added on the spot.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  String? _removing;
  String? _adding;
  String? _error;

  Future<void> _remove(String postId) async {
    setState(() {
      _removing = postId;
      _error = null;
    });
    try {
      await ref.read(cartProvider.notifier).remove(postId);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _removing = null);
    }
  }

  Future<void> _add(CartSuggestion s) async {
    setState(() {
      _adding = s.id;
      _error = null;
    });
    try {
      // The card moves into the cart at once; prices refresh in the background
      await ref.read(cartProvider.notifier).add(
        s.id,
        optimistic: CheckoutItem(
          postId: s.id,
          title: s.title,
          image: s.image,
          artistName: s.artist,
          sellerId: s.artistId,
          pricePaise: s.rupees * 100,
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(forSalePostsProvider);
    await ref.read(cartProvider.notifier).reload();
  }

  void _toGallery() => context.go(Routes.gallery);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;
    final async = ref.watch(cartProvider);
    final cart = async.value;

    Widget body;
    if (!signedIn) {
      body = PageMessage(
        icon: Icons.shopping_cart_outlined,
        title: 'Your cart',
        body: 'Log in to see the artworks you have added.',
        action: PrimaryButton(label: 'Log in', onPressed: () => context.push(Routes.login)),
      );
    } else if (cart == null) {
      body = async.hasError && !async.isLoading
          ? PageMessage(
              icon: Icons.cloud_off_rounded,
              title: "Couldn't load your cart",
              body: async.error is ApiException
                  ? (async.error! as ApiException).message
                  : 'Could not load your cart.',
              action: SecondaryButton(label: 'Try again', onPressed: _refresh),
            )
          : const _Loading();
    } else {
      body = RefreshIndicator(onRefresh: _refresh, color: c.text1, child: _list(cart));
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(backgroundColor: c.bg, surfaceTintColor: Colors.transparent),
      body: SafeArea(child: body),
    );
  }

  Widget _list(Cart cart) {
    final c = context.colors;
    final items = cart.items;
    final empty = items.isEmpty;
    final buyable = cart.buyable;
    final subtotal = buyable.fold(0, (s, i) => s + i.pricePaise);

    // Not already in the cart; works by the same artists come first
    final forSale = ref.watch(forSalePostsProvider).value ?? const <CartSuggestion>[];
    final inCart = {for (final i in items) i.postId};
    final artists = {for (final i in items) i.sellerId};
    final suggestions = [
      ...forSale.where((s) => !inCart.contains(s.id) && artists.contains(s.artistId)),
      ...forSale.where((s) => !inCart.contains(s.id) && !artists.contains(s.artistId)),
    ].take(8).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xxl),
      children: [
        // Heading
        Container(
          padding: const EdgeInsets.only(bottom: Insets.lg),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('Your selection', color: c.accentText),
                    const SizedBox(height: 6),
                    Text.rich(
                      TextSpan(
                        text: 'Cart',
                        style: serif(context, size: 30),
                        children: [
                          if (!empty)
                            TextSpan(
                              text: '   ${items.length} ${items.length == 1 ? 'artwork' : 'artworks'}',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: c.text5),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TextLink('Add more', icon: Icons.add_rounded, onTap: _toGallery),
            ],
          ),
        ),

        if (_error != null) ...[const SizedBox(height: Insets.lg), ErrorBanner(_error!)],

        if (empty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 56),
            child: Column(
              children: [
                Text('Nothing here yet', style: serif(context, size: 24)),
                const SizedBox(height: Insets.sm),
                Text(
                  'Find an original you love and add it. It will wait here until you are ready.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.text4, fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: Insets.xl),
                Center(
                  child: IntrinsicWidth(
                    child: BuyButton(
                      label: 'Browse the gallery',
                      trailingIcon: Icons.arrow_forward_rounded,
                      onPressed: _toGallery,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          for (final i in items)
            _ItemRow(
              item: i,
              removing: _removing == i.postId,
              onOpen: () => context.openOnce(Routes.post(i.postId)),
              onRemove: () => _remove(i.postId),
            ),
          const SizedBox(height: Insets.xl),

          // Summary
          GlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Eyebrow('Order summary'),
                const SizedBox(height: 20),
                _SummaryLine(
                  '${buyable.length} ${buyable.length == 1 ? 'artwork' : 'artworks'}',
                  rupees(subtotal),
                ),
                const SizedBox(height: Insets.md),
                const _SummaryLine('Delivery', 'Added at checkout', muted: true),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Divider(height: 1, color: c.border),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        'Subtotal',
                        style: TextStyle(color: c.text1, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(rupees(subtotal), style: serif(context, size: 24)),
                  ],
                ),
                const SizedBox(height: Insets.xl),
                BuyButton(
                  label: 'Proceed to buy',
                  trailingIcon: Icons.arrow_forward_rounded,
                  onPressed: buyable.isEmpty ? null : () => context.push('/checkout'),
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_outlined, size: 14, color: c.text5),
                    const SizedBox(width: Insets.sm),
                    Expanded(
                      child: Text(
                        'We confirm delivery to your pincode before you pay. Payments are secured by Razorpay.',
                        style: TextStyle(color: c.text5, fontSize: 12, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        // Add more, right from the cart
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 40),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  empty ? 'Available now' : 'Add to your collection',
                  style: serif(context, size: 20),
                ),
              ),
              TextLink('View all', onTap: _toGallery),
            ],
          ),
          const SizedBox(height: Insets.md),
          SizedBox(
            height: 300,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: Insets.lg),
              itemBuilder: (_, i) {
                final s = suggestions[i];
                return _SuggestionCard(
                  suggestion: s,
                  adding: _adding == s.id,
                  enabled: _adding == null,
                  onOpen: () => context.openOnce(Routes.post(s.id)),
                  onAdd: () => _add(s),
                );
              },
            ),
          ),
        ] else if (!empty && forSale.isNotEmpty) ...[
          const SizedBox(height: Insets.xxl),
          Row(
            children: [
              Icon(Icons.check_rounded, size: 15, color: c.text5),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: Text(
                  'Every artwork on sale right now is already in your cart.',
                  style: TextStyle(color: c.text5, fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.removing, required this.onOpen, required this.onRemove});

  final CheckoutItem item;
  final bool removing;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final gone = !item.isAvailable;
    final details = [?item.medium, ?item.dimensions].join('  ·  ');
    final dim = gone ? 0.55 : 1.0;

    return Container(
      padding: const EdgeInsets.only(top: 20, bottom: Insets.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: dim,
            child: Semantics(
              button: true,
              label: 'Open ${item.title}',
              child: GestureDetector(
                onTap: onOpen,
                child: ArtThumb(url: item.image, width: 96, height: 112),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Opacity(
                  opacity: dim,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onOpen,
                        child: Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: serif(context, size: 18),
                        ),
                      ),
                      if (item.artistName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(item.artistName, style: TextStyle(color: c.text4, fontSize: 14)),
                        ),
                      if (!gone)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            rupees(item.pricePaise),
                            style: TextStyle(color: c.text1, fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (details.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(details, style: TextStyle(color: c.text5, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
                // The reason stays at full strength so it can be read
                if (gone)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      item.unavailable!,
                      style: const TextStyle(color: kWarn, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
                Semantics(
                  button: true,
                  label: 'Remove ${item.title} from cart',
                  excludeSemantics: true,
                  // A clear red pill: the plain underlined link was easy to miss
                  child: Padding(
                    padding: const EdgeInsets.only(top: Insets.sm),
                    child: Material(
                      color: c.danger.withValues(alpha: 0.12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Radii.pill),
                        side: BorderSide(color: c.danger.withValues(alpha: 0.55)),
                      ),
                      child: InkWell(
                        key: Key('remove-${item.postId}'),
                        onTap: removing ? null : onRemove,
                        customBorder: const StadiumBorder(),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (removing)
                                  SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: c.danger),
                                  )
                                else
                                  Icon(Icons.delete_outline_rounded, size: 17, color: c.danger),
                                const SizedBox(width: 6),
                                Text(
                                  'Remove',
                                  style: TextStyle(color: c.danger, fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                              ],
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
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(this.label, this.value, {this.muted = false});

  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: c.text3, fontSize: 14)),
        ),
        Text(value, style: TextStyle(color: muted ? c.text5 : c.text2, fontSize: 14)),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.adding,
    required this.enabled,
    required this.onOpen,
    required this.onAdd,
  });

  final CartSuggestion suggestion;
  final bool adding;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = suggestion;
    return SizedBox(
      width: 156,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Open ${s.title}',
              child: GestureDetector(
                onTap: onOpen,
                child: ArtThumb(url: s.image, width: 156),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            s.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.text1, fontSize: 14, fontWeight: FontWeight.w600),
          ),
          Text(
            s.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.text5, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '₹${groupIndian(s.rupees)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text2, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              BuyOutlineButton(
                label: 'Add',
                icon: Icons.add_rounded,
                pill: true,
                compact: true,
                loading: adding,
                semanticLabel: 'Add ${s.title} to cart',
                onPressed: enabled || adding ? onAdd : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const CardsSkeleton(heights: [132, 132]);
}
