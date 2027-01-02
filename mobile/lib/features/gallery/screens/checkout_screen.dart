import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/address.dart';
import '../../../data/models/commerce.dart';
import '../../../data/repositories/address_repository.dart';
import '../../../data/repositories/commerce_repository.dart';
import '../../feed/providers/feed_providers.dart';
import '../../profile/providers/profile_providers.dart' show myAddressProvider;
import '../../profile/widgets/address_form.dart';
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import '../widgets/buy_style.dart';
import '../../../core/theme/ort_icons.dart';

// Checkout, in the order a buyer expects (same as the website's /checkout):
//   1. Delivery address  → checked with the courier for this pincode
//   2. Order summary     → artwork + delivery charges, worked out on the server
//   3. Payment           → Razorpay
// Prices never come from this screen: the server recomputes everything before charging.

/// Razorpay key id (public). `/api/checkout/pay` does not send it, so it is
/// set at build time: `--dart-define=RAZORPAY_KEY_ID=rzp_…`. If the server
/// starts sending `key`, that one is used instead.
const _razorpayKeyId = String.fromEnvironment('RAZORPAY_KEY_ID');

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
final _sixDigits = RegExp(r'^\d{6}$');

const _payMethods = <({String key, String label, String hint, IconData icon})>[
  (key: 'upi', label: 'UPI', hint: 'Google Pay, PhonePe, Paytm, any UPI app', icon: Icons.smartphone_rounded),
  (
    key: 'card',
    label: 'Credit or debit card',
    hint: 'Visa, Mastercard, RuPay',
    icon: Icons.credit_card_rounded,
  ),
  (key: 'netbanking', label: 'Net banking', hint: 'All major banks', icon: Icons.account_balance_outlined),
  (
    key: 'wallet',
    label: 'Wallet',
    hint: 'Paytm, Mobikwik and others',
    icon: Icons.account_balance_wallet_outlined,
  ),
];

/// Result of the courier check for one pincode.
sealed class _Delivery {
  const _Delivery();
}

class _Checking extends _Delivery {
  const _Checking();
}

class _Deliverable extends _Delivery {
  const _Deliverable({required this.days, required this.shippingPaise});
  final int? days;
  final int shippingPaise;
}

class _NotDeliverable extends _Delivery {
  const _NotDeliverable({required this.notes, required this.total, required this.pincodeFault});
  final List<({String postId, String title, String note})> notes;
  final int total;

  /// The courier can't reach this pincode (false = the artwork itself can't be shipped yet).
  final bool pincodeFault;
}

class _CheckFailed extends _Delivery {
  const _CheckFailed(this.message);
  final String message;
}

/// A finished Razorpay payment waiting to be confirmed by our server.
typedef _Paid = ({String orderId, String paymentId, String signature});

