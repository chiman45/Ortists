import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Ortists' own icons: the website's nav set (src/components/ui/NavIcons.tsx)
/// plus matching action icons, all on a 24px grid with a 2px rounded stroke.
/// Use [OrtIcon] like an [Icon]; it follows the surrounding [IconTheme] colour.
enum OrtGlyph {
  /// Feed — a house with a small smile (website)
  feed(
    '<path d="M3.5 11.2a2 2 0 0 1 .72-1.54l6.5-5.4a2 2 0 0 1 2.56 0l6.5 5.4a2 2 0 0 1 .72 1.54v6.3a3 3 0 0 1-3 3h-11a3 3 0 0 1-3-3Z"/><path d="M9.6 15.2q2.4 1.7 4.8 0"/>',
  ),

  /// Gallery — a shopfront with a scalloped awning (website)
  gallery(
    '<path d="M3.5 8.9 5.86 4.53a2 2 0 0 1 1.76-1.03h8.76a2 2 0 0 1 1.76 1.03L20.5 8.9a2.83 2.83 0 0 1-5.670 0 2.83 2.83 0 0 1-5.66 0 2.83 2.83 0 0 1-5.67 0Z"/><path d="M5 11.4v6.1a3 3 0 0 0 3 3h8a3 3 0 0 0 3-3v-6.1"/>',
  ),

  /// Profile — head and shoulders (website)
  profile(
    '<circle cx="12" cy="7.75" r="4.25"/><path d="M5.6 20.5h12.8a1.6 1.6 0 0 0 1.55-2C19.2 15.4 16 13.5 12 13.5s-7.2 1.9-7.95 5a1.6 1.6 0 0 0 1.55 2Z"/>',
  ),

  /// Hiring — a briefcase with a clasp (website)
  hiring(
    '<rect x="3.5" y="7" width="17" height="13.5" rx="3"/><path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7"/><path d="M3.5 12.4q8.5 1.2 17 0"/><rect x="11" y="11.6" width="2" height="3.2" rx="1" fill="currentColor" stroke="none"/>',
  ),

  /// Create — a plus (website)
  create('<path d="M12 5v14M5 12h14"/>'),

  /// Like
  heart(
    '<path d="M12 19.6c-.35 0-.7-.12-.98-.35C7.2 16.2 4 13.3 4 9.7 4 7.1 5.95 5 8.4 5c1.5 0 2.75.75 3.6 1.95C12.85 5.75 14.1 5 15.6 5 18.05 5 20 7.1 20 9.7c0 3.6-3.2 6.5-7.02 9.55-.28.23-.63.35-.98.35Z"/>',
  ),

  /// Liked
  heartFilled(
    '<path fill="currentColor" d="M12 19.6c-.35 0-.7-.12-.98-.35C7.2 16.2 4 13.3 4 9.7 4 7.1 5.95 5 8.4 5c1.5 0 2.75.75 3.6 1.95C12.85 5.75 14.1 5 15.6 5 18.05 5 20 7.1 20 9.7c0 3.6-3.2 6.5-7.02 9.55-.28.23-.63.35-.98.35Z"/>',
  ),

  /// Comment — a speech bubble
  comment(
    '<path d="M12 4.5c4.42 0 8 2.98 8 6.75S16.42 18 12 18c-.98 0-1.92-.14-2.8-.4L5.6 19.6a.5.5 0 0 1-.68-.6l.9-3.05C4.67 14.7 4 13.05 4 11.25 4 7.48 7.58 4.5 12 4.5Z"/>',
  ),

  /// Share — out of the tray
  share(
    '<path d="M8.5 9.5H7.5a3 3 0 0 0-3 3v5a3 3 0 0 0 3 3h9a3 3 0 0 0 3-3v-5a3 3 0 0 0-3-3h-1"/><path d="M12 14V3.5M8.5 7 12 3.5 15.5 7"/>',
  ),

  /// Save
  bookmark(
    '<path d="M6.5 6a2.5 2.5 0 0 1 2.5-2.5h6A2.5 2.5 0 0 1 17.5 6v13.6a.9.9 0 0 1-1.42.73L12 17.4l-4.08 2.93a.9.9 0 0 1-1.42-.73Z"/>',
  ),

  /// Saved
  bookmarkFilled(
    '<path fill="currentColor" d="M6.5 6a2.5 2.5 0 0 1 2.5-2.5h6A2.5 2.5 0 0 1 17.5 6v13.6a.9.9 0 0 1-1.42.73L12 17.4l-4.08 2.93a.9.9 0 0 1-1.42-.73Z"/>',
  ),

  /// Search
  search('<circle cx="10.75" cy="10.75" r="6.25"/><path d="m15.5 15.5 4.5 4.5"/>'),

  /// Notifications
  bell('<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15Z"/><path d="M10 20.9q2 1 4 0"/>'),

  /// Cart — a shopping bag, as on the website
  bag(
    '<path d="M5.4 8h13.2l-.86 10.2a2.5 2.5 0 0 1-2.5 2.3H8.76a2.5 2.5 0 0 1-2.5-2.3Z"/><path d="M9 10.5V7a3 3 0 0 1 6 0v3.5"/>',
  ),

  /// Back
  back('<path d="M14.5 5.5 8 12l6.5 6.5"/>'),

  /// Close
  close('<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>'),

  /// Edit — a pencil
  edit('<path d="M4.5 19.5l.9-3.9L15.6 5.4a2.1 2.1 0 0 1 3 0 2.1 2.1 0 0 1 0 3L8.4 18.6Z"/><path d="m13.8 7.2 3 3"/>'),

  /// More
  more(
    '<circle cx="6" cy="12" r="1.5" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.5" fill="currentColor" stroke="none"/><circle cx="18" cy="12" r="1.5" fill="currentColor" stroke="none"/>',
  ),

  /// Send — an arrow up
  send('<path d="M12 19V5M6.5 10.5 12 5l5.5 5.5"/>');

  const OrtGlyph(this.body);

  final String body;

  /// A whole SVG document; `currentColor` is tinted by [OrtIcon].
  String get svg =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">$body</svg>';
}

/// One [OrtGlyph], tinted with [color] (defaults to the surrounding icon colour,
/// so it follows selected/unselected states like an [Icon]).
class OrtIcon extends StatelessWidget {
  const OrtIcon(this.glyph, {super.key, this.size, this.color, this.semanticLabel});

  final OrtGlyph glyph;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    return SvgPicture.string(
      glyph.svg,
      key: ValueKey(glyph),
      width: s,
      height: s,
      semanticsLabel: semanticLabel,
      colorFilter: ColorFilter.mode(color ?? theme.color ?? const Color(0xFFEFE9DE), BlendMode.srcIn),
    );
  }
}
