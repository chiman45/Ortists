import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) => SettingsRepository(ref.watch(dioProvider)));

/// The in-app notification switches — same keys and defaults as the website's
/// Settings › Notifications (`profiles.settings.notifs`). The server skips a
/// notification whose switch is off (`src/lib/notify.ts`).
abstract final class NotifPref {
  static const likes = 'likes';
  static const comments = 'comments';
  static const follows = 'follows';
  static const messages = 'messages';
  static const projectUpdates = 'projectUpdates';

  static const defaults = <String, bool>{
    likes: true,
    comments: true,
    follows: true,
    messages: true,
    projectUpdates: true,
    'emailDigest': false,
    'marketing': false,
  };
}

/// `/api/settings`: the signed-in user's settings, and deleting the account.
class SettingsRepository {
  SettingsRepository(this._dio);
  final Dio _dio;

  /// Notification switches, with the website's defaults filled in.
  Future<Map<String, bool>> notificationPrefs() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/settings');
    final saved = (res.data?['settings'] as Map<String, dynamic>?)?['notifs'] as Map<String, dynamic>?;
    return {
      ...NotifPref.defaults,
      for (final e in (saved ?? const {}).entries)
        if (e.value is bool) e.key: e.value as bool,
    };
  });

  /// Saves all switches. The server merges top-level keys only, so the whole
  /// `notifs` map is sent (the website's email switches included).
  Future<void> saveNotificationPrefs(Map<String, bool> prefs) => guard(() async {
    await _dio.patch<void>(
      '/settings',
      data: {
        'settings': {'notifs': prefs},
      },
    );
  });

  /// Permanently deletes the account: posts, comments, likes, addresses and
  /// the login itself. Sign out locally afterwards.
  Future<void> deleteAccount() => guard(() async {
    await _dio.delete<void>('/settings', data: const <String, dynamic>{});
  });
}
