/// Parses free-text artwork sizes into centimetres so they can be drawn to
/// scale. Same rules as the website (`src/lib/dimensions.ts`): "40x60",
/// "40 × 60 cm", "24 x 36 in", "12×16 inches", "A4", "A3 print".
typedef SizeCm = ({double widthCm, double heightCm, String label});

const _paperMm = <String, (int, int)>{
  'A0': (841, 1189),
  'A1': (594, 841),
  'A2': (420, 594),
  'A3': (297, 420),
  'A4': (210, 297),
  'A5': (148, 210),
  'A6': (105, 148),
};

final _paperRe = RegExp(r'\b(A[0-6])\b', caseSensitive: false);
final _sizeRe = RegExp(
  r'''(\d+(?:\.\d+)?)\s*[x×*]\s*(\d+(?:\.\d+)?)\s*(cm|mm|in|inch|inches|"|ft|feet|')?''',
  caseSensitive: false,
);

/// Whole centimetres print without ".0" (29.7 stays 29.7), like JavaScript numbers.
String _num(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

SizeCm? parseDimensions(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;

  final paper = _paperRe.firstMatch(text);
  if (paper != null) {
    final name = paper[1]!.toUpperCase();
    final (w, h) = _paperMm[name]!;
    return (widthCm: w / 10, heightCm: h / 10, label: '$name · ${_num(w / 10)} × ${_num(h / 10)} cm');
  }

  final m = _sizeRe.firstMatch(text);
  if (m == null) return null;
  var w = double.parse(m[1]!);
  var h = double.parse(m[2]!);
  final unit = (m[3] ?? '').toLowerCase();
  var unitLabel = 'cm';
  if (unit.startsWith('in') || unit == '"') {
    w *= 2.54;
    h *= 2.54;
    unitLabel = 'in';
  } else if (unit.startsWith('f') || unit == "'") {
    w *= 30.48;
    h *= 30.48;
    unitLabel = 'ft';
  } else if (unit == 'mm') {
    w /= 10;
    h /= 10;
    unitLabel = 'mm';
  }
  if (!(w > 0 && h > 0) || w > 1000 || h > 1000) return null;

  final label = unitLabel == 'cm'
      ? '${m[1]} × ${m[2]} cm'
      : '${m[1]} × ${m[2]} $unitLabel · ${w.round()} × ${h.round()} cm';
  return (widthCm: w, heightCm: h, label: label);
}
