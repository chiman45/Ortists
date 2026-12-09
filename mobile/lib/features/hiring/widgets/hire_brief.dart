import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/tokens.dart';
import '../brief.dart';
import '../hiring_format.dart';
import 'hiring_common.dart';

/// A hire request shown as a readable brief: the client's own words as a
/// quotation, the practical details one per row, then the reference images
/// and links. Mirrors the website's `HireBrief`.
///
/// Pass [budget] only when the viewer is the client: it is the client's
/// price, so the artist must never see it.
class HireBriefView extends StatelessWidget {
  const HireBriefView({super.key, required this.description, this.deadline, this.budget});

  final String? description;
  final String? deadline;
  final num? budget;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = parseBrief(description);
    final canvas = b.canvas == null ? null : splitCanvas(b.canvas!);
    final due = (deadline == null || deadline!.isEmpty) ? null : describeDeadline(deadline!);
    final lead = b.text.isEmpty ? null : b.text.first;
    final rest = b.text.skip(1).toList();
    final amount = budget;

    final facts = <_Fact>[
      if (due != null)
        _Fact(Icons.calendar_today_rounded, 'Deadline', due.date, note: due.note, urgent: due.urgent),
      if (canvas != null) _Fact(Icons.straighten_rounded, 'Canvas size', canvas.size),
      if (canvas?.frame != null) _Fact(Icons.filter_frames_outlined, 'Framing', canvas!.frame!),
      if (b.deliverables != null) _Fact(Icons.inventory_2_outlined, 'Deliverables', b.deliverables!),
      if (amount != null && amount > 0)
        _Fact(Icons.account_balance_wallet_outlined, 'Your budget', inr(amount)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The client's own words, set like a quotation
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c.accent, c.accentDeep],
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow("In the client's words", color: c.accentText),
                    const SizedBox(height: Insets.md),
                    if (lead != null)
                      Text(
                        lead,
                        style: GoogleFonts.playfairDisplay(
                          color: c.text1,
                          fontSize: 20,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    else
                      Text(
                        'No written description was added.',
                        style: GoogleFonts.playfairDisplay(
                          color: c.text4,
                          fontSize: 18,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    for (final t in rest)
                      Padding(
                        padding: const EdgeInsets.only(top: Insets.md),
                        child: Text(t, style: TextStyle(color: c.text3, fontSize: 15, height: 1.6)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // The practical details, one per row
        if (facts.isNotEmpty) ...[
          const SizedBox(height: Insets.xxl),
          Container(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                for (final (i, f) in facts.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: 14),
                    decoration: BoxDecoration(
                      border: i == 0 ? null : Border(top: BorderSide(color: c.border)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: c.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(f.icon, size: 15, color: c.accentText),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(f.label, style: TextStyle(color: c.text4, fontSize: 12)),
                              const SizedBox(height: 2),
                              Text(
                                f.value,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                              if (f.note != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    f.note!,
                                    style: TextStyle(
                                      color: f.urgent ? HiringTints.softRed : c.text5,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],

        // Reference material
        if (b.referenceCount > 0) ...[
          const SizedBox(height: Insets.xxl),
          Eyebrow('Reference${b.referenceCount > 1 ? 's' : ''} from the client'),
          const SizedBox(height: Insets.md),
          for (final (i, src) in b.images.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: i == b.images.length - 1 ? 0 : Insets.md),
              child: _ReferenceImage(src: src, index: i, single: b.images.length == 1),
            ),
          for (final l in b.links)
            InkWell(
              onTap: () => openExternal(context, l),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Icon(Icons.open_in_new_rounded, size: 14, color: c.accentText),
                    const SizedBox(width: Insets.sm),
                    Expanded(
                      child: Text(
                        l,
                        style: TextStyle(
                          color: c.accentText,
                          fontSize: 14,
                          decoration: TextDecoration.underline,
                          decorationColor: c.accentText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final n in b.notes)
            Padding(
              padding: const EdgeInsets.only(top: Insets.md),
              child: Text(n, style: TextStyle(color: c.text3, fontSize: 14)),
            ),
        ],
      ],
    );
  }
}

class _Fact {
  const _Fact(this.icon, this.label, this.value, {this.note, this.urgent = false});
  final IconData icon;
  final String label, value;
  final String? note;
  final bool urgent;
}

class _ReferenceImage extends StatelessWidget {
  const _ReferenceImage({required this.src, required this.index, required this.single});

  final String src;
  final int index;
  final bool single;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Open reference image ${index + 1} at full size',
      child: GestureDetector(
        onTap: () => openImageViewer(context, src, title: 'Reference ${index + 1}'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.card),
          child: Stack(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: single ? 420 : 208, minHeight: 120),
                child: CachedNetworkImage(
                  imageUrl: src,
                  width: double.infinity,
                  height: single ? null : 208,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(height: 208, color: c.subtle),
                  errorWidget: (_, _, _) => Container(
                    height: 120,
                    color: c.subtle,
                    alignment: Alignment.center,
                    child: Text(
                      'This image could not be loaded.',
                      style: TextStyle(color: c.text5, fontSize: 13),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.open_in_full_rounded, size: 11, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'View full size',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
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
