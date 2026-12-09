import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';

/// Status tints (the website's amber / soft red), used for pills and warnings.
abstract final class HiringTints {
  static const amber = Color(0xFFF59E0B);
  static const amberText = Color(0xFFFCD34D);
  static const softRed = Color(0xFFF87171);
  static const badge = Color(0xFFF43F5E);
}

/// The message to show for a failed call.
String errorText(Object e, [String fallback = 'Something went wrong. Please try again.']) =>
    e is ApiException ? e.message : fallback;

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Opens a link outside the app (browser, or the system's viewer / downloader for files).
Future<void> openExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  var ok = false;
  if (uri != null) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      ok = false;
    }
  }
  if (!ok && context.mounted) showSnack(context, 'Could not open this link.');
}

/// Profile picture, or the person's initial when they have none (never a stock face).
class Face extends StatelessWidget {
  const Face({super.key, required this.url, required this.name, this.size = 40});

  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final trimmed = name.trim();
    final initial = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.18), shape: BoxShape.circle),
      child: Text(
        trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
        style: TextStyle(color: c.accentText, fontWeight: FontWeight.w700, fontSize: size * 0.4),
      ),
    );
    final src = url;
    if (src == null || src.isEmpty) return ExcludeSemantics(child: initial);
    return ExcludeSemantics(
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: src,
          width: size,
          height: size,
          fit: BoxFit.cover,
          placeholder: (_, _) => initial,
          errorWidget: (_, _, _) => initial,
        ),
      ),
    );
  }
}

/// A small rounded label ("Accepted", "Awaiting your reply"…).
class TintPill extends StatelessWidget {
  const TintPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(Radii.pill),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

/// Label + colour for a hire request status, from the viewer's side.
({String label, Color color}) statusPill(BuildContext context, String status, {required bool isArtist}) {
  final c = context.colors;
  return switch (status) {
    'pending' => (
      label: isArtist ? 'Awaiting your reply' : 'Awaiting the artist',
      color: HiringTints.amberText,
    ),
    'accepted' => (label: 'Accepted', color: c.success),
    'completed' => (label: 'Completed', color: c.success),
    'declined' => (label: 'Declined', color: HiringTints.softRed),
    _ => (label: status, color: c.text3),
  };
}

/// Small uppercase caption above a block ("IN THE CLIENT'S WORDS").
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: color ?? context.colors.text4,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.8,
    ),
  );
}

/// Section heading with a hairline under it and an optional count.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.only(bottom: Insets.md),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          if (count != null) ...[
            const SizedBox(width: 10),
            Text(
              '$count',
              style: TextStyle(color: c.text5, fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ],
        ],
      ),
    );
  }
}

/// Centered icon + title + text, for empty and error states.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: c.subtle, borderRadius: BorderRadius.circular(Radii.card)),
              child: Icon(icon, color: c.text5, size: 24),
            ),
            const SizedBox(height: Insets.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text2, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (body != null) ...[
              const SizedBox(height: Insets.xs),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text5, fontSize: 13, height: 1.4),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Insets.lg),
              PrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows a picture full screen (pinch to zoom). [onDownload] adds a download button.
void openImageViewer(BuildContext context, String url, {String? title, VoidCallback? onDownload}) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _ImageViewer(url: url, title: title, onDownload: onDownload),
    ),
  );
}

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.url, this.title, this.onDownload});

  final String url;
  final String? title;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: title == null ? null : Text(title!, style: const TextStyle(fontSize: 14)),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (onDownload != null)
            IconButton(tooltip: 'Download', icon: const Icon(Icons.download_rounded), onPressed: onDownload),
        ],
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
            errorWidget: (_, _, _) => Padding(
              padding: const EdgeInsets.all(Insets.xl),
              child: Text(
                'This image could not be loaded.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
