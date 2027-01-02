import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Opens pictures full screen: pinch or double-tap to zoom, drag to move
/// around a zoomed picture, swipe sideways for the next one.
/// [onDownload] adds a download button.
void openImageViewer(
  BuildContext context,
  String url, {
  String? title,
  VoidCallback? onDownload,
}) => openImageGallery(context, [url], title: title, onDownload: onDownload);

/// A page after the pictures (e.g. the artwork shown on a wall): its own
/// title in the bar, an optional caption at the bottom, and any content.
typedef ViewerPage = ({String title, String? caption, Widget child});

/// Same as [openImageViewer] for several pictures, starting at [initialIndex].
/// [extras] are swiped to after the pictures.
void openImageGallery(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
  String? title,
  VoidCallback? onDownload,
  List<ViewerPage> extras = const [],
}) {
  final count = urls.length + extras.length;
  if (count == 0) return;
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ImageGalleryViewer(
        urls: urls,
        extras: extras,
        initialIndex: initialIndex.clamp(0, count - 1),
        title: title,
        onDownload: onDownload,
      ),
    ),
  );
}

class ImageGalleryViewer extends StatefulWidget {
  const ImageGalleryViewer({
    super.key,
    required this.urls,
    this.extras = const [],
    this.initialIndex = 0,
    this.title,
    this.onDownload,
  });

  final List<String> urls;
  final List<ViewerPage> extras;
  final int initialIndex;
  final String? title;
  final VoidCallback? onDownload;

  @override
  State<ImageGalleryViewer> createState() => _ImageGalleryViewerState();
}

class _ImageGalleryViewerState extends State<ImageGalleryViewer> {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  // While a picture is zoomed in, dragging moves the picture instead of changing page
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.urls.length + widget.extras.length;
    final many = count > 1;
    final extra = _index >= widget.urls.length ? widget.extras[_index - widget.urls.length] : null;
    final heading = extra?.title ?? widget.title;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        title: Text(
          [?heading, if (many) '${_index + 1} / $count'].join('  ·  '),
          style: const TextStyle(fontSize: 14),
        ),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (widget.onDownload != null)
            IconButton(tooltip: 'Download', icon: const Icon(Icons.download_rounded), onPressed: widget.onDownload),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            key: const Key('image-viewer'),
            controller: _pages,
            physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
            itemCount: count,
            onPageChanged: (i) => setState(() {
              _index = i;
              _zoomed = false;
            }),
            itemBuilder: (_, i) => _Zoomable(
              onZoomChanged: (z) {
                if (z != _zoomed) setState(() => _zoomed = z);
              },
              child: i < widget.urls.length ? _NetworkPicture(widget.urls[i]) : widget.extras[i - widget.urls.length].child,
            ),
          ),
          if (extra?.caption != null)
            Positioned(
              left: Insets.lg,
              right: Insets.lg,
              bottom: MediaQuery.paddingOf(context).bottom + Insets.lg,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(extra!.caption!, style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Zoomable extends StatefulWidget {
  const _Zoomable({required this.child, required this.onZoomChanged});

  final Widget child;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<_Zoomable> with SingleTickerProviderStateMixin {
  static const _doubleTapScale = 2.5;

  final _transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => _transform.value = _tween!.evaluate(_curve));
  late final Animation<double> _curve = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
  Matrix4Tween? _tween;
  Offset _tapAt = Offset.zero;

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _anim.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _animateTo(Matrix4 end) {
    _tween = Matrix4Tween(begin: _transform.value, end: end);
    _anim.forward(from: 0);
    widget.onZoomChanged(end.getMaxScaleOnAxis() > 1.01);
  }

  // Double tap zooms in on the tapped spot, or back out
  void _onDoubleTap() {
    if (_isZoomed) {
      _animateTo(Matrix4.identity());
      return;
    }
    const s = _doubleTapScale;
    _animateTo(
      Matrix4.diagonal3Values(s, s, 1)..setTranslationRaw(-_tapAt.dx * (s - 1), -_tapAt.dy * (s - 1), 0),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTapDown: (d) => _tapAt = d.localPosition,
    onDoubleTap: _onDoubleTap,
    child: InteractiveViewer(
      transformationController: _transform,
      maxScale: 5,
      onInteractionStart: (_) => _anim.stop(),
      onInteractionEnd: (_) => widget.onZoomChanged(_isZoomed),
      child: SizedBox.expand(child: widget.child),
    ),
  );
}

class _NetworkPicture extends StatelessWidget {
  const _NetworkPicture(this.url);

  final String url;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(child: CircularProgressIndicator(color: Colors.white54)),
            errorWidget: (_, _, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(Insets.xl),
                child: Text(
                  'This image could not be loaded.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.text4),
                ),
              ),
            ),
          );
  }
}
