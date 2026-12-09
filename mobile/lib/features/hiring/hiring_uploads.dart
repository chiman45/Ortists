import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../data/models/hiring.dart';

/// File uploads used only by hiring: reference images on a hire request and
/// files sent in a project chat.
final hiringUploaderProvider = Provider<HiringUploader>((ref) => HiringUploader(ref.watch(dioProvider)));

typedef _Prepared = ({Uint8List bytes, String name, String type});

class HiringUploader {
  HiringUploader(this._dio);
  final Dio _dio;

  static const _maxEdge = 2560; // px, same as the website
  static const _shrinkIf = 1.5 * 1024 * 1024; // only touch photos bigger than 1.5 MB
  static const _chatLimit = 10 * 1024 * 1024; // /api/upload goes through the server (10 MB body limit)

  static const _types = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'heic': 'image/heic',
    'heif': 'image/heif',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
  };

  static String _typeOf(XFile file) {
    final given = file.mimeType;
    if (given != null && given.isNotEmpty) return given;
    final ext = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : '';
    return _types[ext] ?? 'application/octet-stream';
  }

  /// Big photos are resized to at most 2560px and re-encoded as JPEG (88%),
  /// like the website's `uploadMedia`. Anything else is sent untouched.
  static Future<_Prepared> _prepare(XFile file) async {
    final type = _typeOf(file);
    final bytes = await file.readAsBytes();
    final original = (bytes: bytes, name: file.name, type: type);
    final shrinkable = RegExp(r'^image/(jpeg|png|webp|heic|heif)$', caseSensitive: false).hasMatch(type);
    if (!shrinkable || bytes.length <= _shrinkIf) return original;

    try {
      // Cap the longer side: the plugin scales by min(w / minWidth, h / minHeight)
      var minWidth = _maxEdge, minHeight = _maxEdge;
      try {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        final info = await ui.ImageDescriptor.encoded(buffer);
        if (info.width >= info.height) {
          minHeight = 1;
        } else {
          minWidth = 1;
        }
        info.dispose();
        buffer.dispose();
      } on Exception {
        // Size unknown (format the engine can't read): the shorter side is capped instead
      }
      final small = await FlutterImageCompress.compressWithFile(
        file.path,
        minWidth: minWidth,
        minHeight: minHeight,
        quality: 88,
        format: CompressFormat.jpeg,
      );
      if (small == null || small.length >= bytes.length) return original;
      final base = file.name.contains('.') ? file.name.substring(0, file.name.lastIndexOf('.')) : file.name;
      return (bytes: small, name: '$base.jpg', type: 'image/jpeg');
    } on Exception {
      return original;
    }
  }

  /// Uploads a reference image for a hire request and returns its public link.
  ///
  /// Goes straight to storage through a one-time signed upload URL
  /// (`POST /api/upload/sign`), so large photos never pass through our server.
  /// It must be a public bucket: the request has no conversation yet, and
  /// private chat files can only be opened from inside one.
  Future<String> uploadReferenceImage(XFile file) => guard(() async {
    final f = await _prepare(file);
    final sign = await _dio.post<Map<String, dynamic>>(
      '/upload/sign',
      data: {'bucket': 'post-media', 'name': f.name},
    );
    final token = sign.data?['token'];
    final publicUrl = sign.data?['url'];
    if (token is! String || publicUrl is! String || !publicUrl.contains('/object/public/')) {
      throw const ApiException('Upload could not start. Please try again.');
    }
    // Same request supabase-js makes in `uploadToSignedUrl`:
    //   PUT <storage>/object/upload/sign/<bucket>/<path>?token=<token>
    final target = Uri.parse(publicUrl.replaceFirst('/object/public/', '/object/upload/sign/'));
    final storage = Dio(
      BaseOptions(connectTimeout: const Duration(seconds: 15), sendTimeout: const Duration(minutes: 2)),
    );
    try {
      await storage.putUri<void>(
        target.replace(queryParameters: {'token': token}),
        data: Stream.fromIterable([f.bytes]),
        options: Options(
          headers: {
            Headers.contentTypeHeader: f.type,
            Headers.contentLengthHeader: f.bytes.length,
            'cache-control': 'max-age=3600',
            'x-upsert': 'false',
          },
        ),
      );
    } on DioException catch (e) {
      // Storage answers { "message": "…" }, not our API's { "error": "…" }
      final data = e.response?.data;
      final reason = data is Map && data['message'] is String ? data['message'] as String : null;
      if (reason != null) {
        throw ApiException('Upload failed for "${f.name}": $reason', statusCode: e.response?.statusCode);
      }
      rethrow;
    } finally {
      storage.close();
    }
    return publicUrl;
  });

  /// Uploads a file for a project chat (private `message-media` bucket) and
  /// returns what to send as the message. The file can only be opened through
  /// `/api/signed-url` by the two people in the conversation.
  Future<ChatFile> uploadChatFile(XFile file) => guard(() async {
    final f = await _prepare(file);
    if (f.bytes.length > _chatLimit) {
      throw const ApiException('That file is too large. Files in a chat can be up to 10 MB.');
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/upload',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(f.bytes, filename: f.name, contentType: DioMediaType.parse(f.type)),
        'bucket': 'message-media',
      }),
      options: Options(sendTimeout: const Duration(minutes: 2)),
    );
    final data = res.data ?? const {};
    final path = data['path'];
    final url = data['url'];
    if (path is! String && url is! String) throw const ApiException('Upload failed. Please try again.');
    return ChatFile(
      url: url is String ? url : null,
      path: path is String ? path : null,
      bucket: data['bucket'] as String? ?? 'message-media',
      name: data['name'] as String? ?? f.name,
      size: (data['size'] as num?)?.toInt() ?? f.bytes.length,
      type: data['type'] as String? ?? f.type,
    );
  });
}
