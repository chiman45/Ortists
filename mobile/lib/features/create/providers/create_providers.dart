import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../feed/providers/feed_providers.dart';

/// Whether the signed-in artist has a saved address (`GET /api/addresses`).
/// Sold artworks are collected by courier from it, so selling needs one.
final hasPickupAddressProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (ref.watch(viewerIdProvider) == null) return false;
  final dio = ref.watch(dioProvider);
  return guard(() async {
    final res = await dio.get<Map<String, dynamic>>('/addresses');
    return (res.data?['addresses'] as List<dynamic>? ?? const []).isNotEmpty;
  });
});

/// Longest edge and JPEG quality for uploaded photos — same as the website
/// (`src/lib/uploadMedia.ts`).
const maxImageEdge = 2560, jpegQuality = 88;

typedef PreparedImage = ({Uint8List bytes, String name});

/// Shrinks a picked photo to at most [maxImageEdge] px and re-encodes it as
/// JPEG. If the photo can't be re-encoded it is returned untouched.
Future<PreparedImage> prepareImage(XFile file) async {
  final stem = file.name.contains('.') ? file.name.substring(0, file.name.lastIndexOf('.')) : file.name;
  try {
    // The plugin scales so the image stays at least minWidth × minHeight, so
    // give it the exact target size (same aspect ratio as the photo).
    final size = await _sizeOf(await ui.ImmutableBuffer.fromFilePath(file.path));
    final target = _fit(size);
    var out = await FlutterImageCompress.compressWithFile(
      file.path,
      minWidth: target.$1,
      minHeight: target.$2,
      quality: jpegQuality,
      format: CompressFormat.jpeg,
    );
    if (out == null || out.isEmpty) throw StateError('empty result');

    // Sideways phone photos swap width and height once rotated upright, which
    // can leave the long edge too big: check the result and shrink once more.
    final after = await _sizeOf(await ui.ImmutableBuffer.fromUint8List(out));
    if (math.max(after.$1, after.$2) > maxImageEdge + 8) {
      final t = _fit(after);
      out = await FlutterImageCompress.compressWithList(
        out,
        minWidth: t.$1,
        minHeight: t.$2,
        quality: jpegQuality,
        format: CompressFormat.jpeg,
      );
    }
    return (bytes: out, name: '${stem.isEmpty ? 'photo' : stem}.jpg');
  } catch (_) {
    return (bytes: await file.readAsBytes(), name: file.name.isEmpty ? 'photo.jpg' : file.name);
  }
}

Future<(int, int)> _sizeOf(ui.ImmutableBuffer buffer) async {
  final d = await ui.ImageDescriptor.encoded(buffer);
  final size = (d.width, d.height);
  d.dispose();
  buffer.dispose();
  return size;
}

(int, int) _fit((int, int) size) {
  final scale = math.min(1.0, maxImageEdge / math.max(size.$1, size.$2));
  return (math.max(1, (size.$1 * scale).round()), math.max(1, (size.$2 * scale).round()));
}
