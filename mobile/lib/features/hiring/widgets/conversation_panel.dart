import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/hiring.dart';
import '../hiring_format.dart';
import 'hiring_common.dart';
import '../../../core/theme/ort_icons.dart';

/// The chat of one commission: bubbles grouped by day, the text box, and the
/// attach button. It only draws and reports taps — loading, polling and
/// sending live in `ProjectScreen`.
class ConversationPanel extends StatefulWidget {
  const ConversationPanel({
    super.key,
    required this.messages,
    required this.myId,
    required this.isArtist,
    required this.canChat,
    this.status = 'pending',
    required this.loading,
    required this.error,
    required this.sendingFile,
    required this.onRetry,
    required this.onSend,
    required this.onAttach,
    required this.fileUrl,
    required this.onOpenFile,
  });

  final List<ChatMessage> messages;
  final String myId;
  final bool isArtist;

  /// Messaging opens once the artist has accepted the request.
  final bool canChat;

  /// The project status, so a closed chat says why it is closed.
  final String status;
  final bool loading;
  final String? error;
  final bool sendingFile;
  final VoidCallback onRetry;

  /// Sends a text. Returns false when it failed (the text is put back in the box).
  final Future<bool> Function(String text) onSend;
  final VoidCallback onAttach;

  /// A link to a file message (signed when the file is private).
  final Future<String> Function(ChatMessage message) fileUrl;
  final void Function(ChatMessage message, {required bool download}) onOpenFile;

  @override
  State<ConversationPanel> createState() => _ConversationPanelState();
}

class _ConversationPanelState extends State<ConversationPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0); // newest is at offset 0 (the list is reversed)
    final ok = await widget.onSend(text);
    if (!ok && mounted && _input.text.isEmpty) setState(() => _input.text = text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lockedText = lockedChatText(widget.status, isArtist: widget.isArtist);

    return Column(
      children: [
        Expanded(child: _list(c)),
        if (widget.sendingFile)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.sm),
            child: Row(
              children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: Insets.sm),
                Text('Sending file…', style: TextStyle(color: c.text4, fontSize: 12)),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(Insets.md, Insets.md, Insets.md, Insets.md),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.border)),
          ),
          child: SafeArea(
            top: false,
            child: widget.canChat
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: 'Attach a photo or video',
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          icon: Icon(Icons.add_rounded, color: c.text4),
                          onPressed: widget.sendingFile ? null : widget.onAttach,
                        ),
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'Message',
                              filled: false,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 12),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send message',
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          icon: OrtIcon(
                            OrtGlyph.send,
                            size: 20,
                            color: _input.text.trim().isEmpty ? c.text6 : c.text1,
                          ),
                          onPressed: _input.text.trim().isEmpty ? null : _send,
                        ),
                      ],
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
                    decoration: BoxDecoration(
                      color: HiringTints.amber.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: HiringTints.amber.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 14, color: HiringTints.amberText),
                        const SizedBox(width: Insets.sm),
                        Flexible(
                          child: Text(
                            lockedText,
                            style: const TextStyle(color: HiringTints.amberText, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _list(OrtistsColors c) {
    final messages = widget.messages;
    if (messages.isEmpty) {
      if (widget.loading) return const ChatSkeleton();
      if (widget.error != null) {
        return StateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load the conversation',
          body: widget.error,
          actionLabel: 'Try again',
          onAction: widget.onRetry,
        );
      }
      return StateMessage(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'No messages yet',
        body: widget.canChat ? 'Start the conversation about your project' : lockedChatText(widget.status, isArtist: widget.isArtist),
      );
    }

    // Oldest → newest with a separator before each new day, then drawn bottom-up
    final items = <Object>[];
    DateTime? day;
    for (final m in messages) {
      final d = DateUtils.dateOnly(m.createdAt);
      if (d != day) {
        day = d;
        items.add(d);
      }
      items.add(m);
    }
    // The last message of mine the other person has seen
    final lastSeen = messages.lastWhere(
      (m) => m.senderId == widget.myId && m.read,
      orElse: () => messages.first,
    );
    final lastSeenId = lastSeen.senderId == widget.myId && lastSeen.read ? lastSeen.id : null;

    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.lg),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final item = items[items.length - 1 - i];
        if (item is DateTime) return _DaySeparator(item);
        final m = item as ChatMessage;
        return _MessageRow(
          key: ValueKey(m.id),
          message: m,
          isMe: m.senderId == widget.myId,
          seen: m.id == lastSeenId,
          fileUrl: widget.fileUrl,
          onOpenFile: widget.onOpenFile,
        );
      },
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator(this.day);
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = DateUtils.dateOnly(DateTime.now());
    final label = day == today
        ? 'Today'
        : day == today.subtract(const Duration(days: 1))
        ? 'Yesterday'
        : day.year == today.year
        ? dayMonth(day)
        : shortDate(day);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.md),
      child: Row(
        children: [
          Expanded(child: Divider(height: 1, color: c.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.md),
            child: Text(
              label,
              style: TextStyle(color: c.text5, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Divider(height: 1, color: c.border)),
        ],
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    super.key,
    required this.message,
    required this.isMe,
    required this.seen,
    required this.fileUrl,
    required this.onOpenFile,
  });

  final ChatMessage message;
  final bool isMe;
  final bool seen;
  final Future<String> Function(ChatMessage message) fileUrl;
  final void Function(ChatMessage message, {required bool download}) onOpenFile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = message;
    final file = m.file;
    final name = m.senderName ?? 'Artist';

    final Widget body;
    if (file != null) {
      body = _FileBubble(message: m, file: file, isMe: isMe, fileUrl: fileUrl, onOpenFile: onOpenFile);
    } else {
      body = Container(
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: 10),
        decoration: BoxDecoration(
          // Like the website: your messages a shade lighter, both neutral
          color: isMe ? c.muted : c.card,
          border: Border.all(color: isMe ? c.borderCard : c.border),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
        ),
        child: SelectableText(
          m.text ?? '',
          style: TextStyle(color: isMe ? c.text1 : c.text2, fontSize: 14, height: 1.45),
        ),
      );
    }

    final column = Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              if (!isMe)
                TextSpan(
                  text: '$name  ',
                  style: TextStyle(color: c.accentText, fontWeight: FontWeight.w600),
                ),
              TextSpan(text: m.pending ? 'Sending…' : clock(m.createdAt)),
            ],
          ),
          style: TextStyle(color: c.text5, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Opacity(opacity: m.pending ? 0.6 : 1, child: body),
        if (seen)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Seen',
              style: TextStyle(color: c.text5, fontSize: 10, fontWeight: FontWeight.w500),
            ),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        textDirection: isMe ? TextDirection.rtl : TextDirection.ltr,
        children: [
          Face(url: m.senderAvatar, name: isMe ? 'You' : name, size: 32),
          const SizedBox(width: Insets.sm),
          Flexible(
            child: Directionality(textDirection: Directionality.of(context), child: column),
          ),
          const SizedBox(width: 40), // bubbles never span the full width
        ],
      ),
    );
  }
}

