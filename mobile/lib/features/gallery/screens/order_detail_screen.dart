import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/commerce.dart';
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import '../widgets/buy_style.dart';
import 'orders_screen.dart' show StatusChip;

const _timeline = <({String key, String label, IconData icon})>[
  (key: 'paid', label: 'Order Placed', icon: Icons.inventory_2_outlined),
  (key: 'processing', label: 'Artist Preparing', icon: Icons.schedule_rounded),
  (key: 'shipped', label: 'Picked Up by Courier', icon: Icons.local_shipping_outlined),
  (key: 'delivered', label: 'Delivered', icon: Icons.check_circle_outline_rounded),
];
const _statusOrder = ['pending', 'paid', 'processing', 'shipped', 'delivered'];
const _doneGreen = Color(0xFF34D399);

/// One order (website `/orders/{id}`): status timeline, courier tracking,
/// delivery address and what was paid.
class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final async = ref.watch(orderDetailProvider(orderId));
    final detail = async.value;

    Future<void> refresh() async {
      ref.invalidate(orderDetailProvider(orderId));
      await settle(ref.read(orderDetailProvider(orderId).future));
    }

    final Widget body;
    if (detail == null) {
      final error = async.error;
      body = async.hasError && !async.isLoading
          ? PageMessage(
              icon: Icons.receipt_long_outlined,
              title: error is ApiException && error.isNotFound
                  ? 'Order not found'
                  : "Couldn't load this order",
              body: error is ApiException && !error.isNotFound ? error.message : null,
              action: SecondaryButton(label: 'Try again', onPressed: refresh),
            )
          : const CardsSkeleton(heights: [120, 180, 100]);
    } else {
      body = RefreshIndicator(
        onRefresh: refresh,
        color: c.accent,
        child: _OrderBody(detail: detail),
      );
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'My Orders',
          style: TextStyle(color: c.text3, fontSize: 14, fontWeight: FontWeight.w400),
        ),
        titleSpacing: 0,
      ),
      body: SafeArea(child: body),
    );
  }
}

class _OrderBody extends StatelessWidget {
  const _OrderBody({required this.detail});

  final OrderDetail detail;

