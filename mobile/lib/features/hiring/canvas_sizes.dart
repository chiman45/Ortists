/// Canvas sizes offered on commissions, grouped by canvas shape, with
/// floating-frame prices (₹). Inches, width × height. Circle and panoramic
/// canvases are sold without a frame.
///
/// Port of the website's `src/lib/canvasSizes.ts` and `src/lib/pricing.ts`.
/// The hire form writes these labels and prices into the request text, so
/// both must stay identical to the website.
library;

class CanvasSize {
  const CanvasSize(this.w, this.h, this.frame, [this.note]);
  final int w, h;

  /// Floating-frame price, or null for shapes sold without a frame.
  final int? frame;
  final String? note;
}

class CanvasCategory {
  const CanvasCategory({required this.id, required this.label, required this.frameable, required this.sizes});
  final String id, label;
  final bool frameable;
  final List<CanvasSize> sizes;
}

const canvasCategories = <CanvasCategory>[
  CanvasCategory(
    id: 'square',
    label: 'Square',
    frameable: true,
    sizes: [
      CanvasSize(8, 8, 500),
      CanvasSize(10, 10, 700),
      CanvasSize(12, 12, 900),
      CanvasSize(14, 14, 1100),
      CanvasSize(16, 16, 1300),
      CanvasSize(18, 18, 1500),
      CanvasSize(20, 20, 1700),
      CanvasSize(24, 24, 2100, "2' × 2'"),
      CanvasSize(30, 30, 2800, "2.5' × 2.5'"),
      CanvasSize(36, 36, 3400, "3' × 3'"),
      CanvasSize(42, 42, 4000, "3.5' × 3.5'"),
      CanvasSize(48, 48, 4800, "4' × 4'"),
      CanvasSize(54, 54, 5400, "4.5' × 4.5'"),
    ],
  ),
  CanvasCategory(
    id: 'popular',
    label: 'Popular',
    frameable: true,
    sizes: [
      CanvasSize(8, 8, 500),
      CanvasSize(11, 14, 900),
      CanvasSize(12, 12, 900),
      CanvasSize(16, 16, 1300),
      CanvasSize(18, 24, 1800),
      CanvasSize(16, 20, 1700),
      CanvasSize(24, 36, 2800),
      CanvasSize(30, 40, 3400),
    ],
  ),
  CanvasCategory(
    id: 'portrait',
    label: 'Portrait',
    frameable: true,
    sizes: [
      CanvasSize(8, 10, 550),
      CanvasSize(8, 12, 800),
      CanvasSize(12, 16, 1150),
      CanvasSize(12, 18, 1250),
      CanvasSize(16, 24, 1800),
      CanvasSize(20, 30, 2250),
      CanvasSize(24, 36, 2800),
      CanvasSize(30, 40, 3400),
      CanvasSize(36, 48, 4200),
      CanvasSize(48, 72, 6600),
    ],
  ),
  CanvasCategory(
    id: 'rectangle',
    label: 'Rectangle',
    frameable: true,
    sizes: [
      CanvasSize(8, 10, 550),
      CanvasSize(8, 12, 800),
      CanvasSize(11, 14, 900),
      CanvasSize(12, 16, 1150),
      CanvasSize(12, 18, 1250),
      CanvasSize(16, 20, 1700),
      CanvasSize(20, 30, 2250),
      CanvasSize(36, 48, 4200),
    ],
  ),
  CanvasCategory(
    id: 'circle',
    label: 'Circle',
    frameable: false,
    sizes: [
      CanvasSize(10, 10, null, '10" diameter'),
      CanvasSize(12, 12, null, '12" diameter'),
      CanvasSize(14, 14, null, '14" diameter'),
      CanvasSize(16, 16, null, '16" diameter'),
      CanvasSize(20, 20, null, '20" diameter'),
      CanvasSize(24, 24, null, '24" diameter'),
      CanvasSize(28, 28, null, '28" diameter'),
      CanvasSize(32, 32, null, '32" diameter'),
      CanvasSize(36, 36, null, '36" diameter'),
    ],
  ),
  CanvasCategory(
    id: 'panoramic',
    label: 'Panoramic',
    frameable: false,
    sizes: [
      CanvasSize(8, 24, null),
      CanvasSize(10, 40, null),
      CanvasSize(10, 30, null),
      CanvasSize(12, 36, null),
      CanvasSize(15, 45, null),
      CanvasSize(16, 48, null),
      CanvasSize(18, 54, null),
      CanvasSize(20, 54, null),
    ],
  ),
];

CanvasCategory categoryById(String id) =>
    canvasCategories.firstWhere((c) => c.id == id, orElse: () => canvasCategories.first);

/// Options for the custom W × H dropdowns.
const customInches = [8, 10, 11, 12, 14, 16, 18, 20, 24, 30, 36, 40, 42, 48, 54, 60, 72];

/// `10" × 10"`
String sizeLabel(int w, int h) => '$w" × $h"';

/// Key into an artist's `profiles.size_prices` map, e.g. `square:16x16`.
String sizeKey(String categoryId, int w, int h) => '$categoryId:${w}x$h';

/// The artist's own (pre-fee, unframed) price for a size, or null if they haven't set one.
num? artistSizePrice(Map<String, num> prices, String categoryId, int w, int h) {
  final p = prices[sizeKey(categoryId, w, h)];
  return p != null && p > 0 ? p : null;
}

/// Floating-frame price for a size within a canvas shape.
/// - Shapes sold without a frame (circle, panoramic) → null.
/// - Listed sizes use the price sheet exactly (either orientation).
/// - Anything else is estimated (≈ ₹100 per inch of average side), rounded to
///   ₹50 and flagged as approximate.
({int price, bool exact})? framePrice(int w, int h, [String categoryId = 'square']) {
  final cat = categoryById(categoryId);
  if (!cat.frameable) return null;
  bool match(CanvasSize x) => (x.w == w && x.h == h) || (x.w == h && x.h == w);
  final listed =
      cat.sizes.where(match).firstOrNull ??
      canvasCategories.where((c) => c.frameable).expand((c) => c.sizes).where(match).firstOrNull;
  final frame = listed?.frame;
  if (frame != null && frame > 0) return (price: frame, exact: true);
  final avgSide = (w + h) / 2;
  final estimate = ((100 * avgSide - 300) / 50).round() * 50;
  return (price: estimate < 500 ? 500 : estimate, exact: false);
}

/// Ortists adds a 30% platform fee on top of the artist's price. Clients only
/// ever see the combined figure; the fee is never shown as its own line.
const platformFeeRate = 0.30;

/// Client-facing amount for an artist-set price.
int withPlatformFee(num artistPrice) => (artistPrice * (1 + platformFeeRate)).round();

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
    out.add(CanvasSize(w, h, null)); // frame price is estimated from the size
  }
  out.sort((a, b) => (a.w * a.h).compareTo(b.w * b.h));
  return out;
}
