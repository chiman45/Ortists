import 'package:flutter/material.dart';

/// Ortists colours — mirror of the website's dark theme (`src/app/globals.css`,
/// rules in `DESIGN.md`): a warm studio near-black, warm off-white ink, and no
/// colour accent except gilt, which only marks acquiring art (buy, hire, price).
/// Widgets read these via `context.colors`; never hard-code colours in widgets.
@immutable
class OrtistsColors extends ThemeExtension<OrtistsColors> {
  const OrtistsColors({
    required this.bg,
    required this.raised,
    required this.card,
    required this.subtle,
    required this.muted,
    required this.input,
    required this.border,
    required this.borderCard,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.text4,
    required this.text5,
    required this.text6,
    required this.ink,
    required this.onInk,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.accentText,
    required this.danger,
    required this.success,
    required this.warn,
  });

  final Color bg, raised, card, subtle, muted, input, border, borderCard;
  final Color text1, text2, text3, text4, text5, text6;

  /// Primary actions (website `--buy-bg` / `--buy-text`): Publish, Save,
  /// Follow, the selected chip, the dock's "+". Off-white with dark text.
  final Color ink, onInk;

  /// Gilt (website `--accent`): Buy now, Hire, prices, order progress. Nothing else.
  final Color accent, accentSoft, accentInk;

  /// Emphasised text and icons (links, "Saved", "Edit"): plain ink, no colour.
  final Color accentText;

  final Color danger, success, warn;

  static const dark = OrtistsColors(
    bg: Color(0xFF161513),
    raised: Color(0xFF1F1D1B),
    card: Color(0x0AEFE9DE), // ink 4%
    subtle: Color(0x0FEFE9DE), // 6%
    muted: Color(0x17EFE9DE), // 9%
    input: Color(0x0FEFE9DE), // 6%
    border: Color(0x14EFE9DE), // 8%
    borderCard: Color(0x1CEFE9DE), // 11%
    text1: Color(0xFFEFE9DE),
    text2: Color(0xC2EFE9DE), // 76%
    text3: Color(0x9EEFE9DE), // 62%
    text4: Color(0x8AEFE9DE), // 54%
    text5: Color(0x78EFE9DE), // 47%
    text6: Color(0x57EFE9DE), // 34%
    ink: Color(0xFFEFE9DE),
    onInk: Color(0xFF161513),
    accent: Color(0xFFC8A15F),
    accentSoft: Color(0x24C8A15F), // 14%
    accentInk: Color(0xFF161513),
    accentText: Color(0xFFEFE9DE),
    danger: Color(0xFFE5484D),
    success: Color(0xFF4CC38A),
    warn: Color(0xFFE0A84A),
  );

  @override
  OrtistsColors copyWith() => this;

  @override
  OrtistsColors lerp(OrtistsColors? other, double t) => this;
}

/// Spacing and radius scale used across the app.
abstract final class Insets {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
}

/// Corners: artwork tiles 14, rounded like pins (the owner asked for this in
/// the app, instead of the website's square art). The big artwork on its own
/// page is 29: the floating Back button (42 round) sits 8 in from its corner,
/// so 21 + 8 keeps the two curves concentric. Buttons and inputs 10, cards and
/// panels 14. Pills stay round.
abstract final class Radii {
  static const art = 14.0, artwork = 29.0, button = 10.0, input = 10.0, card = 14.0, sheet = 14.0, pill = 999.0;
}

extension OrtistsThemeX on BuildContext {
  OrtistsColors get colors => Theme.of(this).extension<OrtistsColors>()!;
}