  Future<void> _openTracking(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.tryParse(url);
    var opened = false;
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } on Exception {
        opened = false;
      }
    }
    if (!opened) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't open the courier's tracking page.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final o = detail.order;
    final current = _statusOrder.indexOf(o.status);
    final image = o.itemImage;
    final postId = o.postId;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xxl),
      children: [
        // Header
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (image != null) ...[
              Semantics(
                button: postId != null,
                label: postId != null ? 'Open ${o.itemTitle}' : null,
                child: GestureDetector(
                  onTap: postId == null ? null : () => context.push(Routes.post(postId)),
                  child: ArtThumb(url: image, width: 72, height: 88),
                ),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.itemTitle, style: serif(context, size: 22)),
                  if (o.createdAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Ordered on ${shortDate(o.createdAt!)}',
                        style: TextStyle(color: c.text4, fontSize: 13),
                      ),
                    ),
                  const SizedBox(height: Insets.sm),
                  Row(
                    children: [
                      Text(
                        rupees(o.amountPaise),
                        style: TextStyle(color: c.accentText, fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: Insets.md),
                      StatusChip(o.status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        // Status timeline (a refunded order has left it)
        const _Section('Order status'),
        if (o.status == 'refunded')
          Text('This order was refunded.', style: TextStyle(color: c.text3, fontSize: 14))
        else
          for (final (i, step) in _timeline.indexed)
            _TimelineStep(
              label: step.label,
              icon: step.icon,
              done: current >= _statusOrder.indexOf(step.key),
              active: current == _statusOrder.indexOf(step.key),
              last: i == _timeline.length - 1,
              note: current == _statusOrder.indexOf(step.key) && o.courierName != null
                  ? 'via ${o.courierName}'
                  : null,
            ),
        if (o.status == 'paid' || o.status == 'processing')
          if (o.deliveryDays != null && o.deliveryDays! > 0)
            Padding(
              padding: const EdgeInsets.only(top: Insets.md),
              child: Text(
                'Usually arrives about ${o.deliveryDays} days after the courier picks it up.',
                style: TextStyle(color: c.text5, fontSize: 12),
              ),
            ),

        // Tracking
        if (o.hasShipment) ...[
          const _Section('Tracking'),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (o.awbCode != null)
                      SelectableText.rich(
                        TextSpan(
                          text: 'AWB: ',
                          children: [
                            TextSpan(
                              text: o.awbCode,
                              style: TextStyle(
                                color: c.text1,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(color: c.text3, fontSize: 13),
                      ),
                    if (o.courierName != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Courier: ${o.courierName}',
                          style: TextStyle(color: c.text3, fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
              if (o.trackingUrl != null)
                SecondaryButton(
                  label: 'Track',
                  icon: Icons.open_in_new_rounded,
                  onPressed: () => _openTracking(context, o.trackingUrl!),
                ),
            ],
          ),
          if (detail.activities.isNotEmpty) ...[
            const SizedBox(height: Insets.lg),
            Text(
              'ACTIVITY',
              style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8),
            ),
            for (final (i, act) in detail.activities.take(6).indexed)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(top: 5),
                      decoration: BoxDecoration(color: i == 0 ? _doneGreen : c.muted, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(act.activity, style: TextStyle(color: c.text2, fontSize: 13)),
                          Text(
                            [act.location, act.date].where((s) => s.isNotEmpty).join(' · '),
                            style: TextStyle(color: c.text4, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: Insets.md),
              child: Text(
                'Courier updates will appear here once the parcel is on its way.',
                style: TextStyle(color: c.text5, fontSize: 12),
              ),
            ),
        ],

        // Delivery address
        if (o.shippingName != null) ...[
          const _Section('Delivery address'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.place_outlined, size: 16, color: c.text3),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.shippingName!,
                      style: TextStyle(color: c.text1, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        ?o.shippingAddress,
                        [
                          [?o.shippingCity, ?o.shippingState].join(', '),
                          ?o.shippingPincode,
                        ].where((s) => s.isNotEmpty).join(' – '),
                      ].where((s) => s.isNotEmpty).join('\n'),
                      style: TextStyle(color: c.text3, fontSize: 13, height: 1.6),
                    ),
                    if (o.shippingPhone != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(o.shippingPhone!, style: TextStyle(color: c.text4, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],

        // Payment
        const _Section('Payment'),
        if (o.itemPaise > 0) ...[
          _Line('Artwork', rupees(o.itemPaise)),
          const SizedBox(height: Insets.sm),
          _Line('Delivery', rupees(o.shippingPaise)),
          const SizedBox(height: Insets.sm),
        ],
        _Line('Amount Paid', rupees(o.amountPaise), strong: true),
        const SizedBox(height: 6),
        Text('via Razorpay · Prepaid', style: TextStyle(color: c.text5, fontSize: 12)),
        if (o.paymentId != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(
              'Payment ID ${o.paymentId}',
              style: TextStyle(color: c.text5, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// Hairline + small capitals that open each part of the page.
class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: Insets.xl, bottom: Insets.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, color: c.border),
          const SizedBox(height: Insets.xl),
          Eyebrow(title),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: c.text3, fontSize: 14)),
        ),
        Text(
          value,
          style: TextStyle(
            color: strong ? c.text1 : c.text2,
            fontSize: strong ? 16 : 14,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.label,
    required this.icon,
    required this.done,
    required this.active,
    required this.last,
    this.note,
  });

  final String label;
  final IconData icon;
  final bool done;
  final bool active;
  final bool last;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = !done ? c.muted : (active ? c.accent : _doneGreen);
    return Semantics(
      label:
          '$label: ${active
              ? 'current step'
              : done
              ? 'done'
              : 'not yet'}',
      child: ExcludeSemantics(
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? color.withValues(alpha: 0.18) : c.card,
                      border: Border.all(width: 2, color: color),
                    ),
                    child: Icon(
                      done ? icon : Icons.circle_outlined,
                      size: done ? 16 : 12,
                      color: done ? color : c.text5,
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        constraints: const BoxConstraints(minHeight: 28),
                        color: done && !active ? _doneGreen : c.border,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: Insets.lg),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 8, bottom: last ? 0 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: done ? c.text1 : c.text4,
                          fontSize: 14,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      if (note != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(note!, style: TextStyle(color: c.text3, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
