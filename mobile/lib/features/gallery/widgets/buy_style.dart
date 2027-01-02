import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

// Look of the buying pages (cart, checkout, price panel), from the website:
// off-white buy buttons, Archivo headings, hairline lists.

/// Website `--buy-bg` / `--buy-text` (dark theme).
const kBuyBg = Color(0xFFEFE9DE);
const kBuyText = Color(0xFF161513);

/// Amber used for "can't be delivered" notes, green for "delivers here".
const kWarn = Color(0xFFF59E0B);
const kOk = Color(0xFF10B981);

/// Page headings on the buying pages. The website dropped its serif for
/// Archivo (DESIGN.md), so these are the app font at a light heading weight.
TextStyle serif(
  BuildContext context, {
  double size = 22,
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => TextStyle(
  fontSize: size,
  // Website headings are 400–500; callers asking for bold get medium
  fontWeight: weight.value > FontWeight.w500.value ? FontWeight.w500 : weight,
  letterSpacing: size >= 20 ? -0.02 * size : 0,
  color: color ?? context.colors.text1,
);

/// Small spaced-out capitals ("ORDER SUMMARY", "DELIVERING TO").
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 2,
      color: color ?? context.colors.text4,
    ),
  );
}

/// Filled off-white button ("Buy Now", "Proceed to buy", "Pay ₹…").
class BuyButton extends StatelessWidget {
  const BuyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.pill = true,
    this.gilt = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;

  /// Fully rounded (cart, checkout) or 10px corners (price panel).
  final bool pill;

  /// Gilt instead of off-white: "Buy now" on an artwork, like the website.
  final bool gilt;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final on = onPressed != null;
    final fg = !on ? c.text4 : (gilt ? c.accentInk : kBuyText);
    return Material(
      color: !on ? c.subtle : (gilt ? c.accent : kBuyBg),
      borderRadius: BorderRadius.circular(pill ? Radii.pill : Radii.button),
      child: InkWell(
        borderRadius: BorderRadius.circular(pill ? Radii.pill : Radii.button),
        onTap: loading ? null : onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  ),
                  const SizedBox(width: Insets.sm),
                ] else if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: Insets.sm),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w500, fontSize: 14),
                  ),
                ),
                if (trailingIcon != null && !loading) ...[
                  const SizedBox(width: Insets.sm),
                  Icon(trailingIcon, size: 16, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined off-white button ("Add to Cart", "Add").
class BuyOutlineButton extends StatelessWidget {
  const BuyOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.pill = false,
    this.compact = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool pill;

  /// Small version for grid cards (still a 44px tap target).
  final bool compact;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(pill ? Radii.pill : Radii.button);
    final on = onPressed != null;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: Opacity(
        opacity: on ? 1 : 0.5,
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: const BorderSide(color: kBuyBg),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: loading ? null : onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 44 : 48, minWidth: 44),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: compact ? 8 : 12),
                child: Row(
                  mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: kBuyBg),
                      )
                    else if (icon != null)
                      Icon(icon, size: compact ? 14 : 16, color: kBuyBg),
                    if (loading || icon != null) SizedBox(width: compact ? 4 : Insets.sm),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: kBuyBg,
                          fontWeight: FontWeight.w600,
                          fontSize: compact ? 12 : 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Red message box for a failed action.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key, this.action});

  final String message;

  /// Optional link-style button under the message (e.g. "Try again").
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
        decoration: BoxDecoration(
          color: c.danger.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(Radii.button),
          border: Border.all(color: c.danger.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.warning_amber_rounded, size: 16, color: c.danger),
            ),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: TextStyle(color: c.danger, fontSize: 14, height: 1.4)),
                  ?action,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Purple text link with a 44px tap target ("Change", "Try again", "View all").
class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap, this.icon, this.color, this.underline = false});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;
  final bool underline;

  @override
  Widget build(BuildContext context) {
    final col = color ?? context.colors.accentText;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 15, color: col), const SizedBox(width: 6)],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: col,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    decoration: underline ? TextDecoration.underline : null,
                    decorationColor: col,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A cropped artwork thumbnail with a neutral fallback.
class ArtThumb extends StatelessWidget {
  const ArtThumb({super.key, required this.url, this.width, this.height, this.radius = 8});

  final String url;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget box(IconData? icon) => Container(
      width: width,
      height: height,
      color: c.subtle,
      alignment: Alignment.center,
      child: icon == null ? null : Icon(icon, color: c.text6, size: 20),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isEmpty
          ? box(Icons.image_not_supported_outlined)
          : CachedNetworkImage(
              imageUrl: url,
              width: width,
              height: height,
              fit: BoxFit.cover,
              fadeInDuration: const Duration(milliseconds: 150),
              placeholder: (_, _) => box(null),
              errorWidget: (_, _, _) => box(Icons.broken_image_outlined),
            ),
    );
  }
}

/// Full-page message with an optional button (empty, error and signed-out states).
class PageMessage extends StatelessWidget {
  const PageMessage({super.key, required this.title, this.body, this.icon, this.action});

  final String title;
  final String? body;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Insets.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 44, color: c.text5), const SizedBox(height: Insets.lg)],
            Text(title, textAlign: TextAlign.center, style: serif(context, size: 24)),
            if (body != null) ...[
              const SizedBox(height: Insets.sm),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text4, fontSize: 14, height: 1.5),
              ),
            ],
            if (action != null) ...[const SizedBox(height: Insets.xl), action!],
          ],
        ),
      ),
    );
  }
}
