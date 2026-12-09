import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../data/models/post.dart';

final profileApiProvider = Provider<ProfileApi>((ref) => ProfileApi(ref.watch(dioProvider)));

/// Live counts for a profile header (`GET /api/stats?userId=`).
class ProfileStats {
  const ProfileStats({this.posts = 0, this.followers = 0, this.following = 0, this.likes = 0, this.saves = 0});

  final int posts, followers, following, likes, saves;

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  factory ProfileStats.fromJson(Map<String, dynamic> json) => ProfileStats(
    posts: _int(json['posts']),
    followers: _int(json['followers']),
    following: _int(json['following']),
    likes: _int(json['totalLikes']),
    saves: _int(json['totalSaves']),
  );
}

/// One row of a followers / following list (`GET /api/follows/list`).
class FollowUser {
  const FollowUser({required this.clerkId, this.displayName, this.username, this.avatarUrl, this.tag});

  final String clerkId;
  final String? displayName, username, avatarUrl, tag;

  factory FollowUser.fromJson(Map<String, dynamic> json) => FollowUser(
    clerkId: json['clerk_id'] as String? ?? '',
    displayName: json['display_name'] as String?,
    username: json['username'] as String?,
    avatarUrl: json['avatar_url'] as String?,
    tag: json['tag'] as String?,
  );

  /// Handle without a stray "@" or spaces (some stored usernames carry them).
  String? get handle {
    final h = (username ?? '').trim().replaceFirst(RegExp(r'^@+'), '');
    return h.isEmpty ? null : h;
  }

  String get name => (displayName ?? '').trim().isNotEmpty ? displayName!.trim() : (handle ?? 'Artist');
}

/// Profile-screen calls that the shared repositories don't cover: stats,
/// follow lists, saved posts, per-size prices and picture uploads.
class ProfileApi {
  ProfileApi(this._dio);
  final Dio _dio;

  Future<ProfileStats> stats(String userId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/stats', queryParameters: {'userId': userId});
    return ProfileStats.fromJson(res.data ?? const {});
  });

  /// People who follow [userId] ([followers] = true) or whom they follow.
  Future<List<FollowUser>> followList(String userId, {required bool followers}) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/follows/list',
      queryParameters: {'userId': userId, 'type': followers ? 'followers' : 'following'},
    );
    return [
      for (final u in (res.data?['users'] as List<dynamic>? ?? const []))
        if (u is Map<String, dynamic>) FollowUser.fromJson(u),
    ].where((u) => u.clerkId.isNotEmpty).toList();
  });

  /// Posts I saved, most recently saved first. Private: the server only
  /// answers for the signed-in user.
  Future<List<Post>> savedPosts(String myId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/posts', queryParameters: {'savedBy': myId});
    return [
      for (final p in (res.data?['posts'] as List<dynamic>? ?? const [])) Post.fromJson(p as Map<String, dynamic>),
    ];
  });

  /// The artist's own price per canvas size (`profiles.size_prices`, keys like
  /// "square:16x16"). Null when the profile doesn't exist.
  Future<Map<String, int>?> sizePrices(String clerkId) => guard(() async {
    final res = await _dio.get<Map<String, dynamic>>('/profiles', queryParameters: {'username': clerkId});
    final profile = res.data?['profile'];
    if (profile is! Map<String, dynamic>) return null;
    final raw = profile['size_prices'];
    return {
      if (raw is Map<String, dynamic>)
        for (final e in raw.entries)
          if (e.value is num && (e.value as num) > 0) e.key: (e.value as num).round(),
    };
  });

  /// Uploads a picture straight to storage and returns its public URL.
  ///
  /// Same two steps as the website's `uploadMedia`: `POST /api/upload/sign`
  /// for a one-time token, then `PUT` the bytes to Supabase Storage's signed
  /// upload endpoint (what `uploadToSignedUrl` does).
  Future<String> uploadImage(
    Uint8List bytes, {
    required String bucket,
    required String name,
    String contentType = 'image/jpeg',
  }) async {
    final sign = await guard(
      () => _dio.post<Map<String, dynamic>>('/upload/sign', data: {'bucket': bucket, 'name': name}),
    );
    final path = sign.data?['path'] as String?;
    final token = sign.data?['token'] as String?;
    final publicUrl = sign.data?['url'] as String?;
    // The public URL is "<storage>/object/public/<bucket>/<path>"; the signed
    // upload endpoint sits beside it at "<storage>/object/upload/sign/…".
    final marker = publicUrl?.indexOf('/object/public/') ?? -1;
    if (path == null || token == null || publicUrl == null || marker < 0) {
      throw const ApiException('The upload could not start. Please try again.');
    }
    final target = Uri.parse(
      '${publicUrl.substring(0, marker)}/object/upload/sign/$bucket/$path',
    ).replace(queryParameters: {'token': token});

    // A separate client: storage must not receive our login token.
    final storage = Dio(
      BaseOptions(connectTimeout: const Duration(seconds: 15), sendTimeout: const Duration(seconds: 120)),
    );
    try {
      await storage.putUri<void>(
        target,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {
            Headers.contentLengthHeader: bytes.length,
            Headers.contentTypeHeader: contentType,
            'cache-control': 'max-age=3600',
            'x-upsert': 'false',
          },
        ),
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      // Storage answers errors as { "message": "…" }
      final msg = data is Map && data['message'] is String ? data['message'] as String : null;
      throw msg != null
          ? ApiException('Upload failed: $msg', statusCode: e.response?.statusCode)
          : ApiException.fromDio(e);
    } finally {
      storage.close();
    }
    return publicUrl;
  }
}
