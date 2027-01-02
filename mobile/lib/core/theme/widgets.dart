import 'package:flutter/material.dart';

import 'tokens.dart';

/// Solid off-white primary button (Save, Publish, Send…), the website's `--buy-bg`.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
    this.gilt = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;

  /// Gilt instead of off-white, for acquiring art (Hire), like the website.
  final bool gilt;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onPressed != null && !loading;
    final fg = gilt ? c.accentInk : c.onInk;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: 16, color: fg),
        if (loading || icon != null) const SizedBox(width: Insets.sm),
        Text(
          label,
          style: TextStyle(color: fg, fontWeight: FontWeight.w500, fontSize: 14),
        ),
      ],
    );

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: gilt ? c.accent : c.ink,
          borderRadius: BorderRadius.circular(Radii.button),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.button),
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined secondary button (Share, Cancel, Upload photo…).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text1,
        minimumSize: const Size(44, 44),
        side: BorderSide(color: c.borderCard),
        backgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
        textStyle: const TextStyle(fontWeight: FontWeight.w500),
      ),
    );
  }
}

/// Follow button used on every page (website `followStyle()`): solid ink to
/// follow, outlined once following.
class FollowButton extends StatelessWidget {
  const FollowButton({super.key, required this.following, required this.onPressed});

  final bool following;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 36),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        backgroundColor: following ? Colors.transparent : c.ink,
        foregroundColor: following ? c.text2 : c.onInk,
        side: BorderSide(color: following ? c.borderCard : c.ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
        textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      child: Text(following ? 'Following' : 'Follow'),
    );
  }
}

/// Glass card surface (website GLASS pattern without the blur).
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(Insets.lg)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}
