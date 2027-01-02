import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

enum ResponseUnit { hours, days }

/// Numbers offered for each unit.
const responseChoices = {
  ResponseUnit.hours: [1, 2, 4, 6, 12, 24, 48],
  ResponseUnit.days: [1, 2, 3, 5, 7, 14],
};

/// "Within 24 hours" / "Within 1 day" — the text saved in `profiles.response_time`
/// and shown on the profile (the website shows the same string).
String formatResponseTime(int n, ResponseUnit unit) {
  final word = unit == ResponseUnit.hours ? 'hour' : 'day';
  return 'Within $n $word${n == 1 ? '' : 's'}';
}

/// Reads a saved response time back. Older free-text values ("Same day",
/// "ASAP") that don't say hours or days fall back to 24 hours.
({int n, ResponseUnit unit}) parseResponseTime(String? text) {
  final m = RegExp(r'(\d+)\s*(h|hour|hr|d|day)', caseSensitive: false).firstMatch(text ?? '');
  if (m == null) return (n: 24, unit: ResponseUnit.hours);
  final n = int.parse(m[1]!);
  final unit = m[2]!.toLowerCase().startsWith('d') ? ResponseUnit.days : ResponseUnit.hours;
  return (n: n < 1 ? 1 : n, unit: unit);
}

/// Response time as a Hours / Days switch and a row of numbers, instead of a
/// text box. Calls [onChanged] with the formatted text.
class ResponseTimePicker extends StatelessWidget {
  const ResponseTimePicker({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final current = parseResponseTime(value);
    final choices = responseChoices[current.unit]!;

    void pickUnit(ResponseUnit unit) {
      if (unit == current.unit) return;
      // Keep roughly the same time when switching: 48 hours → 2 days, 3 days → 48 hours (the most offered)
      final n = unit == ResponseUnit.days
          ? (current.n / 24).ceil().clamp(1, 14)
          : (current.n * 24).clamp(1, 48);
      final options = responseChoices[unit]!;
      final nearest = options.reduce((a, b) => (a - n).abs() <= (b - n).abs() ? a : b);
      onChanged(formatResponseTime(nearest, unit));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<ResponseUnit>(
          key: const Key('response-unit'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ResponseUnit.hours, label: Text('Hours')),
            ButtonSegment(value: ResponseUnit.days, label: Text('Days')),
          ],
          selected: {current.unit},
          onSelectionChanged: (s) => pickUnit(s.first),
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.ink : null),
            foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? c.onInk : c.text3,
            ),
            side: WidgetStatePropertyAll(BorderSide(color: c.borderCard)),
          ),
        ),
        const SizedBox(height: Insets.md),
        Wrap(
          spacing: Insets.sm,
          runSpacing: Insets.sm,
          children: [
            for (final n in choices)
              ChoiceChip(
                key: Key('response-$n-${current.unit.name}'),
                label: Text('$n'),
                selected: n == current.n,
                showCheckmark: false,
                onSelected: (_) => onChanged(formatResponseTime(n, current.unit)),
                labelStyle: TextStyle(
                  color: n == current.n ? c.onInk : c.text2,
                  fontWeight: FontWeight.w500,
                ),
                selectedColor: c.ink,
                backgroundColor: c.card,
                side: BorderSide(color: n == current.n ? c.ink : c.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Clients see: ${formatResponseTime(current.n, current.unit)}',
          style: TextStyle(color: c.text5, fontSize: 11),
        ),
      ],
    );
  }
}
