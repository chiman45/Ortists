import 'dart:convert';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "View on wall": the artwork hung in a real room photo, at its real size
/// when the artist gave one. The rooms live in `assets/rooms/` and are
/// described in `assets/rooms/rooms.json`, so the photos can be swapped
/// without touching code (rebuild the app afterwards).
class Room {
  const Room({
    required this.image,
    required this.label,
    required this.centerX,
    required this.centerY,
    required this.wallWidthInches,
    required this.maxWidth,
    required this.maxHeight,
  });

  final String image, label;
  final double centerX, centerY, wallWidthInches, maxWidth, maxHeight;

  String get asset => 'assets/rooms/$image';

  factory Room.fromJson(Map<String, dynamic> j) {
    double n(String k, double fallback) => (j[k] as num?)?.toDouble() ?? fallback;
    return Room(
      image: j['image'] as String,
      label: j['label'] as String? ?? 'Room',
      centerX: n('center_x', 0.5),
      centerY: n('center_y', 0.3),
      wallWidthInches: n('wall_width_inches', 96),
      maxWidth: n('max_width', 0.6),
      maxHeight: n('max_height', 0.4),
    );
  }
}

Future<List<Room>>? _rooms;

/// The rooms from `assets/rooms/rooms.json` (read once). Empty if the file is
/// missing or broken, so the preview simply doesn't show.
Future<List<Room>> loadRooms([AssetBundle? bundle]) => _rooms ??= () async {
  try {
    final raw = jsonDecode(await (bundle ?? rootBundle).loadString('assets/rooms/rooms.json'));
    return [
      for (final r in (raw as Map<String, dynamic>)['rooms'] as List<dynamic>)
        if (r is Map<String, dynamic> && r['image'] is String) Room.fromJson(r),
    ];
  } catch (_) {
    return const <Room>[];
  }
}();

/// The rooms for widgets; empty until `rooms.json` is read.
final roomsProvider = FutureProvider<List<Room>>((ref) => loadRooms());

const _paperSizes = {
  'a0': (33.1, 46.8),
  'a1': (23.4, 33.1),
  'a2': (16.5, 23.4),
  'a3': (11.7, 16.5),
  'a4': (8.3, 11.7),
  'a5': (5.8, 8.3),
};

/// The artwork's size in inches from what the artist wrote: "24x36 in",
/// "24 × 36", "60 x 90 cm", "2x3 ft", "A1". Null when it can't be read.
({double w, double h})? parseArtSize(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final t = text.toLowerCase().replaceAll('×', 'x').replaceAll('*', 'x');
  final paper = RegExp(r'\b(a[0-5])\b').firstMatch(t);
  final m = RegExp(r'(\d+(?:\.\d+)?)\s*(?:"|in(?:ch(?:es)?)?|cm|mm|ft|feet|\x27)?\s*x\s*(\d+(?:\.\d+)?)').firstMatch(t);
  if (m == null) {
    if (paper == null) return null;
    final p = _paperSizes[paper[1]]!;
    return (w: p.$1, h: p.$2);
  }
  final perUnit = t.contains('mm')
      ? 1 / 25.4
      : t.contains('cm')
      ? 1 / 2.54
      : (t.contains('ft') || t.contains('feet') || t.contains("'"))
      ? 12.0
      : 1.0;
  final w = double.parse(m[1]!) * perUnit, h = double.parse(m[2]!) * perUnit;
  if (w < 2 || h < 2 || w > 240 || h > 240) return null;
  return (w: w, h: h);
}

/// Long side used when the artist gave no size: a common medium print.
const _typicalLongSideInches = 30.0;

/// One room with the artwork on its wall.
class WallPreview extends StatelessWidget {
  const WallPreview({super.key, required this.room, required this.artUrl, this.dimensions});

  final Room room;
  final String artUrl;
  final String? dimensions;

  @override
  Widget build(BuildContext context) {
    final size = parseArtSize(dimensions);
    return _Measured(
      provider: AssetImage(room.asset),
      builder: (roomSize) => _Measured(
        provider: CachedNetworkImageProvider(artUrl),
        builder: (artSize) {
          if (roomSize == null || artSize == null) {
            return const Center(child: CircularProgressIndicator(color: Colors.white54));
          }
          return Center(
            child: AspectRatio(
              aspectRatio: roomSize.width / roomSize.height,
              child: LayoutBuilder(
                builder: (context, box) {
                  final art = _artRect(box.biggest, artSize, size);
                  return Stack(
                    children: [
                      Positioned.fill(child: Image.asset(room.asset, fit: BoxFit.cover)),
                      Positioned.fromRect(rect: art, child: _Hung(url: artUrl)),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  // Where the artwork goes in a room shown at [shown] size
  Rect _artRect(Size shown, Size artPixels, ({double w, double h})? inches) {
    final aspect = artPixels.width / artPixels.height;
    final pxPerInch = shown.width / room.wallWidthInches;
    // The picture's own shape decides which way round it hangs; the artist's
    // size gives the scale (its longer side matches the picture's longer side)
    final longIn = inches == null ? _typicalLongSideInches : math.max(inches.w, inches.h);
    var w = (aspect >= 1 ? longIn : longIn * aspect) * pxPerInch;
    var h = w / aspect;
    // Never bigger than the free wall
    final fit = math.min(1.0, math.min(shown.width * room.maxWidth / w, shown.height * room.maxHeight / h));
    w *= fit;
    h *= fit;
    final cx = shown.width * room.centerX, cy = shown.height * room.centerY;
    return Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
  }
}

/// The artwork as it hangs: a thin dark frame and a soft shadow on the wall.
class _Hung extends StatelessWidget {
  const _Hung({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final frame = math.max(2.0, box.biggest.shortestSide * 0.03);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF1B1A18),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: frame * 4, offset: Offset(0, frame * 2)),
            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: frame, offset: Offset(frame * 0.5, frame)),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(frame),
          child: CachedNetworkImage(imageUrl: url, fit: BoxFit.fill),
        ),
      );
    },
  );
}

/// Caption under a room: the size it's drawn at, or that it's a guess.
String wallCaption(String? dimensions) {
  final s = parseArtSize(dimensions);
  if (s == null) return 'Size not given, shown at a typical size';
  String f(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  return 'Shown at its real size, ${f(s.w)} × ${f(s.h)} in';
}

/// Resolves an image's pixel size, then builds with it (null while loading).
class _Measured extends StatefulWidget {
  const _Measured({required this.provider, required this.builder});

  final ImageProvider provider;
  final Widget Function(Size? size) builder;

  @override
  State<_Measured> createState() => _MeasuredState();
}

class _MeasuredState extends State<_Measured> {
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) {
      if (mounted) setState(() => _size = Size(info.image.width.toDouble(), info.image.height.toDouble()));
    },
    onError: (_, _) {
      // Unknown shape: fall back to a 4:5 portrait
      if (mounted) setState(() => _size = const Size(4, 5));
    },
  );
  Size? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = widget.provider.resolve(createLocalImageConfiguration(context));
    if (stream.key != _stream?.key) {
      _stream?.removeListener(_listener);
      _stream = stream..addListener(_listener);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_size);
}
