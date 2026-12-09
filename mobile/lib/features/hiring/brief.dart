import 'hiring_format.dart';

/// The hire form stores everything the client wrote in `project_description`:
///
///     brief \n\n details \n\n "Canvas size: …" \n\n "Deliverables: …" \n\n "References:\n<url>\n<url>"
///
/// [parseBrief] turns that text back into its parts. It is a line-for-line
/// port of `parseBrief` in the website's `src/components/hiring/HireBrief.tsx`
/// — keep the two in step.
class ParsedBrief {
  /// What the client wrote, paragraph by paragraph.
  final List<String> text = [];
  String? canvas;
  String? deliverables;
  final List<String> images = [];
  final List<String> links = [];

  /// Reference lines that are not links.
  final List<String> notes = [];

  int get referenceCount => images.length + links.length + notes.length;
}

final _imageRe = RegExp(r'\.(png|jpe?g|gif|webp|avif|svg)(\?|$)', caseSensitive: false);
final _urlRe = RegExp(r'^https?:\/\/\S+$', caseSensitive: false);
final _paragraphBreak = RegExp(r'\n{2,}');
final _referencesRe = RegExp(r'^References:', caseSensitive: false);
final _referencesStrip = RegExp(r'^References:\s*', caseSensitive: false);
final _canvasRe = RegExp(r'^Canvas size:', caseSensitive: false);
final _canvasStrip = RegExp(r'^Canvas size:\s*', caseSensitive: false);
final _deliverablesRe = RegExp(r'^Deliverables:', caseSensitive: false);
final _deliverablesStrip = RegExp(r'^Deliverables:\s*', caseSensitive: false);

/// Whether a reference is a picture (shown as a thumbnail) rather than a link.
bool isImageUrl(String url) => _imageRe.hasMatch(url);

ParsedBrief parseBrief(String? description) {
  final out = ParsedBrief();
  final parts = (description ?? '').split(_paragraphBreak).map((p) => p.trim()).where((p) => p.isNotEmpty);
  for (final part in parts) {
    if (_referencesRe.hasMatch(part)) {
      final lines = part.replaceFirst(_referencesStrip, '').split('\n').map((l) => l.trim());
      for (final line in lines.where((l) => l.isNotEmpty)) {
        if (!_urlRe.hasMatch(line)) {
          out.notes.add(line);
        } else if (_imageRe.hasMatch(line)) {
          out.images.add(line);
        } else {
          out.links.add(line);
        }
      }
    } else if (_canvasRe.hasMatch(part)) {
      out.canvas = part.replaceFirst(_canvasStrip, '');
    } else if (_deliverablesRe.hasMatch(part)) {
      out.deliverables = part.replaceFirst(_deliverablesStrip, '');
    } else {
      out.text.add(part);
    }
  }
  return out;
}

final _canvasParts = RegExp(r'^(.*?)\s*\((.+)\)\s*$', dotAll: false);
final _dash = RegExp(r'\s*—\s*');

/// `Square 10" × 10" (floating frame ₹700)` → size + framing as two facts.
({String size, String? frame}) splitCanvas(String canvas) {
  final m = _canvasParts.firstMatch(canvas);
  if (m == null) return (size: canvas, frame: null);
  final frame = m.group(2)!.replaceAll(_dash, ', ');
  return (size: m.group(1)!, frame: frame[0].toUpperCase() + frame.substring(1));
}

/// `2026-12-11` → "11 Dec 2026" plus how far away it is. Free text is kept as written.
({String date, String? note, bool urgent}) describeDeadline(String deadline) {
  final d = parseDeadline(deadline);
  if (d == null) return (date: deadline, note: null, urgent: false);
  final days = daysUntil(deadline)!;
  return (
    date: shortDate(d),
    note: days < 0
        ? 'Date has passed'
        : days == 0
        ? 'Today'
        : '${plural(days, 'day')} from now',
    urgent: days <= 3,
  );
}

final _deliverableSplit = RegExp(r'\n|;|,(?!\d)|\s+and\s+', caseSensitive: false);
final _deliverableBullet = RegExp(r'^[\s\-•*\d.)]+');

/// "A poster, 2 social banners\nSource file" → ["A poster", "2 social banners", "Source file"]
/// (port of `splitDeliverables` in the website's project page).
List<String> splitDeliverables(String? text) => (text ?? '')
    .split(_deliverableSplit)
    .map((s) => s.replaceFirst(_deliverableBullet, '').trim())
    .where((s) => s.isNotEmpty)
    .toList();

final _anyUrl = RegExp(r'''https?:\/\/[^\s<>"{}|\\^`\[\]]+''');
final _trailingPunctuation = RegExp(r'[.,;!?)]$');

/// Every link found in chat [texts], in order, without repeats.
List<String> extractUrls(Iterable<String> texts) {
  final seen = <String>{};
  return [
    for (final t in texts)
      for (final m in _anyUrl.allMatches(t))
        if (seen.add(m.group(0)!.replaceFirst(_trailingPunctuation, '')))
          m.group(0)!.replaceFirst(_trailingPunctuation, ''),
  ];
}
