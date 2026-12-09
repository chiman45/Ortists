import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../data/models/commerce.dart';
import '../../../data/models/post.dart';
import '../../../data/repositories/commerce_repository.dart';
import '../../feed/providers/feed_providers.dart';
import '../utils/money.dart';

/// For-sale artworks shown on the Gallery tab, newest first.
final galleryPostsProvider = FutureProvider<List<Post>>(
  (ref) => ref.watch(commerceRepositoryProvider).gallery(),
);

/// The signed-in buyer's cart (empty for guests). Reloads on login/logout.
final cartProvider = AsyncNotifierProvider<CartNotifier, Cart>(CartNotifier.new);

/// How many artworks are in the cart, for badges. 0 for guests and while loading.
/// Updates after every add, remove and finished payment.
final cartCountProvider = Provider<int>((ref) => ref.watch(cartProvider).value?.count ?? 0);

class CartNotifier extends AsyncNotifier<Cart> {
  @override
  Future<Cart> build() async {
    final me = ref.watch(viewerIdProvider);
    if (me == null) return Cart.empty;
    return ref.watch(commerceRepositoryProvider).cart();
  }

  /// Adds an artwork, then reloads the cart for current prices.
  /// Throws [ApiException] with the server's reason when it can't be added.
  Future<void> add(String postId) async {
    await ref.read(commerceRepositoryProvider).addToCart(postId);
    await reload();
  }

  /// Throws [ApiException] on failure (the cart stays as it was).
  Future<void> remove(String postId) async {
    await ref.read(commerceRepositoryProvider).removeFromCart(postId);
    final cur = state.value;
    if (cur == null) return reload();
    final items = [
      for (final i in cur.items)
        if (i.postId != postId) i,
    ];
    state = AsyncData(
      Cart(
        items: items,
        subtotalPaise: items.where((i) => i.isAvailable).fold(0, (s, i) => s + i.pricePaise),
      ),
    );
  }

  /// Fetches the cart again (after a payment, or pull to refresh). Never throws:
  /// if it fails the cart shown stays as it is, or the error shows when there is none.
  Future<void> reload() async {
    if (ref.read(viewerIdProvider) == null) return;
    try {
      state = AsyncData(await ref.read(commerceRepositoryProvider).cart());
    } on ApiException catch (e, st) {
      if (state.value == null) state = AsyncError(e, st);
    }
  }
}

/// Waits for a refresh to finish without ever throwing or hanging (a failed
/// provider keeps retrying by itself; its error state is shown by the screen).
Future<void> settle(Future<Object?> refresh) =>
    refresh.then<void>((_) {}, onError: (Object _) {}).timeout(const Duration(seconds: 8), onTimeout: () {});

/// A for-sale artwork the buyer could add from the cart page.
typedef CartSuggestion = ({
  String id,
  String title,
  String image,
  String artist,
  String artistId,
  int rupees,
});

/// Rupee-priced listings by other artists, from the latest posts.
final forSalePostsProvider = FutureProvider.autoDispose<List<CartSuggestion>>((ref) async {
  final me = ref.watch(viewerIdProvider);
  if (me == null) return const [];
  final posts = await ref.watch(commerceRepositoryProvider).latestPosts();
  return [
    for (final p in posts)
      if (buyerPriceAmount(p.price) case final amount? when isRupeePrice(p.price) && p.userId != me)
        (
          id: p.id,
          title: p.title.isEmpty ? 'Untitled' : p.title,
          image: coverImage(p),
          artist: p.authorName,
          artistId: p.userId,
          rupees: amount,
        ),
  ];
});

/// My paid orders, newest first.
final ordersProvider = FutureProvider.autoDispose<List<Order>>((ref) {
  ref.watch(viewerIdProvider);
  return ref.watch(commerceRepositoryProvider).orders();
});

/// One order with live tracking.
final orderDetailProvider = FutureProvider.autoDispose.family<OrderDetail, String>(
  (ref, id) => ref.watch(commerceRepositoryProvider).order(id),
);
