import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/commerce.dart';
import '../../feed/providers/feed_providers.dart';
import '../providers/cart_providers.dart';
import '../utils/money.dart';
import '../widgets/buy_style.dart';

/// Label and colour of an order status (website `STATUS_META`).
({String label, Color color}) orderStatusMeta(String status) => switch (status) {
  'paid' => (label: 'Payment Done', color: const Color(0xFF60A5FA)),
  'processing' => (label: 'Preparing', color: const Color(0xFFA78BFA)),
  'shipped' => (label: 'Shipped', color: const Color(0xFF34D399)),
  'delivered' => (label: 'Delivered', color: const Color(0xFF34D399)),
  'failed' => (label: 'Failed', color: const Color(0xFFF87171)),
  'refunded' => (label: 'Refunded', color: const Color(0xFF9CA3AF)),
  _ => (label: 'Pending', color: kWarn),
};

/// "My Orders" (website `/orders`): every artwork the buyer has paid for.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;

    Future<void> refresh() async {
      ref.invalidate(ordersProvider);
      await settle(ref.read(ordersProvider.future));
    }

    Widget body;
    if (!signedIn) {
      body = PageMessage(
        icon: Icons.shopping_bag_outlined,
        title: 'My Orders',
        body: 'Log in to see your orders.',
        action: PrimaryButton(label: 'Log in', onPressed: () => context.push(Routes.login)),
      );
    } else {
      final async = ref.watch(ordersProvider);
      final orders = async.value;
      if (orders == null) {
        body = async.hasError && !async.isLoading
            ? PageMessage(
                icon: Icons.cloud_off_rounded,
                title: "Couldn't load your orders",
                body: async.error is ApiException
                    ? (async.error! as ApiException).message
                    : 'Something went wrong. Please try again.',
                action: SecondaryButton(label: 'Try again', onPressed: refresh),
              )
            : ListView(
                padding: const EdgeInsets.all(Insets.lg),
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      height: 88,
                      margin: const EdgeInsets.only(bottom: Insets.md),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(Radii.card),
                      ),
                    ),
                ],
              );
      } else {
        body = RefreshIndicator(
          onRefresh: refresh,
          color: c.accent,
          child: orders.isEmpty
              ? LayoutBuilder(
                  builder: (_, box) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: box.maxHeight,
                      child: PageMessage(
                        icon: Icons.shopping_bag_outlined,
                        title: 'No orders yet',
                        body: 'Your orders will appear here once you make a purchase.',
                        action: BuyButton(
                          label: 'Browse the gallery',
                          onPressed: () => context.go(Routes.gallery),
                        ),
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xxl),
                  itemCount: orders.length,
                  itemBuilder: (_, i) =>
                      _OrderRow(order: orders[i], onTap: () => context.push('/orders/${orders[i].id}')),
                ),
        );
      }
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('My Orders', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(child: body),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final meta = orderStatusMeta(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: meta.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(
        meta.label,
        style: TextStyle(color: meta.color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});

  final Order order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final o = order;
    final image = o.itemImage;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Insets.lg),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            if (image != null)
              ArtThumb(url: image, width: 52, height: 60)
            else
              Container(
                width: 52,
                height: 60,
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.inventory_2_outlined, size: 22, color: c.accent),
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.itemTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text1, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: Insets.sm,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (o.createdAt != null)
                        Text(shortDate(o.createdAt!), style: TextStyle(color: c.text4, fontSize: 12)),
                      if (o.shippingCity != null)
                        Text('→ ${o.shippingCity}', style: TextStyle(color: c.text4, fontSize: 12)),
                      StatusChip(o.status),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: Insets.md),
            Text(
              rupees(o.amountPaise),
              style: TextStyle(color: c.text1, fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.text4),
          ],
        ),
      ),
    );
  }
}