/// Address → Summary → Payment. With [buyPostId] ("Buy Now") only that
/// artwork is bought; otherwise the cart is checked out.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, this.buyPostId});

  final String? buyPostId;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  int _step = 1;

  List<String>? _postIds; // null = still loading
  List<CheckoutItem> _items = const [];
  String? _loadError;

  List<Address>? _addresses; // null = still loading
  String? _addressError;
  String? _selectedId;
  bool _showForm = false;

  /// Delivery answer per pincode, filled in as soon as an address is on screen.
  final Map<String, _Delivery> _delivery = {};

  Quote? _quote;
  bool _checking = false;
  String? _error;

  String _method = 'upi';
  bool _paying = false;
  Razorpay? _razorpay;

  /// Set when Razorpay took the money but our server has not confirmed it yet.
  _Paid? _paid;
  bool _verifying = false;
  PaymentResult? _done;

  CommerceRepository get _repo => ref.read(commerceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    if (ref.read(viewerIdProvider) != null) {
      _loadOrder();
      _loadAddresses();
    }
  }

  @override
  void dispose() {
    _razorpay?.clear();
    super.dispose();
  }

  // ── Loading ──

  /// What are we buying?
  Future<void> _loadOrder() async {
    setState(() {
      _postIds = null;
      _loadError = null;
    });
    try {
      final buy = widget.buyPostId;
      final List<String> ids;
      if (buy != null && _uuid.hasMatch(buy)) {
        ids = [buy];
      } else {
        ids = [for (final i in (await _repo.cart()).buyable) i.postId];
      }
      if (!mounted) return;
      setState(() => _postIds = ids);
      if (ids.isEmpty) return;
      _checkAllAddresses(); // no-op until the addresses are in; they run it themselves then
      final items = await _repo.checkoutItems(ids);
      if (!mounted) return;
      setState(() => _items = items);
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _loadAddresses() async {
    setState(() => _addressError = null);
    try {
      final all = await ref.read(addressRepositoryProvider).list();
      if (!mounted) return;
      setState(() {
        _addresses = all;
        _selectedId = (all.where((a) => a.isDefault).firstOrNull ?? all.firstOrNull)?.id;
        if (all.isEmpty) _showForm = true;
      });
      _checkAllAddresses();
    } on ApiException catch (e) {
      if (mounted) setState(() => _addressError = e.message);
    }
  }

  // ── Step 1: delivery check ──

  /// Check every saved address as soon as we know what is being bought.
  void _checkAllAddresses() {
    final ids = _postIds;
    if (ids == null || ids.isEmpty) return;
    final pins = {
      for (final a in _addresses ?? const <Address>[])
        if (_sixDigits.hasMatch(a.pincode)) a.pincode,
    };
    for (final pin in pins) {
      _checkPin(pin);
    }
  }

  /// Ask the courier (through our server) whether this pincode can be reached.
  Future<void> _checkPin(String pincode) async {
    final ids = _postIds;
    if (ids == null || ids.isEmpty) return;
    setState(() => _delivery[pincode] = const _Checking());
    _Delivery result;
    try {
      final q = await _repo.checkPincode(ids, pincode);
      if (q.ok) {
        final days = q.items.fold(0, (m, i) => (i.deliveryDays ?? 0) > m ? i.deliveryDays! : m);
        result = _Deliverable(days: days == 0 ? null : days, shippingPaise: q.shippingPaise);
      } else {
        final bad = q.items.where((i) => i.deliverable != true).toList();
        result = _NotDeliverable(
          total: q.items.length,
          pincodeFault: bad.every((i) => i.pincodeIssue),
          notes: [
            for (final i in bad)
              (postId: i.postId, title: i.title, note: i.deliveryNote ?? "Can't be delivered here."),
          ],
        );
      }
    } on ApiException catch (e) {
      result = _CheckFailed(e.message);
    }
    // The order changed while we were asking (an artwork was dropped): this answer is stale
    if (!mounted || !identical(ids, _postIds)) return;
    setState(() => _delivery[pincode] = result);
  }

  void _select(Address a) => setState(() {
    _selectedId = a.id;
    _quote = null;
    _error = null;
  });

  void _addressSaved(Address saved) {
    setState(() {
      _addresses = [saved, ...(_addresses ?? const <Address>[]).where((a) => a.id != saved.id)];
      _selectedId = saved.id;
      _showForm = false;
      _quote = null;
      _error = null;
    });
    if (_sixDigits.hasMatch(saved.pincode)) _checkPin(saved.pincode);
  }

  Future<void> _deleteAddress(Address a) async {
    final c = context.colors;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1C),
        title: const Text('Remove this address?'),
        content: Text('${a.name}\n${a.oneLine}', style: TextStyle(color: c.text3)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Remove', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ref.read(addressRepositoryProvider).delete(a.id);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    }
    if (!mounted) return;
    ref.invalidate(myAddressProvider);
    setState(() {
      final next = [
        for (final x in _addresses ?? const <Address>[])
          if (x.id != a.id) x,
      ];
      _addresses = next;
      if (_selectedId == a.id) {
        _selectedId = next.firstOrNull?.id;
        _quote = null;
      }
      if (next.isEmpty) _showForm = true;
    });
  }

  /// Drop the artworks that can't go to this address; the checks run again for what is left.
  void _continueWithout(List<String> badIds) {
    final ids = _postIds;
    if (ids == null) return;
    final next = [
      for (final id in ids)
        if (!badIds.contains(id)) id,
    ];
    setState(() {
      _postIds = next;
      _items = [
        for (final i in _items)
          if (next.contains(i.postId)) i,
      ];
      _delivery.clear();
      _quote = null;
    });
    _checkAllAddresses();
  }

  /// Step 1 → 2: price the order for the chosen address (the server checks delivery again).
  Future<void> _toSummary() async {
    final ids = _postIds;
    final address = _selected;
    if (ids == null || address == null || _checking) return;
    setState(() {
      _checking = true;
      _error = null;
      _quote = null;
    });
    try {
      final q = await _repo.quote(ids, address.id);
      if (!mounted) return;
      setState(() {
        _quote = q;
        if (q.ok) {
          _step = 2;
        } else {
          _error = "Some artworks can't be delivered to this address. Please review your order.";
        }
      });
      if (!q.ok) _recheck(address.pincode);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _recheck(String pincode) {
    if (_sixDigits.hasMatch(pincode)) _checkPin(pincode);
  }

  // ── Step 3: payment ──

  Future<void> _pay() async {
    final ids = _postIds;
    final quote = _quote;
    final address = quote?.address ?? _selected;
    if (ids == null || quote == null || address == null || _paying || _paid != null) return;
    setState(() {
      _paying = true;
      _error = null;
    });

    final PaymentOrder order;
    try {
      // The server re-checks price and delivery, records the order as pending
      // and opens a Razorpay order for exactly that total.
      order = await _repo.pay(ids, address.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _paying = false;
        _error = e.message;
        if (e.statusCode == 409) {
          // Something changed since the summary (price, delivery): show it again
          _quote = null;
          _delivery.clear();
          _step = 1;
        }
      });
      if (e.statusCode == 409) _checkAllAddresses();
      return;
    }
    if (!mounted) return;

    final key = order.key ?? _razorpayKeyId;
    if (key.isEmpty || order.orderId.isEmpty) {
      setState(() {
        _paying = false;
        _error = 'Payments are not set up in this version of the app yet. You have not been charged.';
      });
      return;
    }

    final razorpay = _razorpay ??= Razorpay()
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess)
      ..on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError);
    final email = ref.read(authRepositoryProvider).currentUser?.email;
    razorpay.open({
      'key': key,
      'order_id': order.orderId,
      'amount': order.amount,
      'currency': order.currency,
      'name': 'Ortists',
      'description': ids.length == 1
          ? (quote.items.firstOrNull?.title ?? 'Artwork')
          : '${ids.length} artworks',
      'prefill': {
        'name': ?order.name,
        'contact': ?order.phone,
        if (email != null && email.isNotEmpty) 'email': email,
        // Not for UPI: since Feb 2026 Android apps can only pay by opening a UPI app
        // (the typed-UPI-ID "collect" flow is gone), and pre-selecting UPI asked for that old flow.
        if (_method != 'upi') 'method': _method,
      },
      'theme': {'color': '#161513'}, // the app's background, so the window doesn't flash a colour
    });
    // _paying stays on until Razorpay calls one of the two handlers below
  }

  void _onPaymentSuccess(PaymentSuccessResponse r) {
    if (!mounted) return;
    final orderId = r.orderId, paymentId = r.paymentId, signature = r.signature;
    if (orderId == null || paymentId == null || signature == null) {
      setState(() {
        _paying = false;
        _error =
            'We could not confirm your payment. If money was deducted, contact support'
            '${paymentId == null ? '' : ' with payment ID $paymentId'}.';
      });
      return;
    }
    setState(() {
      _paying = false;
      _paid = (orderId: orderId, paymentId: paymentId, signature: signature);
    });
    _verify();
  }

  void _onPaymentError(PaymentFailureResponse r) {
    if (!mounted) return;
    final description = r.error?['description'];
    setState(() {
      _paying = false;
      _error = switch (r.code) {
        Razorpay.PAYMENT_CANCELLED => 'Payment cancelled. You have not been charged. Tap Pay to try again.',
        Razorpay.NETWORK_ERROR => 'No internet connection. The payment did not go through. Please try again.',
        _ =>
          'The payment did not go through'
              '${description is String && description.isNotEmpty ? ': $description' : '.'}'
              ' Please try again.',
      };
    });
  }

  /// Tells our server about the finished payment. Can be repeated safely.
  Future<void> _verify() async {
    final paid = _paid;
    if (paid == null || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final result = await _repo.verifyPayment(
        orderId: paid.orderId,
        paymentId: paid.paymentId,
        signature: paid.signature,
      );
      if (!mounted) return;
      // Bought artworks have left the cart
      ref.invalidate(cartProvider);
      ref.invalidate(ordersProvider);
      setState(() => _done = result);
    } on ApiException {
      if (mounted) {
        setState(
          () => _error =
              'We could not confirm your payment. Do not pay again. '
              'If money was deducted, contact support with payment ID ${paid.paymentId}.',
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  // ── Build ──

  Address? get _selected => _addresses?.where((a) => a.id == _selectedId).firstOrNull;

  void _back() {
    if (_step == 1 || _done != null) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.gallery);
      }
    } else {
      setState(() => _step -= 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;
    // Arrived as a guest and logged in from here: start now
    ref.listen(viewerIdProvider, (prev, next) {
      if (prev == null && next != null) {
        _loadOrder();
        _loadAddresses();
      }
    });
    final ids = _postIds;

    Widget body;
    if (!signedIn) {
      body = PageMessage(
        icon: Icons.lock_outline_rounded,
        title: 'Checkout',
        body: 'Log in to buy this artwork.',
        action: PrimaryButton(label: 'Log in', onPressed: () => context.push(Routes.login)),
      );
    } else if (_done != null) {
      body = _doneView(_done!);
    } else if (_loadError != null) {
      body = PageMessage(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load your order",
        body: _loadError,
        action: SecondaryButton(label: 'Try again', onPressed: _loadOrder),
      );
    } else if (ids == null) {
      body = const CardsSkeleton(heights: [96, 160, 120]);
    } else if (ids.isEmpty) {
      body = PageMessage(
        title: 'Nothing to check out',
        body: 'Add an artwork to your cart, or choose Buy Now on a listing.',
        action: BuyButton(label: 'Browse the gallery', onPressed: () => context.go(Routes.gallery)),
      );
    } else {
      body = _steps();
    }

    final inFlow = signedIn && _done == null && ids != null && ids.isNotEmpty && _loadError == null;
    return PopScope(
      canPop: !inFlow || _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_paying && !_verifying && _step > 1) setState(() => _step -= 1);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          backgroundColor: c.bg,
          surfaceTintColor: Colors.transparent,
          leading: _done != null
              ? const SizedBox.shrink()
              : IconButton(
                  icon: const OrtIcon(OrtGlyph.back),
                  tooltip: !inFlow || _step == 1
                      ? 'Back'
                      : _step == 2
                      ? 'Change address'
                      : 'Back to summary',
                  onPressed: _paying || _verifying ? null : _back,
                ),
          title: inFlow && _step > 1
              ? Text(
                  _step == 2 ? 'Change address' : 'Back to summary',
                  style: TextStyle(color: c.text4, fontSize: 14, fontWeight: FontWeight.w400),
                )
              : null,
          titleSpacing: 0,
        ),
        body: SafeArea(child: body),
      ),
    );
  }

  Widget _steps() {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xxl),
      children: [
        Eyebrow('Secure checkout', color: c.accentText),
        const SizedBox(height: 6),
        Text('Checkout', style: serif(context, size: 30)),
        const SizedBox(height: Insets.lg),
        _StepsBar(step: _step),
        const SizedBox(height: Insets.lg),
        Divider(height: 1, color: c.border),
        const SizedBox(height: Insets.xl),
        if (_error != null) ...[
          ErrorBanner(
            _error!,
            action: _paid != null && !_verifying ? TextLink('Check again', onTap: _verify) : null,
          ),
          const SizedBox(height: Insets.xl),
        ],
        ...switch (_step) {
          1 => _addressStep(),
          2 => _summaryStep(),
          _ => _paymentStep(),
        },
        const SizedBox(height: Insets.xxl),
        _orderCard(),
      ],
    );
  }

  // ───────── Step 1: address ─────────

  List<Widget> _addressStep() {
    final c = context.colors;
    final addresses = _addresses;
    final selected = _selected;
    final d = selected == null ? null : _delivery[selected.pincode];
    final canContinue = selected != null && !_showForm && !_checking && d is _Deliverable;
    final blocked = _items.where((i) => !i.isAvailable).toList();

    return [
      const _Heading(
        'Delivery address',
        note: 'We check each address with our courier partner before you pay.',
      ),
      if (_addressError != null)
        Padding(
          padding: const EdgeInsets.only(top: Insets.lg),
          child: ErrorBanner(_addressError!, action: TextLink('Try again', onTap: _loadAddresses)),
        )
      else if (addresses == null)
        const Padding(
          padding: EdgeInsets.only(top: Insets.lg),
          child: CardsSkeleton(heights: [76, 76], scrollable: false),
        )
      else ...[
        for (final a in addresses)
          _AddressRow(
            address: a,
            selected: a.id == _selectedId,
            delivery: _delivery[a.pincode],
            onSelect: () => _select(a),
            onRemove: () => _deleteAddress(a),
            onRetry: () => _checkPin(a.pincode),
            onDrop: a.id == _selectedId ? _continueWithout : null,
          ),
        if (_showForm) ...[
          const SizedBox(height: Insets.xl),
          Text(
            'New address',
            style: TextStyle(color: c.text1, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: Insets.lg),
          AddressForm(
            onSaved: _addressSaved,
            onCancel: addresses.isEmpty ? null : () => setState(() => _showForm = false),
            saveLabel: 'Save address',
          ),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: TextLink(
              'Add a new address',
              icon: Icons.add_rounded,
              onTap: () => setState(() => _showForm = true),
            ),
          ),
        if (blocked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Insets.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.warning_amber_rounded, size: 15, color: kWarn),
                ),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    blocked.map((i) => '${i.title}: ${i.unavailable}').join(' '),
                    style: const TextStyle(color: kWarn, fontSize: 14, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        if (!_showForm) ...[
          const SizedBox(height: Insets.xl),
          BuyButton(
            loading: _checking || (selected != null && d is _Checking),
            trailingIcon: canContinue ? Icons.arrow_forward_rounded : null,
            onPressed: canContinue ? _toSummary : null,
            label: _checking
                ? 'One moment…'
                : selected == null
                ? 'Choose a delivery address'
                : switch (d) {
                    _Checking() => 'Checking delivery to ${selected.pincode}…',
                    _NotDeliverable(:final pincodeFault) =>
                      pincodeFault
                          ? 'Choose an address we can deliver to'
                          : "This order can't be shipped yet",
                    _ => 'Deliver to this address',
                  },
          ),
        ],
      ],
    ];
  }

  // ───────── Step 2: summary ─────────

  List<Widget> _summaryStep() {
    final c = context.colors;
    final quote = _quote;
    final a = quote?.address ?? _selected;
    if (quote == null || a == null) return const [];
    return [
      const _Heading('Review your order'),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow('Delivering to', color: c.text5),
                  const SizedBox(height: Insets.sm),
                  Text(
                    a.name,
                    style: TextStyle(color: c.text1, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${a.addressLine}, ${a.city}, ${a.state} – ${a.pincode}',
                    style: TextStyle(color: c.text3, fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 4),
                  Text(a.phone, style: TextStyle(color: c.text5, fontSize: 12)),
                ],
              ),
            ),
            TextLink('Change', onTap: () => setState(() => _step = 1)),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Eyebrow('Delivery', color: c.text5),
            for (final i in quote.items)
              Padding(
                padding: const EdgeInsets.only(top: Insets.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(Icons.local_shipping_outlined, size: 15, color: c.text5),
                    ),
                    const SizedBox(width: Insets.sm),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: i.title,
                          children: [
                            TextSpan(
                              text: i.deliveryDays != null && i.deliveryDays! > 0
                                  ? '  ·  about ${i.deliveryDays} days'
                                  : '  ·  standard delivery',
                              style: TextStyle(color: c.text5),
                            ),
                          ],
                        ),
                        style: TextStyle(color: c.text2, fontSize: 14, height: 1.4),
                      ),
                    ),
                    const SizedBox(width: Insets.md),
                    Text(rupees(i.shippingPaise), style: TextStyle(color: c.text2, fontSize: 14)),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: Insets.xl),
      BuyButton(
        label: 'Continue to payment',
        trailingIcon: Icons.arrow_forward_rounded,
        onPressed: () => setState(() {
          _error = null;
          _step = 3;
        }),
      ),
    ];
  }

  // ───────── Step 3: payment ─────────

  List<Widget> _paymentStep() {
    final c = context.colors;
    final quote = _quote;
    if (quote == null) return const [];
    final locked = _paying || _verifying || _paid != null;
    return [
      const _Heading('Payment method', note: 'You can still switch method inside the payment window.'),
      for (final m in _payMethods)
        Semantics(
          inMutuallyExclusiveGroup: true,
          checked: _method == m.key,
          child: InkWell(
            onTap: locked ? null : () => setState(() => _method = m.key),
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(vertical: Insets.md),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  _RadioDot(on: _method == m.key),
                  const SizedBox(width: Insets.lg),
                  Icon(m.icon, size: 18, color: _method == m.key ? c.accentText : c.text5),
                  const SizedBox(width: Insets.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.label,
                          style: TextStyle(
                            color: _method == m.key ? c.text1 : c.text2,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(m.hint, style: TextStyle(color: c.text5, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      const SizedBox(height: Insets.xl),
      if (_paid != null)
        // The money has left the buyer's account: never offer to pay a second time
        BuyButton(
          label: _verifying ? 'Confirming your payment…' : 'Check payment again',
          loading: _verifying,
          onPressed: _verifying ? null : _verify,
        )
      else
        BuyButton(
          label: _paying ? 'Opening payment…' : 'Pay ${rupees(quote.totalPaise)}',
          loading: _paying,
          onPressed: _paying ? null : _pay,
        ),
      const SizedBox(height: Insets.lg),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_user_outlined, size: 13, color: c.text5),
          const SizedBox(width: 6),
          Text('Secured by Razorpay', style: TextStyle(color: c.text5, fontSize: 12)),
        ],
      ),
    ];
  }

  // ───────── Order summary (always visible) ─────────

  Widget _orderCard() {
    final c = context.colors;
    final quote = _step > 1 ? _quote : null;
    final items = quote?.items ?? _items;
    final selected = _selected;
    final d = selected == null ? null : _delivery[selected.pincode];
    final subtotal =
        quote?.subtotalPaise ?? items.where((i) => i.isAvailable).fold<int>(0, (s, i) => s + i.pricePaise);
    final shipping = quote?.shippingPaise ?? (d is _Deliverable ? d.shippingPaise : null);

    Widget line(String label, String value, {bool muted = false}) => Padding(
      padding: const EdgeInsets.only(top: Insets.md),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: c.text3, fontSize: 14)),
          ),
          Text(value, style: TextStyle(color: muted ? c.text5 : c.text2, fontSize: 14)),
        ],
      ),
    );

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Eyebrow('Your order${items.length > 1 ? ' · ${items.length} artworks' : ''}'),
          const SizedBox(height: Insets.sm),
          if (items.isEmpty)
            Container(
              height: 64,
              margin: const EdgeInsets.only(top: Insets.md),
              decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(6)),
            ),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(top: Insets.md),
              child: Row(
                children: [
                  Opacity(
                    opacity: i.isAvailable ? 1 : 0.55,
                    child: ArtThumb(url: i.image, width: 56, height: 64, radius: 6),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Opacity(
                      opacity: i.isAvailable ? 1 : 0.55,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: serif(context, size: 15),
                          ),
                          if (i.artistName.isNotEmpty)
                            Text(
                              i.artistName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.text5, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Insets.md),
                  Text(
                    i.isAvailable ? rupees(i.pricePaise) : 'Unavailable',
                    style: TextStyle(
                      color: i.isAvailable ? c.text2 : c.text5,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: Insets.sm),
            child: Divider(height: 1, color: c.border),
          ),
          line('Subtotal', rupees(subtotal)),
          line('Delivery', shipping == null ? 'After address' : rupees(shipping), muted: shipping == null),
          line('Service charges and taxes', 'Included', muted: true),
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
                  'Total',
                  style: TextStyle(color: c.text1, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              Text(rupees(quote?.totalPaise ?? subtotal + (shipping ?? 0)), style: serif(context, size: 24)),
            ],
          ),
        ],
      ),
    );
  }

  // ───────── Payment done ─────────

  Widget _doneView(PaymentResult done) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: kOk.withValues(alpha: 0.14), shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 26, color: kOk),
              ),
            ),
            const SizedBox(height: Insets.xl),
            Text('Thank you', textAlign: TextAlign.center, style: serif(context, size: 32)),
            const SizedBox(height: Insets.md),
            Text(
              done.recorded
                  ? 'Your payment was received. The artist will pack and ship your artwork.'
                  : 'Your payment was received, but we could not update your order automatically. '
                        'Our team will confirm it shortly.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text3, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: Insets.sm),
            SelectableText(
              'Payment ID ${done.paymentId}',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text5, fontSize: 12),
            ),
            const SizedBox(height: 36),
            BuyButton(label: 'View your orders', onPressed: () => context.pushReplacement('/orders')),
            const SizedBox(height: Insets.sm),
            Center(
              child: TextLink(
                'Continue browsing',
                color: c.text3,
                underline: true,
                onTap: () => context.go(Routes.gallery),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ───────────────────────── pieces ───────────────────────── */

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: Insets.lg),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: serif(context, size: 20)),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(note!, style: TextStyle(color: c.text4, fontSize: 14, height: 1.4)),
            ),
        ],
      ),
    );
  }
}

