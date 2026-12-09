import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_user.dart';
import '../models/hiring.dart';
import '../models/profile.dart';

final hiringRepositoryProvider = Provider<HiringRepository>(
  (ref) => HiringRepository(ref.watch(dioProvider)),
);

/// What the hire form needs from the artist's profile beyond [Profile]:
/// their own price per canvas size (`profiles.size_prices`, before the
/// platform fee) and their stored rating.
typedef ArtistPricing = ({Map<String, num> sizePrices, num? rating});

/// Commissions and their chat (`/api/hire-requests`, `/api/messages`,
/// `/api/signed-url`). Every route is private to the two people involved; the
/// server takes "me" from the login token and rejects any other id with 403.
class HiringRepository {
  HiringRepository(this._dio);
  final Dio _dio;

  static List<HireRequest> _requests(Object? json) => [
    for (final r in (json as List<dynamic>? ?? const []))
      if (r is Map<String, dynamic>) HireRequest.fromJson(r),
  ];

  static HireRequest _request(Map<String, dynamic>? data) {
    final json = data?['request'];
    if (json is! Map<String, dynamic>) throw const ApiException('Something went wrong. Please try again.');
    return HireRequest.fromJson(json);
  }

  /// Up to 200 profiles, most followed first (`GET /api/profiles`).
  Future<List<Profile>> artists() => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/profiles');
    return [
      for (final p in (res.data?['profiles'] as List<dynamic>? ?? const []))
        if (p is Map<String, dynamic> && p['clerk_id'] is String) Profile.fromJson(p),
    ];
  });

  Future<ArtistPricing> artistPricing(String artistClerkId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/profiles',
      queryParameters: {'username': artistClerkId},
    );
    final profile = res.data?['profile'];
    final prices = profile is Map<String, dynamic> ? profile['size_prices'] : null;
    final rating = profile is Map<String, dynamic> ? profile['rating'] : null;
    return (
      sizePrices: {
        if (prices is Map<String, dynamic>)
          for (final e in prices.entries)
            if (e.value is num) e.key: e.value as num,
      },
      rating: rating is num ? rating : null,
    );
  });

  /// Requests I sent as a client, newest first.
  Future<List<HireRequest>> sentBy(String myId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/hire-requests', queryParameters: {'clientId': myId});
    return _requests(res.data?['requests']);
  });

  /// Requests sent to me as an artist, newest first.
  Future<List<HireRequest>> receivedBy(String myId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/hire-requests',
      queryParameters: {'artistClerkId': myId},
    );
    return _requests(res.data?['requests']);
  });

  Future<HireRequest> request(String id) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/hire-requests/$id');
    return _request(res.data);
  });

  /// Sends a hire request. [body] uses the website's field names
  /// (see `HireModal.tsx`); the server also opens the conversation and
  /// notifies the artist.
  Future<HireRequest> create(Map<String, Object?> body) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>('/hire-requests', data: body);
    return _request(res.data);
  });

  /// The artist's answer to a pending request.
  Future<HireRequest> decide(String id, {required String myId, required bool accept}) => guard(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/hire-requests/$id',
      data: {'artistClerkId': myId, 'status': accept ? 'accepted' : 'declined'},
    );
    return _request(res.data);
  });

  /// Marks an accepted commission as completed (either side may do it).
  Future<HireRequest> complete(String id, {required String myId, required bool asArtist}) => guard(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/hire-requests/$id',
      data: asArtist
          ? {'artistClerkId': myId, 'status': 'completed'}
          : {'clientId': myId, 'status': 'completed', 'progress': 100},
    );
    return _request(res.data);
  });

  Future<void> delete(String id) => guard(() => _dio.delete<void>('/hire-requests/$id'));

  /// The whole conversation, oldest first.
  Future<List<ChatMessage>> messages(String conversationId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/messages',
      queryParameters: {'action': 'messages', 'conversationId': conversationId},
    );
    return [
      for (final m in (res.data?['messages'] as List<dynamic>? ?? const []))
        if (m is Map<String, dynamic>) ChatMessage.fromJson(m),
    ];
  });

  /// [text] is the message, or [ChatFile.encode] for a file.
  Future<ChatMessage> sendMessage(String conversationId, AuthUser sender, String text) => guard(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/messages',
      data: {
        'action': 'send_message',
        'conversation_id': conversationId,
        'sender_id': sender.id,
        'sender_name': sender.name,
        'sender_avatar': sender.imageUrl,
        'text': text,
      },
    );
    final json = res.data?['message'];
    if (json is! Map<String, dynamic>) {
      throw const ApiException('The message was not sent. Please try again.');
    }
    return ChatMessage.fromJson(json);
  });

  /// Marks everything the other person sent as seen.
  Future<void> markRead(String conversationId, String myId) => guard(
    () => _dio.post<void>(
      '/messages',
      data: {'action': 'mark_read', 'conversationId': conversationId, 'userId': myId},
    ),
  );

  /// A link to [file] that works for one hour (private chat files), or its
  /// public link when it has one.
  Future<String> fileUrl(ChatFile file, String conversationId) => guard(() async {
    if (file.url != null && file.url!.isNotEmpty) return file.url!;
    if (file.path == null || file.bucket == null) {
      throw const ApiException('This file is no longer available.');
    }
    final res = await _dio.get<Map<String, dynamic>>(
      '/signed-url',
      queryParameters: {'path': file.path, 'bucket': file.bucket, 'convId': conversationId},
    );
    final url = res.data?['url'];
    if (url is! String || url.isEmpty) {
      throw const ApiException('Could not open this file. Please try again.');
    }
    return url;
  });
}
