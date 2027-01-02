import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../utils/dimensions.dart';

/// "See it on your wall": the artwork hung over a drawn room and scaled to its
/// listed size, next to an 84" (213 cm) sofa for scale. Same scene and maths
/// as the website (`src/components/ui/WallPreview.tsx`). Shows nothing when
/// the size can't be read.
class WallPreview extends StatefulWidget {
  const WallPreview({super.key, required this.imageUrl, required this.dimensions});

  final String imageUrl;
  final String? dimensions;

  // The scene covers 400 × 280 cm of wall; artwork hangs centred with its
  // bottom edge 46.8% down (20 cm above the sofa back).
  static const wallWidthCm = 400.0, wallHeightCm = 280.0, hangCenterX = 0.5, hangBottomY = 0.468;

  @override
  State<WallPreview> createState() => _WallPreviewState();
}

class _WallPreviewState extends State<WallPreview> {
  double? _ratio; // the photo's width / height, once known
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    final r = info.image.width / info.image.height;
    info.dispose();
    if (mounted) setState(() => _ratio = r);
  }, onError: (_, _) {});

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(WallPreview old) {
    super.didUpdateWidget(old);
    if (old.imageUrl != widget.imageUrl) _resolve();
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = null;
    if (widget.imageUrl.isEmpty || parseDimensions(widget.dimensions) == null) return;
    _stream = CachedNetworkImageProvider(widget.imageUrl).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = parseDimensions(widget.dimensions);
    if (size == null || widget.imageUrl.isEmpty) return const SizedBox.shrink();
    final c = context.colors;

    // Artists type sizes in either order, so orientation and proportions come
    // from the photo and the listed size sets the scale (long side = long side)
    var w = size.widthCm, h = size.heightCm;
    final ratio = _ratio;
    if (ratio != null) {
      final long = math.max(w, h);
      if (ratio >= 1) {
        w = long;
        h = long / ratio;
      } else {
        h = long;
        w = long * ratio;
      }
    }
    // Oversized pieces stay inside the wall so the mockup never breaks
    final wFrac = math.min(w / WallPreview.wallWidthCm, 0.92);
    final hFrac = math.min(h / WallPreview.wallHeightCm, WallPreview.hangBottomY - 0.03);

    return Padding(
      padding: const EdgeInsets.only(top: Insets.lg),
      child: Column(
        key: const Key('wall-preview'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(16),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: AspectRatio(
                aspectRatio: WallPreview.wallWidthCm / WallPreview.wallHeightCm,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth, height = box.maxHeight;
                    final fw = width * wFrac, fh = height * hFrac;
                    return Stack(
                      children: [
                        const Positioned.fill(child: CustomPaint(painter: _RoomPainter())),
                        // The artwork, framed, at true scale; hidden until its proportions are known
                        Positioned(
                          left: width * WallPreview.hangCenterX - fw / 2,
                          top: height * WallPreview.hangBottomY - fh,
                          width: fw,
                          height: fh,
                          child: AnimatedOpacity(
                            opacity: ratio == null ? 0 : 1,
                            duration: const Duration(milliseconds: 300),
                            child: Container(
                              padding: EdgeInsets.all(width * 0.0045),
                              decoration: const BoxDecoration(
                                color: Color(0xFF1C1A18),
                                boxShadow: [
                                  BoxShadow(color: Color(0x47000000), offset: Offset(0, 12), blurRadius: 28),
                                  BoxShadow(color: Color(0x40000000), offset: Offset(0, 2), blurRadius: 6),
                                ],
                              ),
                              child: CachedNetworkImage(imageUrl: widget.imageUrl, fit: BoxFit.cover),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Text(
                              size.label,
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Shown to scale on a typical wall — the sofa is 84" (213 cm) wide.',
            style: TextStyle(color: c.text5, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// The room, drawn in a 1600 × 1120 space (4 units = 1 cm, floor at 230 cm),
/// matching the website's SVG scene.
class _RoomPainter extends CustomPainter {
  const _RoomPainter();

  static const _floorY = 920.0;
  static const _sofaW = 213.0 * 4;
  static const _sofaX = 800 - _sofaW / 2;
  static const _cushionW = (_sofaW - 80) / 3;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 1600, size.height / 1120);

    Paint fill(Color color) => Paint()..color = color;
    Paint vertical(Rect r, Color top, Color bottom) => Paint()
      ..shader = LinearGradient(
        colors: [top, bottom],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(r);
    RRect box(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

    // Wall, with soft window light from the left
    const wall = Rect.fromLTWH(0, 0, 1600, _floorY);
    canvas
      ..drawRect(wall, vertical(wall, const Color(0xFFEFEAE2), const Color(0xFFE3DCD1)))
      ..drawRect(
        wall,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x59FFFFFF), Color(0x00FFFFFF)],
            stops: [0, 0.5],
          ).createShader(wall),
      );

    // Skirting and floorboards
    canvas.drawRect(const Rect.fromLTWH(0, _floorY - 24, 1600, 24), fill(const Color(0xFFF6F3EE)));
    const floor = Rect.fromLTWH(0, _floorY, 1600, 1120 - _floorY);
    canvas.drawRect(floor, vertical(floor, const Color(0xFFCDBBA5), const Color(0xFFB59E84)));
    final board = Paint()
      ..color = const Color(0x40A88F74)
      ..strokeWidth = 2;
    for (var i = 0; i < 8; i++) {
      canvas.drawLine(Offset(i * 230 - 80, _floorY), Offset(i * 230 + 60.0, 1120), board);
    }

    // Sofa: about 80 cm tall, 45 cm seat height
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(800, _floorY + 6), width: _sofaW + 80, height: 68),
      Paint()
        ..color = const Color(0x2E000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    const body = Rect.fromLTWH(_sofaX, 604, _sofaW, 260);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(body, const Radius.circular(30)),
        vertical(body, const Color(0xFFF3F0EA), const Color(0xFFD8D2C8)),
      )
      ..drawRRect(box(_sofaX - 30, 640, 72, 224, 24), fill(const Color(0xFFE9E4DC)))
      ..drawRRect(box(_sofaX + _sofaW - 42, 640, 72, 224, 24), fill(const Color(0xFFE9E4DC)));
    final cushionEdge = Paint()
      ..color = const Color(0xFFDDD6CB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < 3; i++) {
      final cushion = box(_sofaX + 40 + i * _cushionW, 622, _cushionW - 18, 150, 22);
      canvas
        ..drawRRect(cushion, fill(const Color(0xFFFAF8F4)))
        ..drawRRect(cushion, cushionEdge);
    }
    canvas
      ..drawRRect(box(_sofaX + 10, 770, _sofaW - 20, 94, 20), fill(const Color(0xFFEFEBE4)))
      ..drawRRect(box(_sofaX + 30, 864, 16, 56, 3), fill(const Color(0xFF8A6F52)))
      ..drawRRect(box(_sofaX + _sofaW - 46, 864, 16, 56, 3), fill(const Color(0xFF8A6F52)));

    // Plant
    canvas.drawRRect(box(236, 780, 90, 140, 10), fill(const Color(0xFF2B2B2B)));
    final leaf = fill(const Color(0xFF5B7F4F));
    for (final (cy, rx, ry, deg) in const [
      (730.0, 22.0, 80.0, -18.0),
      (720.0, 22.0, 88.0, 12.0),
      (745.0, 20.0, 70.0, -42.0),
      (745.0, 20.0, 70.0, 38.0),
    ]) {
      canvas
        ..save()
        ..translate(281, cy)
        ..rotate(deg * math.pi / 180)
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), leaf)
        ..restore();
    }

    // Scale note, bottom right
    final note = TextPainter(
      text: const TextSpan(
        text: 'sofa width 84" (213 cm)',
        style: TextStyle(fontSize: 22, color: Color(0xFF7A6A58)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    note.paint(canvas, Offset(1580 - note.width, 1108 - note.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
    note.dispose();

    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoomPainter oldDelegate) => false;
}
