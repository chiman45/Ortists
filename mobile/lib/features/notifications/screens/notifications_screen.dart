import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/app_notification.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/providers/feed_providers.dart';
import '../../hiring/providers/hiring_providers.dart';
import '../providers/notification_providers.dart';
import '../../../app/navigation.dart';

/// Where a notification opens, as a website path — a port of `notifLink` in
/// the website's `MainHeader.tsx`.
String notificationLink(AppNotification n, {bool useLink = true}) {
  final link = n.link;
  if (useLink && link != null && link.startsWith('/')) return link;
  final id = n.postId;
  switch (n.type) {
    case 'like' || 'comment' || 'mention':
      return id != null ? '/feed/$id' : '/feed';
    case 'follow': // post_id holds the follower's id
      return id != null ? '/u/$id' : '/feed';
    case 'commission' || 'message':
      return id != null ? '/hiring/projects/$id' : '/hiring?tab=projects';
    case 'milestone':
      return id != null ? '/hiring/projects/$id' : '/hiring';
    case 'purchase' || 'order' || 'artwork_inquiry':
      return '/hiring';
    default:
      return '/feed';
  }
}

/// "just now", "5m ago", "3h ago", "2d ago" — same wording as the website.
String notificationAge(DateTime at) {
  final m = DateTime.now().difference(at).inMinutes;
  if (m < 1) return 'just now';
  if (m < 60) return '${m}m ago';
  final h = m ~/ 60;
  if (h < 24) return '${h}h ago';
  return '${h ~/ 24}d ago';
}

/// Icon + tint per notification type (status tints, as on the website).
({IconData icon, Color color}) _meta(BuildContext context, String type) {
  final c = context.colors;
  const rose = Color(0xFFF43F5E), blue = Color(0xFF60A5FA), amber = Color(0xFFF59E0B);
  return switch (type) {
    'like' => (icon: Icons.favorite_rounded, color: rose),
    'comment' => (icon: Icons.chat_bubble_rounded, color: blue),
    'follow' => (icon: Icons.person_rounded, color: c.accentText),
    'mention' => (icon: Icons.alternate_email_rounded, color: amber),
    'commission' => (icon: Icons.work_rounded, color: c.success),
    'message' => (icon: Icons.mail_rounded, color: blue),
    'milestone' => (icon: Icons.emoji_events_rounded, color: amber),
    'purchase' => (icon: Icons.payments_rounded, color: c.success),
    'order' => (icon: Icons.inventory_2_rounded, color: c.success),
    'artwork_inquiry' => (icon: Icons.palette_rounded, color: c.accentText),
    _ => (icon: Icons.notifications_rounded, color: c.accentText),
  };
}

/// The signed-in user's notifications. Tapping one marks it read and opens
/// what it is about.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  /// Opens a website path inside the app. Returns false for a path the app has no screen for.
  static bool _go(BuildContext context, WidgetRef ref, String link) {
    final uri = Uri.tryParse(link);
    if (uri == null) return false;
    final seg = uri.pathSegments;
    if (seg.isEmpty) return false;
    switch (seg.first) {
      case 'feed':
        seg.length > 1 ? context.openOnce(Routes.post(seg[1])) : context.go(Routes.feed);
        return true;
      case 'u' when seg.length > 1:
        context.push('/u/${seg[1]}');
        return true;
      case 'hiring':
        if (seg.length > 2 && seg[1] == 'projects') {
          context.push('/hiring/projects/${seg[2]}');
        } else {
          // "requests" is what the older panel API calls the same tab
          final tab = uri.queryParameters['tab'];
          if (tab == 'projects' || tab == 'requests') {
            ref.read(showMyProjectsProvider.notifier).request();
            context.go('${Routes.hiring}?tab=projects');
          } else {
            context.go(Routes.hiring);
          }
        }
        return true;
    }
    return false;
  }

  void _open(BuildContext context, WidgetRef ref, AppNotification n) {
    ref.read(notificationsProvider.notifier).markRead(n.id);
    // A link the app can't show falls back to where that kind of notification normally goes
    if (!_go(context, ref, notificationLink(n))) _go(context, ref, notificationLink(n, useLink: false));
  }

  Future<void> _reload(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(notificationsProvider.notifier).reload();
    } on ApiException catch (e) {
      if (context.mounted) _snack(context, e.message);
    }
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;
    final async = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    final list = async.value;

    final Widget body;
    if (!signedIn) {
      body = _Message(
        icon: Icons.notifications_none_rounded,
        title: 'Log in to see your notifications',
        text: 'Likes, comments, new followers and commission updates show up here.',
        actionLabel: 'Log in',
        onAction: () => requireLogin(context, ref, action: 'see your notifications'),
      );
    } else if (list == null) {
      body = async.hasError
          ? _Message(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load your notifications',
              text: async.error is ApiException
                  ? (async.error! as ApiException).message
                  : 'Something went wrong. Please try again.',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(notificationsProvider),
            )
          : const ListSkeleton();
    } else {
      body = RefreshIndicator(
        onRefresh: () => _reload(context, ref),
        child: list.isEmpty
            ? LayoutBuilder(
                builder: (_, box) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: box.maxHeight,
                    child: const _Message(
                      icon: Icons.notifications_none_rounded,
                      title: "You're all caught up",
                      text: 'Likes, comments, new followers and commission updates show up here.',
                    ),
                  ),
                ),
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: list.length,
                itemBuilder: (_, i) =>
                    _NotificationTile(n: list[i], onTap: () => _open(context, ref, list[i])),
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (signedIn && unread > 0)
            TextButton(
              onPressed: () async {
                try {
                  await ref.read(notificationsProvider.notifier).markAllRead();
                } on ApiException catch (e) {
                  if (context.mounted) _snack(context, e.message);
                }
              },
              style: TextButton.styleFrom(foregroundColor: c.accentText, minimumSize: const Size(44, 44)),
              child: const Text('Mark all read'),
            ),
          const SizedBox(width: Insets.sm),
        ],
      ),
      body: body,
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.n, required this.onTap});

  final AppNotification n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = _meta(context, n.type);
    final avatar = n.actorAvatar;

    final typeIcon = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: m.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(m.icon, size: 20, color: m.color),
    );

    return Semantics(
      button: true,
      label: n.read ? null : 'Unread',
      child: Material(
        color: n.read ? Colors.transparent : c.card,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (avatar == null || avatar.isEmpty)
                  typeIcon
                else
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      children: [
                        ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: avatar,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => ColoredBox(color: c.subtle),
                            errorWidget: (_, _, _) => typeIcon,
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(m.color.withValues(alpha: 0.25), c.bg),
                              shape: BoxShape.circle,
                              border: Border.all(color: c.bg, width: 2),
                            ),
                            child: Icon(m.icon, size: 10, color: m.color),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n.text,
                        style: TextStyle(
                          color: c.text1,
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: n.read ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                      if ((n.subText ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            n.subText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text4, fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(notificationAge(n.createdAt), style: TextStyle(color: c.text5, fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(width: Insets.sm),
                if (!n.read)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: c.text1, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title, text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: c.text6),
            const SizedBox(height: Insets.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text2, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text5, fontSize: 13, height: 1.4),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Insets.lg),
              PrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
