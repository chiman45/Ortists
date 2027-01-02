import 'dart:async';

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

  /// Adds an artwork. With [optimistic] the cart shows it at once (badge,
  /// "Go to cart") and takes it out again if the server refuses; the real
  /// prices are fetched in the background afterwards.
  /// Throws [ApiException] with the server's reason when it can't be added.
  Future<void> add(String postId, {CheckoutItem? optimistic}) async {
    final before = state.value;
    if (optimistic != null && before != null && !before.contains(postId)) {
      state = AsyncData(_cart([optimistic, ...before.items]));
    }
    try {
      await ref.read(commerceRepositoryProvider).addToCart(postId);
    } on ApiException {
      if (before != null) state = AsyncData(before);
      rethrow;
    }
    if (optimistic != null) {
      unawaited(reload());
    } else {
      await reload();
    }
  }

  /// Takes the artwork out at once and puts it back if the server refuses.
  /// Throws [ApiException] on failure.
  Future<void> remove(String postId) async {
    final before = state.value;
    if (before != null) {
      state = AsyncData(_cart([
        for (final i in before.items)
          if (i.postId != postId) i,
      ]));
    }
    try {
      await ref.read(commerceRepositoryProvider).removeFromCart(postId);
    } on ApiException {
      if (before != null) state = AsyncData(before);
      rethrow;
    }
    if (before == null) await reload();
  }

  static Cart _cart(List<CheckoutItem> items) => Cart(
    items: items,
    subtotalPaise: items.where((i) => i.isAvailable).fold(0, (s, i) => s + i.pricePaise),
  );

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
