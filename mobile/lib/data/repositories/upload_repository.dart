import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';

final uploadRepositoryProvider = Provider<UploadRepository>((ref) {
  // Storage host: a plain client, so our login token is never sent to it
  final storage = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(minutes: 3),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );
  ref.onDispose(storage.close);
  return UploadRepository(ref.watch(dioProvider), storage);
});

/// Uploads files straight to Supabase Storage through a one-time signed URL
/// from `POST /api/upload/sign` — the same path the website takes
/// (`src/lib/uploadMedia.ts`), so big photos never pass through our server.
class UploadRepository {
  UploadRepository(this._api, this._storage);

  final Dio _api;
  final Dio _storage;

  /// Buckets the server accepts (`ALLOWED` in the sign route).
  static const postMedia = 'post-media', avatars = 'avatars', artwork = 'artwork';

  /// Uploads [bytes] and returns the public URL to store on the post/profile.
  /// [name] only matters for its extension (`photo.jpg` → `.jpg`).
  /// Tries twice before giving up; throws [ApiException] with a readable message.
  Future<String> uploadImage(
    Uint8List bytes, {
    required String bucket,
    required String name,
    void Function(double)? onProgress,
  }) async {
    try {
      return await _uploadOnce(bytes, bucket: bucket, name: name, onProgress: onProgress);
    } on ApiException catch (e) {
      // Signed out or a bad request: trying again can't help
      if (e.statusCode == 400 || e.statusCode == 401 || e.statusCode == 403) rethrow;
      onProgress?.call(0);
      // The signed URL is single-use, so the retry asks for a fresh one
      return _uploadOnce(bytes, bucket: bucket, name: name, onProgress: onProgress);
    }
  }

  Future<String> _uploadOnce(
    Uint8List bytes, {
    required String bucket,
    required String name,
    void Function(double)? onProgress,
  }) async {
    // 1. Ask our API for a signed upload URL → { path, token, url }
    final sign = await guard(() async {
      final res = await _api.post<Map<String, dynamic>>(
        '/upload/sign',
        data: {'bucket': bucket, 'name': name},
      );
      return res.data ?? const <String, dynamic>{};
    });
    final path = sign['path'] as String?;
    final token = sign['token'] as String?;
    final publicUrl = sign['url'] as String?;
    if (path == null || token == null || publicUrl == null || token.isEmpty) {
      throw const ApiException('Upload could not start. Please try again.');
    }

    // 2. PUT the file to Storage, exactly like supabase-js `uploadToSignedUrl`
    //    does for a File: multipart body with `cacheControl` first, then the
    //    file under an empty field name, plus `x-upsert: false`.
    //    The public URL is …/storage/v1/object/public/<bucket>/<path>; the
    //    signed upload endpoint is …/storage/v1/object/upload/sign/<bucket>/<path>.
    const publicMarker = '/object/public/';
    final cut = publicUrl.indexOf(publicMarker);
    if (cut < 0) throw const ApiException('Upload could not start. Please try again.');
    final uploadUrl = Uri.parse('${publicUrl.substring(0, cut)}/object/upload/sign/$bucket/$path')
        .replace(queryParameters: {'token': token});

    final form = FormData.fromMap({
      'cacheControl': '3600',
      '': MultipartFile.fromBytes(bytes, filename: name, contentType: _mediaType(name)),
    });

    try {
      await _storage.putUri<dynamic>(
        uploadUrl,
        data: form,
        options: Options(headers: {'x-upsert': 'false'}),
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) onProgress((sent / total).clamp(0.0, 1.0));
        },
      );
    } on DioException catch (e) {
      throw _storageError(e, name);
    }
    onProgress?.call(1);
    return publicUrl;
  }

  static DioMediaType _mediaType(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'jpg' || 'jpeg' => DioMediaType('image', 'jpeg'),
      'png' => DioMediaType('image', 'png'),
      'webp' => DioMediaType('image', 'webp'),
      'gif' => DioMediaType('image', 'gif'),
      'heic' => DioMediaType('image', 'heic'),
      _ => DioMediaType('application', 'octet-stream'),
    };
  }

  /// Storage answers errors as `{ statusCode, error, message }`.
  static ApiException _storageError(DioException e, String name) {
    final data = e.response?.data;
    final status = e.response?.statusCode;
    if (data is Map && data['message'] is String) {
      return ApiException('Upload failed for "$name": ${data['message']}', statusCode: status);
    }
    if (status == 413) return ApiException('"$name" is too large to upload.', statusCode: status);
    if (status == null) return ApiException.fromDio(e); // timeout / no internet
    return ApiException('Upload failed for "$name". Please try again.', statusCode: status);
  }
}
