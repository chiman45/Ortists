import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Filled 48px button, shared by [PrimaryButton] and [GiltButton].
class _FilledAction extends StatelessWidget {
  const _FilledAction({
    required this.label,
    required this.onPressed,
    required this.background,
    required this.foreground,
    this.icon,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color background, foreground;
  final IconData? icon;
  final bool loading, expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(Radii.ui),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.ui),
          onTap: enabled ? onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: foreground))
                  else if (icon != null)
                    Icon(icon, size: 18, color: foreground),
                  if (loading || icon != null) const SizedBox(width: Insets.sm),
                  Text(
                    label,
                    style: OrtistsType.body.copyWith(color: foreground, fontWeight: FontWeight.w500, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one primary action on a screen (Continue, Publish, Save): warm
/// off-white with ink text, like the website's `--buy-bg` buttons.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FilledAction(
      label: label,
      onPressed: onPressed,
      background: c.buyBg,
      foreground: c.buyText,
      icon: icon,
      loading: loading,
      expand: expand,
    );
  }
}

/// Gilt button, only for acquiring art: Buy now, Hire an artist.
class GiltButton extends StatelessWidget {
  const GiltButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FilledAction(
      label: label,
      onPressed: onPressed,
      background: c.accent,
      foreground: c.accentInk,
      icon: icon,
      loading: loading,
      expand: expand,
    );
  }
}

/// Quiet outlined button (Share, Cancel, Upload photo…).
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
      icon: icon == null ? null : Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text1,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: BorderSide(color: c.borderCard),
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.ui)),
        textStyle: OrtistsType.body.copyWith(fontWeight: FontWeight.w500, height: 1.2),
      ),
    );
  }
}

/// Follow button everywhere (website `followStyle()`). Neutral on purpose:
/// solid ink when not following, a quiet outline once following.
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
        backgroundColor: following ? Colors.transparent : c.buyBg,
        foregroundColor: following ? c.text2 : c.buyText,
        side: BorderSide(color: following ? c.borderCard : c.buyBg),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.ui)),
        textStyle: OrtistsType.small.copyWith(fontWeight: FontWeight.w500),
      ),
      child: Text(following ? 'Following' : 'Follow'),
    );
  }
}

/// Card surface: faint ink fill, hairline border, card corners.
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
        border: Border.all(color: c.borderCard),
      ),
      child: child,
    );
  }
}

/// Museum wall label: small expanded caps (website `t-label`), e.g. "(Welcome back)".
class WallLabel extends StatelessWidget {
  const WallLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: OrtistsType.label.copyWith(color: color ?? context.colors.text4));
}
