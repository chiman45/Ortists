import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/commerce.dart';
import '../models/post.dart';

final commerceRepositoryProvider = Provider<CommerceRepository>(
  (ref) => CommerceRepository(ref.watch(dioProvider)),
);

/// Gallery, cart, checkout and orders (`/api/posts?gallery=1`, `/api/cart`,
/// `/api/checkout/*`, `/api/verify-payment`, `/api/orders`).
///
/// The server works out every price and delivery charge from its own data;
/// the app only ever sends post ids and an address id, never an amount.
class CommerceRepository {
  CommerceRepository(this._dio);
  final Dio _dio;

  static List<Post> _posts(Object? json) => [
    for (final p in (json as List<dynamic>? ?? const [])) Post.fromJson(p as Map<String, dynamic>),
  ];

  /// For-sale artworks (category starts with `gallery:`), newest first.
  Future<List<Post>> gallery({int limit = 60}) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/posts',
      queryParameters: {'gallery': 1, 'limit': limit},
    );
    return _posts(res.data?['posts']);
  });

  /// The latest posts of any kind; the cart picks the for-sale ones out of
  /// these for "Add to your collection" (same call as the website's cart).
  Future<List<Post>> latestPosts({int limit = 100}) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/posts',
      queryParameters: {'limit': limit, 'offset': 0},
    );
    return _posts(res.data?['posts']);
  });

  // ── Cart ──

  Future<Cart> cart() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/cart');
    return Cart.fromJson(res.data ?? const {});
  });

  /// Adds an artwork. Fails with the server's reason (your own artwork, not
  /// priced in rupees, cart full…). Returns the new number of items.
  Future<int> addToCart(String postId) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>('/cart', data: {'postId': postId});
    return (res.data?['count'] as num?)?.toInt() ?? 0;
  });

  Future<void> removeFromCart(String postId) =>
      guard(() => _dio.delete<void>('/cart', queryParameters: {'postId': postId}));

  // ── Checkout ──

  /// The artworks and their current prices, without a delivery check.
  Future<List<CheckoutItem>> checkoutItems(List<String> postIds) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>('/checkout/quote', data: {'postIds': postIds});
    return Quote.fromJson(res.data ?? const {}).items;
  });

  /// Can these artworks be delivered to [pincode], and for how much?
  Future<Quote> checkPincode(List<String> postIds, String pincode) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/checkout/quote',
      data: {'postIds': postIds, 'pincode': pincode},
    );
    return Quote.fromJson(res.data ?? const {});
  });

  /// Price and delivery for one of my saved addresses.
  Future<Quote> quote(List<String> postIds, String addressId) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/checkout/quote',
      data: {'postIds': postIds, 'addressId': addressId},
    );
    return Quote.fromJson(res.data ?? const {});
  });

  /// Records the order as pending and opens a Razorpay order for the server's
  /// total. Answers 409 ([ApiException.statusCode]) when price or delivery
  /// changed since the summary; show the address step again.
  Future<PaymentOrder> pay(List<String> postIds, String addressId) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/checkout/pay',
      data: {'postIds': postIds, 'addressId': addressId},
    );
    return PaymentOrder.fromJson(res.data ?? const {});
  });

  /// Confirms a finished Razorpay payment; the server marks the order paid
  /// and empties those artworks from the cart.
  Future<PaymentResult> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/verify-payment',
      data: {'razorpay_order_id': orderId, 'razorpay_payment_id': paymentId, 'razorpay_signature': signature},
    );
    return PaymentResult.fromJson(res.data ?? const {}, paymentId: paymentId);
  });

  // ── Orders ──

  /// My paid orders, newest first.
  Future<List<Order>> orders() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/orders');
    return [
      for (final o in (res.data?['orders'] as List<dynamic>? ?? const []))
        Order.fromJson(o as Map<String, dynamic>),
    ];
  });

  /// One order with live courier tracking when it has shipped.
  Future<OrderDetail> order(String id) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/orders/$id');
    return OrderDetail.fromJson(res.data!);
  });
}
