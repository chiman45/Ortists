import 'package:material_ui/material_ui.dart';

/// Ortists colours: the website's dark theme (`src/app/globals.css`, `:root`).
/// The interface is the wall and the lighting; the art is the colour.
/// Widgets read these via `context.colors`; never hard-code colours in widgets.
@immutable
class OrtistsColors extends ThemeExtension<OrtistsColors> {
  const OrtistsColors({
    required this.bg,
    required this.raised,
    required this.card,
    required this.hover,
    required this.input,
    required this.subtle,
    required this.muted,
    required this.border,
    required this.borderCard,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.text4,
    required this.text5,
    required this.text6,
    required this.icon,
    required this.shadow,
    required this.buyBg,
    required this.buyText,
    required this.accent,
    required this.accentInk,
    required this.accentSoft,
    required this.danger,
    required this.positive,
  });

  /// Page, sheets and dialogs, cards, pressed rows, fields, chips, tracks.
  final Color bg, raised, card, hover, input, subtle, muted;
  final Color border, borderCard;

  /// Text ramp, strongest first, and the default icon colour.
  final Color text1, text2, text3, text4, text5, text6, icon;
  final Color shadow;

  /// Primary action (Create post, Continue, Follow): warm off-white, ink text.
  final Color buyBg, buyText;

  /// Gilt, the one accent. It means "acquire": Buy now, Hire, the price.
  /// Nothing else takes it: not Follow, not likes, not links.
  final Color accent, accentInk, accentSoft;

  /// Only for reporting state (errors, done).
  final Color danger, positive;

  static const dark = OrtistsColors(
    bg: Color(0xFF161513),
    raised: Color(0xFF1F1D1B),
    card: Color(0x0AEFE9DE), // ink 4%
    hover: Color(0x0DEFE9DE), // 5%
    input: Color(0x0FEFE9DE), // 6%
    subtle: Color(0x0FEFE9DE), // 6%
    muted: Color(0x17EFE9DE), // 9%
    border: Color(0x14EFE9DE), // 8%
    borderCard: Color(0x1CEFE9DE), // 11%
    text1: Color(0xFFEFE9DE),
    text2: Color(0xC2EFE9DE), // 76%
    text3: Color(0x9EEFE9DE), // 62%
    text4: Color(0x8AEFE9DE), // 54%
    text5: Color(0x78EFE9DE), // 47%
    text6: Color(0x57EFE9DE), // 34%
    icon: Color(0x94EFE9DE), // 58%
    shadow: Color(0x52000000), // black 32%
    buyBg: Color(0xFFEFE9DE),
    buyText: Color(0xFF161513),
    accent: Color(0xFFC8A15F),
    accentInk: Color(0xFF161513),
    accentSoft: Color(0x24C8A15F), // gilt 14%
    danger: Color(0xFFE5484D),
    positive: Color(0xFF4CC38A),
  );

  @override
  OrtistsColors copyWith() => this;

  @override
  OrtistsColors lerp(OrtistsColors? other, double t) => this;
}

/// Spacing in 4px steps (website: 4, 8, 12, 16, 24, 32, 48, 64).
abstract final class Insets {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0, xxxl = 48.0;
}

/// The three corner sizes (website `--radius-art/ui/card`). Nothing else.
abstract final class Radii {
  /// Artwork, frames and image tiles: paintings have square corners.
  static const art = 2.0;

  /// Buttons, inputs, menus, chips.
  static const ui = 10.0;

  /// Cards, panels, sheets and dialogs.
  static const card = 14.0;

  /// Fully round (avatars, count badges).
  static const pill = 999.0;
}

/// Type scale: the website's `t-*` classes (`globals.css`) at their phone sizes.
/// Archivo for everything; Newsreader light only via [serif].
abstract final class OrtistsType {
  static const family = 'Archivo';

  /// One per screen at most: the big statement.
  static const display = TextStyle(fontSize: 44, height: 0.95, letterSpacing: -1.54, fontWeight: FontWeight.w400);

  /// Screen and section headlines.
  static const h1 = TextStyle(fontSize: 34, height: 1.02, letterSpacing: -1.02, fontWeight: FontWeight.w400);

  /// Tile and block titles.
  static const h2 = TextStyle(fontSize: 26, height: 1.08, letterSpacing: -0.52, fontWeight: FontWeight.w500);

  /// Small headings.
  static const h3 = TextStyle(fontSize: 20, height: 1.25, letterSpacing: -0.2, fontWeight: FontWeight.w500);

  /// Intro paragraph under a headline.
  static const lead = TextStyle(fontSize: 17, height: 1.55, fontWeight: FontWeight.w400);

  /// Running text.
  static const body = TextStyle(fontSize: 15, height: 1.6, fontWeight: FontWeight.w400);

  /// UI text, buttons, captions.
  static const small = TextStyle(fontSize: 13, height: 1.5, fontWeight: FontWeight.w400);

  /// Section indices and wall labels only. Pass the text through `.toUpperCase()`
  /// (or use `WallLabel`): Flutter has no text-transform.
  static const label = TextStyle(
    fontFamily: 'ArchivoExpanded',
    fontSize: 11,
    height: 1.4,
    letterSpacing: 0.66,
    fontWeight: FontWeight.w500,
  );

  /// The one serif phrase inside a headline (Newsreader light italic). Merge onto
  /// a headline style: `OrtistsType.h1.merge(OrtistsType.serif)`.
  static const serif = TextStyle(fontFamily: 'Newsreader', fontStyle: FontStyle.italic, fontWeight: FontWeight.w300);
}

extension OrtistsThemeX on BuildContext {
  OrtistsColors get colors => Theme.of(this).extension<OrtistsColors>()!;
}
