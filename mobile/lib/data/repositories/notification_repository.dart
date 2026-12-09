import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/app_notification.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(dioProvider)),
);

/// The signed-in user's notifications (`/api/notifications/list`). The server
/// takes the user from the login token.
class NotificationRepository {
  NotificationRepository(this._dio);
  final Dio _dio;

  /// The latest 30, newest first.
  Future<List<AppNotification>> list() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/notifications/list');
    return [
      for (final n in (res.data?['notifications'] as List<dynamic>? ?? const []))
        if (n is Map<String, dynamic>) AppNotification.fromJson(n),
    ];
  });

  Future<void> markRead(String id) =>
      guard(() => _dio.post<void>('/notifications/list', data: {'action': 'mark_one', 'id': id}));

  Future<void> markAllRead() =>
      guard(() => _dio.post<void>('/notifications/list', data: {'action': 'mark_all'}));
}
