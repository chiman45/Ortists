/// Canvas sizes artists can price for commissions, grouped by shape — a copy
/// of the website's `src/lib/canvasSizes.ts` (inches, width × height). Keep
/// the two in step: the keys are stored in `profiles.size_prices`.
class CanvasSize {
  const CanvasSize(this.w, this.h, [this.note]);

  final int w, h;
  final String? note;

  String get label => '$w" × $h"';
}

class CanvasCategory {
  const CanvasCategory({required this.id, required this.label, required this.frameable, required this.sizes});

  final String id, label;

  /// Circle and panoramic canvases are sold without a frame.
  final bool frameable;
  final List<CanvasSize> sizes;

  /// Key into `size_prices`, e.g. "square:16x16".
  String keyFor(CanvasSize s) => '$id:${s.w}x${s.h}';
}

const canvasCategories = <CanvasCategory>[
  CanvasCategory(
    id: 'square',
    label: 'Square',
    frameable: true,
    sizes: [
      CanvasSize(8, 8),
      CanvasSize(10, 10),
      CanvasSize(12, 12),
      CanvasSize(14, 14),
      CanvasSize(16, 16),
      CanvasSize(18, 18),
      CanvasSize(20, 20),
      CanvasSize(24, 24, "2' × 2'"),
      CanvasSize(30, 30, "2.5' × 2.5'"),
      CanvasSize(36, 36, "3' × 3'"),
      CanvasSize(42, 42, "3.5' × 3.5'"),
      CanvasSize(48, 48, "4' × 4'"),
      CanvasSize(54, 54, "4.5' × 4.5'"),
    ],
  ),
  CanvasCategory(
    id: 'popular',
    label: 'Popular',
    frameable: true,
    sizes: [
      CanvasSize(8, 8),
      CanvasSize(11, 14),
      CanvasSize(12, 12),
      CanvasSize(16, 16),
      CanvasSize(18, 24),
      CanvasSize(16, 20),
      CanvasSize(24, 36),
      CanvasSize(30, 40),
    ],
  ),
  CanvasCategory(
    id: 'portrait',
    label: 'Portrait',
    frameable: true,
    sizes: [
      CanvasSize(8, 10),
      CanvasSize(8, 12),
      CanvasSize(12, 16),
      CanvasSize(12, 18),
      CanvasSize(16, 24),
      CanvasSize(20, 30),
      CanvasSize(24, 36),
      CanvasSize(30, 40),
      CanvasSize(36, 48),
      CanvasSize(48, 72),
    ],
  ),
  CanvasCategory(
    id: 'rectangle',
    label: 'Rectangle',
    frameable: true,
    sizes: [
      CanvasSize(8, 10),
      CanvasSize(8, 12),
      CanvasSize(11, 14),
      CanvasSize(12, 16),
      CanvasSize(12, 18),
      CanvasSize(16, 20),
      CanvasSize(20, 30),
      CanvasSize(36, 48),
    ],
  ),
  CanvasCategory(
    id: 'circle',
    label: 'Circle',
    frameable: false,
    sizes: [
      CanvasSize(10, 10, '10" diameter'),
      CanvasSize(12, 12, '12" diameter'),
      CanvasSize(14, 14, '14" diameter'),
      CanvasSize(16, 16, '16" diameter'),
      CanvasSize(20, 20, '20" diameter'),
      CanvasSize(24, 24, '24" diameter'),
      CanvasSize(28, 28, '28" diameter'),
      CanvasSize(32, 32, '32" diameter'),
      CanvasSize(36, 36, '36" diameter'),
    ],
  ),
  CanvasCategory(
    id: 'panoramic',
    label: 'Panoramic',
    frameable: false,
    sizes: [
      CanvasSize(8, 24),
      CanvasSize(10, 40),
      CanvasSize(10, 30),
      CanvasSize(12, 36),
      CanvasSize(15, 45),
      CanvasSize(16, 48),
      CanvasSize(18, 54),
      CanvasSize(20, 54),
    ],
  ),
];

/// Sizes an artist added themselves to a shape ("Add a custom size"), read
/// back from the `size_prices` keys ("square:20x28") that aren't in the
/// standard list. Priced sizes only (unless [includeUnpriced], for the editor
/// while a price is being retyped); sorted small to large.
List<CanvasSize> customSizes(Map<String, num> prices, CanvasCategory cat, {bool includeUnpriced = false}) {
  final prefix = '${cat.id}:';
  final out = <CanvasSize>[];
  for (final e in prices.entries) {
    if (!e.key.startsWith(prefix) || (e.value <= 0 && !includeUnpriced)) continue;
    final dims = e.key.substring(prefix.length).split('x');
    final w = dims.length == 2 ? int.tryParse(dims[0]) : null;
    final h = dims.length == 2 ? int.tryParse(dims[1]) : null;
    if (w == null || h == null || cat.sizes.any((s) => s.w == w && s.h == h)) continue;
    out.add(CanvasSize(w, h));
  }
  out.sort((a, b) => (a.w * a.h).compareTo(b.w * b.h));
  return out;
}
