import 'address.dart';

// Buying artwork: cart, checkout quote, payment and orders.
// Field names follow `src/lib/checkout.ts` and the `orders` table. All money
// is in paise (₹1 = 100 paise) and always comes from the server.

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
int? _intOrNull(Object? v) => v is num ? v.toInt() : (v == null ? null : int.tryParse('$v'));
String? _str(Object? v) => v == null || '$v'.isEmpty ? null : '$v';

/// One artwork in the cart or in a checkout quote (`CheckoutItem` /
/// `QuotedItem` on the server). The delivery fields are only set when the
/// quote was made for an address or pincode.
class CheckoutItem {
  const CheckoutItem({
    required this.postId,
    required this.title,
    this.image = '',
    this.artistName = '',
    this.dimensions,
    this.medium,
    this.sellerId = '',
    this.pricePaise = 0,
    this.unavailable,
    this.deliverable,
    this.shippingPaise = 0,
    this.deliveryDays,
    this.courierName,
    this.deliveryNote,
    this.pincodeIssue = false,
  });

  final String postId;
  final String title;
  final String image;
  final String artistName;

  /// Size and medium as the artist wrote them, for display only.
  final String? dimensions;
  final String? medium;
  final String sellerId;

  /// Buyer-facing price (already includes the platform fee).
  final int pricePaise;

  /// Why this artwork can't be bought, or null when it can.
  final String? unavailable;

  /// Null when delivery was not checked.
  final bool? deliverable;
  final int shippingPaise;
  final int? deliveryDays;
  final String? courierName;

  /// Why it can't be delivered to the chosen address, or null.
  final String? deliveryNote;

  /// True when the courier can't reach the buyer's pincode (as opposed to a
  /// problem with the artwork itself).
  final bool pincodeIssue;

  bool get isAvailable => unavailable == null;

  factory CheckoutItem.fromJson(Map<String, dynamic> json) => CheckoutItem(
    postId: '${json['post_id'] ?? ''}',
    title: json['title'] as String? ?? 'Artwork',
    image: json['image'] as String? ?? '',
    artistName: json['artist_name'] as String? ?? '',
    dimensions: _str(json['dimensions']),
    medium: _str(json['medium']),
    sellerId: json['seller_clerk_id'] as String? ?? '',
    pricePaise: _int(json['price_paise']),
    unavailable: _str(json['unavailable']),
    deliverable: json['deliverable'] as bool?,
    shippingPaise: _int(json['shipping_paise']),
    deliveryDays: _intOrNull(json['delivery_days']),
    courierName: _str(json['courier_name']),
    deliveryNote: _str(json['delivery_note']),
    pincodeIssue: json['pincode_issue'] == true,
  );
}

List<CheckoutItem> _items(Object? json) => [
  for (final i in (json as List<dynamic>? ?? const []))
    if (i is Map<String, dynamic>) CheckoutItem.fromJson(i),
];

/// `GET /api/cart`.
class Cart {
  const Cart({this.items = const [], this.subtotalPaise = 0});

  static const empty = Cart();

  final List<CheckoutItem> items;

  /// Total of the items that can still be bought.
  final int subtotalPaise;

  int get count => items.length;
  List<CheckoutItem> get buyable => [
    for (final i in items)
      if (i.isAvailable) i,
  ];
  bool contains(String postId) => items.any((i) => i.postId == postId);

  factory Cart.fromJson(Map<String, dynamic> json) =>
      Cart(items: _items(json['items']), subtotalPaise: _int(json['subtotal_paise']));
}

/// Price and delivery check for some artworks (`Quote` / `DeliveryCheck` on
/// the server). [address] is set when the quote was made for a saved address.
class Quote {
  const Quote({
    required this.items,
    this.address,
    this.subtotalPaise = 0,
    this.shippingPaise = 0,
    this.totalPaise = 0,
    this.ok = false,
  });

  final List<CheckoutItem> items;
  final Address? address;
  final int subtotalPaise;
  final int shippingPaise;
  final int totalPaise;

  /// True only when every artwork can be bought and delivered.
  final bool ok;

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    items: _items(json['items']),
    address: json['address'] is Map<String, dynamic>
        ? Address.fromJson(json['address'] as Map<String, dynamic>)
        : null,
    subtotalPaise: _int(json['subtotal_paise']),
    shippingPaise: _int(json['shipping_paise']),
    totalPaise: _int(json['total_paise']),
    ok: json['ok'] == true,
  );
}

/// What `POST /api/checkout/pay` answers: the Razorpay order to open.
class PaymentOrder {
  const PaymentOrder({
    required this.orderId,
    required this.amount,
    this.currency = 'INR',
    this.name,
    this.phone,
    this.key,
  });

  /// Razorpay order id (`order_…`).
  final String orderId;

  /// Paise, worked out by the server.
  final int amount;
  final String currency;

  /// Buyer name and phone from the delivery address, to prefill the payment window.
  final String? name;
  final String? phone;

  /// Razorpay key id, if the server sends one (it does not today).
  final String? key;

