import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../data/models/app_notification.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../feed/providers/feed_providers.dart';

/// The signed-in user's latest notifications, newest first (empty for guests).
/// Checked again every 30 seconds, like the website's bell.
final notificationsProvider = AsyncNotifierProvider<NotificationsNotifier, List<AppNotification>>(
  NotificationsNotifier.new,
);

/// How many notifications are unread — for the badge on the bell.
/// 0 for guests and while loading.
final unreadNotificationsProvider = Provider<int>(
  (ref) => ref.watch(notificationsProvider).value?.where((n) => !n.read).length ?? 0,
);

class NotificationsNotifier extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() async {
    final me = ref.watch(viewerIdProvider);
    if (me == null) return const [];
    final timer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_quietReload()));
    ref.onDispose(timer.cancel);
    return ref.read(notificationRepositoryProvider).list();
  }

  Future<void> _quietReload() async {
    try {
      await reload();
    } on ApiException {
      // A background check that fails keeps what is already shown
    }
  }

  /// Fetches again, keeping the current list on screen meanwhile.
  /// Throws [ApiException] when it fails.
  Future<void> reload() async {
    if (ref.read(viewerIdProvider) == null) return;
    final fresh = await ref.read(notificationRepositoryProvider).list();
    if (ref.mounted) state = AsyncData(fresh);
  }

  /// Marks one as read at once; the server is told in the background.
  Future<void> markRead(String id) async {
    final before = state.value;
    if (before == null || !before.any((n) => n.id == id && !n.read)) return;
    state = AsyncData([for (final n in before) n.id == id ? n.markedRead() : n]);
    try {
      await ref.read(notificationRepositoryProvider).markRead(id);
    } on ApiException {
      // Not worth interrupting the user: it shows as unread again on the next check
    }
  }

  /// Marks everything as read. Puts the list back and throws [ApiException]
  /// if the server refuses.
  Future<void> markAllRead() async {
    final before = state.value;
    if (before == null) return;
    state = AsyncData([for (final n in before) n.read ? n : n.markedRead()]);
    try {
      await ref.read(notificationRepositoryProvider).markAllRead();
    } on ApiException {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }
}