class _FileBubble extends StatefulWidget {
  const _FileBubble({
    required this.message,
    required this.file,
    required this.isMe,
    required this.fileUrl,
    required this.onOpenFile,
  });

  final ChatMessage message;
  final ChatFile file;
  final bool isMe;
  final Future<String> Function(ChatMessage message) fileUrl;
  final void Function(ChatMessage message, {required bool download}) onOpenFile;

  @override
  State<_FileBubble> createState() => _FileBubbleState();
}

class _FileBubbleState extends State<_FileBubble> {
  late Future<String> _url = widget.fileUrl(widget.message);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = widget.file;
    final isMe = widget.isMe;

    if (f.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 220,
          height: 180,
          child: FutureBuilder<String>(
            future: _url,
            builder: (_, snap) {
              if (snap.hasError) {
                return Material(
                  color: c.subtle,
                  child: InkWell(
                    onTap: () => setState(() => _url = widget.fileUrl(widget.message)),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Insets.md),
                        child: Text(
                          'Could not load this image.\nTap to try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.text4, fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                );
              }
              final url = snap.data;
              if (url == null) return ColoredBox(color: c.subtle);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    button: true,
                    label: 'Open ${f.name} full screen',
                    child: GestureDetector(
                      onTap: () => widget.onOpenFile(widget.message, download: false),
                      child: CachedNetworkImage(
                        imageUrl: url,
                        // Signed links change every hour; the file itself doesn't
                        cacheKey: f.path ?? url,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => ColoredBox(color: c.subtle),
                        errorWidget: (_, _, _) => ColoredBox(
                          color: c.subtle,
                          child: Icon(Icons.broken_image_outlined, color: c.text5),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IconButton(
                      tooltip: 'Download ${f.name}',
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.download_rounded, size: 16, color: Colors.white),
                      ),
                      onPressed: () => widget.onOpenFile(widget.message, download: true),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    // Videos and documents open outside the app
    final ink = c.text1;
    return Material(
      color: isMe ? c.muted : c.subtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isMe ? c.borderCard : c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onOpenFile(widget.message, download: true),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, maxWidth: 240),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  f.isVideo ? Icons.videocam_outlined : Icons.insert_drive_file_outlined,
                  size: 18,
                  color: c.text1,
                ),
                const SizedBox(width: Insets.sm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        fileSize(f.size),
                        style: TextStyle(color: isMe ? c.text3 : c.text5, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Insets.sm),
                Icon(Icons.download_rounded, size: 16, color: isMe ? c.text1 : c.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Why the chat of a project with [status] is closed. Messages sent while it
/// was open stay visible after it is completed or declined.
String lockedChatText(String status, {required bool isArtist}) => switch (status) {
  'completed' => 'This project is completed, so messaging is closed',
  'declined' => isArtist ? 'You declined this request, so messaging is closed' : 'The artist declined this request',
  _ => isArtist ? 'Accept this request to start messaging' : 'Messaging is available once the artist accepts your request',
};