  factory PaymentOrder.fromJson(Map<String, dynamic> json) => PaymentOrder(
    orderId: '${json['order_id'] ?? ''}',
    amount: _int(json['amount']),
    currency: json['currency'] as String? ?? 'INR',
    name: _str(json['name']),
    phone: _str(json['phone']),
    key: _str(json['key'] ?? json['key_id']),
  );
}

/// What `POST /api/verify-payment` answers.
class PaymentResult {
  const PaymentResult({required this.paymentId, this.recorded = true, this.orderIds = const []});

  final String paymentId;

  /// False when the money was taken but the order rows could not be updated
  /// (the team confirms it by hand).
  final bool recorded;
  final List<String> orderIds;

  factory PaymentResult.fromJson(Map<String, dynamic> json, {required String paymentId}) => PaymentResult(
    paymentId: _str(json['payment_id']) ?? paymentId,
    recorded: json['recorded'] != false,
    orderIds: [for (final o in (json['orders'] as List<dynamic>? ?? const [])) '$o'],
  );
}

/// A row of the `orders` table: one bought artwork.
class Order {
  const Order({
    required this.id,
    this.postId,
    this.itemTitle = 'Order',
    this.itemImage,
    this.itemPaise = 0,
    this.shippingPaise = 0,
    this.amountPaise = 0,
    this.status = 'paid',
    this.deliveryDays,
    this.courierName,
    this.awbCode,
    this.trackingUrl,
    this.shipmentId,
    this.paymentId,
    this.createdAt,
    this.shippingName,
    this.shippingPhone,
    this.shippingAddress,
    this.shippingCity,
    this.shippingState,
    this.shippingPincode,
  });

  final String id;
  final String? postId;
  final String itemTitle;
  final String? itemImage;
  final int itemPaise;
  final int shippingPaise;

  /// What the buyer paid for this artwork, delivery included.
  final int amountPaise;

  /// paid, processing, shipped, delivered, refunded (pending / failed are never listed).
  final String status;
  final int? deliveryDays;
  final String? courierName;
  final String? awbCode;
  final String? trackingUrl;
  final String? shipmentId;
  final String? paymentId;
  final DateTime? createdAt;
  final String? shippingName;
  final String? shippingPhone;
  final String? shippingAddress;
  final String? shippingCity;
  final String? shippingState;
  final String? shippingPincode;

  bool get hasShipment => awbCode != null || shipmentId != null;

  factory Order.fromJson(Map<String, dynamic> json) => Order(
    id: '${json['id'] ?? ''}',
    postId: _str(json['post_id']),
    itemTitle: _str(json['item_title']) ?? 'Order',
    itemImage: _str(json['item_image']),
    itemPaise: _int(json['item_paise']),
    shippingPaise: _int(json['shipping_paise']),
    amountPaise: _int(json['amount_paise']),
    status: _str(json['status']) ?? 'paid',
    deliveryDays: _intOrNull(json['delivery_days']),
    courierName: _str(json['courier_name']),
    awbCode: _str(json['awb_code']),
    trackingUrl: _str(json['tracking_url']),
    shipmentId: _str(json['shiprocket_shipment_id']),
    paymentId: _str(json['razorpay_payment_id']),
    createdAt: DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal(),
    shippingName: _str(json['shipping_name']),
    shippingPhone: _str(json['shipping_phone']),
    shippingAddress: _str(json['shipping_address']),
    shippingCity: _str(json['shipping_city']),
    shippingState: _str(json['shipping_state']),
    shippingPincode: _str(json['shipping_pincode']),
  );
}

/// One courier scan from Shiprocket's live tracking.
class TrackingActivity {
  const TrackingActivity({required this.activity, this.location = '', this.date = ''});

  final String activity;
  final String location;

  /// As Shiprocket writes it, e.g. "2026-01-04 18:22:00".
  final String date;
}

/// `GET /api/orders/{id}`: the order plus the courier's scans, newest first
/// (empty until the parcel is picked up).
class OrderDetail {
  const OrderDetail({required this.order, this.activities = const []});

  final Order order;
  final List<TrackingActivity> activities;

  factory OrderDetail.fromJson(Map<String, dynamic> json) => OrderDetail(
    order: Order.fromJson(json['order'] as Map<String, dynamic>),
    activities: _activities(json['tracking']),
  );

  /// Shiprocket answers `{tracking_data: {shipment_track_activities: […]}}`,
  /// sometimes wrapped in a list or keyed by the shipment id.
  static List<TrackingActivity> _activities(Object? tracking, [int depth = 0]) {
    if (tracking == null || depth > 3) return const [];
    if (tracking is List) {
      for (final t in tracking) {
        final found = _activities(t, depth + 1);
        if (found.isNotEmpty) return found;
      }
      return const [];
    }
    if (tracking is! Map) return const [];
    final list = tracking['shipment_track_activities'];
    if (list is List) {
      return [
        for (final a in list)
          if (a is Map && _str(a['activity']) != null)
            TrackingActivity(
              activity: '${a['activity']}',
              location: '${a['location'] ?? ''}',
              date: '${a['date'] ?? ''}',
            ),
      ];
    }
    for (final v in tracking.values) {
      if (v is Map || v is List) {
        final found = _activities(v, depth + 1);
        if (found.isNotEmpty) return found;
      }
    }
    return const [];
  }
}