/// "Address — Summary — Payment", with the current step marked.
class _StepsBar extends StatelessWidget {
  const _StepsBar({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const labels = ['Address', 'Summary', 'Payment'];
    return Semantics(
      label: 'Checkout steps: step $step of 3, ${labels[step - 1]}',
      child: ExcludeSemantics(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Insets.sm,
          runSpacing: Insets.sm,
          children: [
            for (final (i, label) in labels.indexed) ...[
              if (i > 0) Container(width: 16, height: 1, color: c.muted),
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(width: 2, color: i + 1 == step ? kBuyBg : Colors.transparent),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (i + 1 < step)
                      const Icon(Icons.check_rounded, size: 14, color: kOk)
                    else
                      Text(
                        '0${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          color: i + 1 == step ? c.accentText : c.text6,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: i + 1 == step ? FontWeight.w600 : FontWeight.w500,
                        color: i + 1 == step
                            ? c.text1
                            : i + 1 < step
                            ? c.text3
                            : c.text5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Icon(
      on ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
      size: 20,
      color: on ? c.text1 : c.text5,
    );
  }
}

/// One saved address with the courier's answer right under it.
class _AddressRow extends StatelessWidget {
  const _AddressRow({
    required this.address,
    required this.selected,
    required this.delivery,
    required this.onSelect,
    required this.onRemove,
    required this.onRetry,
    required this.onDrop,
  });

  final Address address;
  final bool selected;
  final _Delivery? delivery;
  final VoidCallback onSelect;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final void Function(List<String> badIds)? onDrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = address;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        onTap: onSelect,
        child: Container(
          padding: const EdgeInsets.only(top: Insets.lg, bottom: Insets.md),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: _RadioDot(on: selected),
              ),
              const SizedBox(width: Insets.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: a.name,
                        children: [
                          TextSpan(
                            text: '   ${a.label.toUpperCase()}',
                            style: TextStyle(
                              color: c.text5,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        color: selected ? c.text1 : c.text2,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${a.addressLine}, ${a.city}, ${a.state} – ${a.pincode}',
                      style: TextStyle(color: c.text3, fontSize: 14, height: 1.5),
                    ),
                    const SizedBox(height: 4),
                    Text(a.phone, style: TextStyle(color: c.text5, fontSize: 12)),
                    _DeliveryStatus(d: delivery, pincode: a.pincode, onRetry: onRetry, onDrop: onDrop),
                    Semantics(
                      button: true,
                      label: 'Remove address of ${a.name}',
                      excludeSemantics: true,
                      child: TextLink('Remove', color: c.text5, underline: true, onTap: onRemove),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under an address: can the courier reach this pincode, and if not, why.
class _DeliveryStatus extends StatelessWidget {
  const _DeliveryStatus({required this.d, required this.pincode, this.onRetry, this.onDrop});

  final _Delivery? d;
  final String pincode;
  final VoidCallback? onRetry;
  final void Function(List<String> badIds)? onDrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = this.d;

    Widget row(Widget icon, String text, Color color, {FontWeight? weight}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: icon),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: color, fontSize: 12, height: 1.4, fontWeight: weight),
          ),
        ),
      ],
    );

    final Widget child;
    switch (d) {
      case null:
        if (RegExp(r'^\d{6}$').hasMatch(pincode)) return const SizedBox.shrink();
        child = row(
          const Icon(Icons.warning_amber_rounded, size: 13, color: kWarn),
          'This address has an invalid pincode. Please add it again with a 6-digit pincode.',
          kWarn,
        );
      case _Checking():
        child = row(
          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: c.text5)),
          'Checking delivery to $pincode…',
          c.text5,
        );
      case _Deliverable(:final days, :final shippingPaise):
        child = row(
          const Icon(Icons.check_rounded, size: 13, color: kOk),
          'Delivers here${days != null ? ' in about $days days' : ''}  ·  ${rupees(shippingPaise)} delivery',
          kOk,
        );
      case _CheckFailed(:final message):
        child = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row(Icon(Icons.warning_amber_rounded, size: 13, color: c.danger), message, c.danger),
            if (onRetry != null) TextLink('Try again', underline: true, onTap: onRetry),
          ],
        );
      case _NotDeliverable(:final notes, :final total, :final pincodeFault):
        final all = notes.length == total;
        child = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row(
              const Icon(Icons.warning_amber_rounded, size: 13, color: kWarn),
              !pincodeFault
                  ? (total == 1
                        ? "This artwork can't be shipped yet"
                        : "${notes.length} of $total artworks can't be shipped yet")
                  : all
                  ? "We don't deliver to $pincode yet"
                  : "${notes.length} of $total artworks can't be delivered to $pincode",
              kWarn,
              weight: FontWeight.w600,
            ),
            if (!all || total == 1)
              for (final n in notes)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${total > 1 ? '${n.title}: ' : ''}${n.note}',
                    style: TextStyle(color: c.text4, fontSize: 12, height: 1.5),
                  ),
                ),
            if (!all && onDrop != null)
              TextLink(
                'Continue without ${notes.length == 1 ? 'it' : 'them'}',
                underline: true,
                onTap: () => onDrop!([for (final n in notes) n.postId]),
              ),
          ],
        );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(liveRegion: d is! _Checking, child: child),
    );
  }
}
