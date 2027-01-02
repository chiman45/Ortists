import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../wall_preview.dart';

/// The top of a post: its pictures and then the artwork hung in each room,
/// in one square slider so both show at first glance. Tapping a slide calls
/// [onOpen] with its index (pictures first, then rooms) for the full screen viewer.
class PostSlides extends StatefulWidget {
  const PostSlides({
    super.key,
    required this.images,
    required this.rooms,
    required this.onOpen,
    this.dimensions,
    this.radius = 0,
  });

  final List<String> images;
  final List<Room> rooms;
  final String? dimensions;

  /// Corner radius of the square (the dots below are not clipped).
  final double radius;
  final ValueChanged<int> onOpen;

  @override
  State<PostSlides> createState() => _PostSlidesState();
}

class _PostSlidesState extends State<PostSlides> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final images = widget.images;
    // Rooms need a picture of the artwork to hang
    final rooms = images.isEmpty ? const <Room>[] : widget.rooms;
    final count = images.length + rooms.length;
    if (count == 0) {
      return AspectRatio(
        aspectRatio: 1,
        child: ColoredBox(color: c.subtle, child: Icon(Icons.image_not_supported_outlined, color: c.text6)),
      );
    }
    final onRoom = _index >= images.length;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: AspectRatio(
          aspectRatio: 1,
          child: ColoredBox(
            color: c.raised,
            child: Stack(
              children: [
                PageView.builder(
                  key: const Key('post-slides'),
                  controller: _pages,
                  itemCount: count,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) {
                    final isPicture = i < images.length;
                    final room = isPicture ? null : rooms[i - images.length];
                    return Semantics(
                      button: true,
                      label: isPicture
                          ? 'Picture ${i + 1} of ${images.length}, open full screen'
                          : 'The artwork on the wall in the ${room!.label.toLowerCase()}, open full screen',
                      child: GestureDetector(
                        key: Key(isPicture ? 'post-image-$i' : 'post-room-${i - images.length}'),
                        behavior: HitTestBehavior.opaque, // the empty band around a picture opens it too
                        onTap: () => widget.onOpen(i),
                        child: isPicture
                            ? _Picture(url: images[i])
                            : Center(
                                child: WallPreview(room: room!, artUrl: images.first, dimensions: widget.dimensions),
                              ),
                      ),
                    );
                  },
                ),
                if (count > 1)
                  Positioned(
                    top: Insets.md,
                    right: Insets.md,
                    child: _Pill(key: const Key('slide-counter'), text: '${_index + 1} / $count'),
                  ),
                // Says what a room slide is, and whether the size is real
                if (onRoom)
                  Positioned(
                    left: Insets.md,
                    right: Insets.md,
                    bottom: Insets.md,
                    child: Center(
                      child: _Pill(
                        icon: Icons.chair_outlined,
                        text: '${rooms[_index - images.length].label} · ${wallCaption(widget.dimensions)}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ),
        ),
        if (count > 1)
          Padding(
            padding: const EdgeInsets.only(top: Insets.md),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index ? c.text1 : c.text6,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One picture, whole (never cropped), on the slide's background.
class _Picture extends StatelessWidget {
  const _Picture({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (url.isEmpty) return Icon(Icons.image_not_supported_outlined, color: c.text6);
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => const Shimmer(child: Bone(width: double.infinity, height: double.infinity, radius: 0)),
      errorWidget: (_, _, _) => Icon(Icons.broken_image_outlined, color: c.text6),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xB3161513), borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: const Color(0xFFEFE9DE)), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFEFE9DE), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
