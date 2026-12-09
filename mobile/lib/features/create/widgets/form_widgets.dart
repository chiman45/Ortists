import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

/// Small label above a form field, with an optional note on the right.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false, this.trailing, this.trailingActive = false});

  final String text;
  final bool required;
  final String? trailing;
  final bool trailingActive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w500),
          ),
          if (required) Text(' *', style: TextStyle(color: c.accentText, fontSize: 12)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!, style: TextStyle(color: trailingActive ? c.accentText : c.text5, fontSize: 11)),
        ],
      ),
    );
  }
}

/// A wrap of pill chips. [max] caps how many can be picked at once
/// (the rest go dim, like on the website); `max: 1` behaves like radio buttons
/// that can be cleared by tapping again.
class OptionChips extends StatelessWidget {
  const OptionChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.max = 1,
    this.enabled = true,
  });

  final List<String> options;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final bool enabled;

  void _toggle(String o) {
    if (selected.contains(o)) {
      onChanged([...selected]..remove(o));
    } else if (max == 1) {
      onChanged([o]);
    } else if (selected.length < max) {
      onChanged([...selected, o]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: Insets.sm,
      children: [
        for (final o in options)
          () {
            final on = selected.contains(o);
            final maxed = !on && max > 1 && selected.length >= max;
            return Semantics(
              button: true,
              selected: on,
              enabled: enabled && !maxed,
              label: o,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: enabled && !maxed ? () => _toggle(o) : null,
                // 44px tall tap area around a slimmer pill
                child: SizedBox(
                  height: 44,
                  child: Center(
                    widthFactor: 1,
                    child: Opacity(
                      opacity: maxed ? 0.45 : 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: on ? c.accent : c.card,
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: on ? c.accent : c.border),
                        ),
                        child: Text(
                          o,
                          style: TextStyle(
                            color: on ? Colors.white : c.text3,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// A labelled on/off row inside a hairline card.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.only(left: Insets.lg, right: Insets.sm, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.input),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(color: c.text2, fontSize: 14, fontWeight: FontWeight.w500),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!, style: TextStyle(color: c.text5, fontSize: 12)),
                  ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: c.accent,
            inactiveTrackColor: c.subtle,
          ),
        ],
      ),
    );
  }
}

/// Red banner for a failed action, with an optional Retry button.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message, this.onRetry, this.retryLabel = 'Retry'});

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(Insets.md, 6, 6, 6),
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: c.danger.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(Radii.input),
          border: Border.all(color: c.danger.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: c.danger),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(message, style: TextStyle(color: c.danger, fontSize: 13, height: 1.3)),
              ),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(foregroundColor: c.text1, minimumSize: const Size(64, 44)),
                child: Text(retryLabel),
              ),
          ],
        ),
      ),
    );
  }
}

/// Explains that buyers pay the artist's price plus the platform fee.
class BuyerPriceNote extends StatelessWidget {
  const BuyerPriceNote({
    super.key,
    required this.symbol,
    required this.artistPrice,
    required this.buyerPrice,
  });

  final String symbol;
  final String artistPrice;
  final String buyerPrice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Buyers see '),
          TextSpan(
            text: '$symbol$buyerPrice',
            style: TextStyle(color: c.accentText, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: ' — your $symbol$artistPrice plus the 30% Ortists platform fee.'),
        ],
      ),
      style: TextStyle(color: c.text4, fontSize: 12, height: 1.35),
    );
  }
}
