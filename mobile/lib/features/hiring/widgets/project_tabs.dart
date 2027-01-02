import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/hiring.dart';
import '../brief.dart';
import '../hiring_format.dart';
import 'hiring_common.dart';

typedef OpenFile = void Function(ChatMessage message, {required bool download});

/// Tint for a file's badge, by kind (status tints, as on the website).
Color _fileTint(ChatFile f) {
  if (f.isImage) return const Color(0xFF14B8A6);
  return switch (f.extension.toLowerCase()) {
    'pdf' => const Color(0xFFEF4444),
    'psd' || 'ai' => const Color(0xFF3B82F6),
    'zip' || 'rar' => const Color(0xFFF59E0B),
    _ => const Color(0xFF9CA3AF), // neutral, was purple
  };
}

/// One file as a hairline row: kind badge, name, a line of detail, download.
class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.message,
    required this.file,
    required this.detail,
    required this.onOpenFile,
  });

  final ChatMessage message;
  final ChatFile file;
  final String detail;
  final OpenFile onOpenFile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = _fileTint(file);
    final ext = file.extension;
    return InkWell(
      onTap: () => onOpenFile(message, download: !file.isImage),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                ext.length > 4 ? ext.substring(0, 4) : ext,
                style: TextStyle(color: tint, fontSize: 10, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: Insets.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(detail, style: TextStyle(color: c.text5, fontSize: 12)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Download ${file.name}',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(Icons.download_rounded, size: 20, color: c.text2),
              onPressed: () => onOpenFile(message, download: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deliverables: what the client asked for, the files the artist has actually
/// sent, and the dates things really happened. Nothing here is made up.
class DeliverablesTab extends StatelessWidget {
  const DeliverablesTab({
    super.key,
    required this.project,
    required this.messages,
    required this.isArtist,
    required this.onOpenChat,
    required this.onOpenFile,
  });

  final HireRequest project;
  final List<ChatMessage> messages;
  final bool isArtist;
  final VoidCallback onOpenChat;
  final OpenFile onOpenFile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = project;
    final brief = parseBrief(p.projectDescription);
    final asked = splitDeliverables(brief.deliverables);
    final canvas = brief.canvas == null ? null : splitCanvas(brief.canvas!);
    final deadline = (p.deadline ?? '').isEmpty ? null : p.deadline;
    final deadlineDate = parseDeadline(deadline);
    final daysLeft = daysUntil(deadline);
    final done = p.isCompleted, declined = p.isDeclined;

    // Files the artist has sent in the conversation are the delivered work
    final sent = [
      for (final m in messages)
        if (p.artistClerkId != null && m.senderId == p.artistClerkId && m.file != null) (m, m.file!),
    ];

    final events = <({String label, DateTime? at, String? note})>[
      (label: 'Request sent', at: p.createdAt, note: null),
      if (declined)
        (label: 'Request declined', at: p.updatedAt, note: null)
      else ...[
        (
          label: 'Request accepted',
          at: p.acceptedAt ?? (p.isPending ? null : p.updatedAt),
          note: "Waiting for ${isArtist ? 'your' : "the artist's"} reply",
        ),
        (label: 'First file delivered', at: sent.firstOrNull?.$1.createdAt, note: 'No files sent yet'),
        (
          label: 'Project completed',
          at: done ? (p.completedAt ?? p.updatedAt) : null,
          note: 'Not completed yet',
        ),
      ],
    ];

    final specs = <({String label, String value, String? note, bool urgent})>[
      if (canvas != null) (label: 'Canvas size', value: canvas.size, note: null, urgent: false),
      if (canvas?.frame != null) (label: 'Framing', value: canvas!.frame!, note: null, urgent: false),
      if (deadline != null)
        (
          label: 'Deadline',
          value: deadlineDate == null ? deadline : shortDate(deadlineDate),
          note: daysLeft == null || done
              ? null
              : daysLeft < 0
              ? 'Date has passed'
              : daysLeft == 0
              ? 'Due today'
              : '${plural(daysLeft, 'day')} left',
          urgent: daysLeft != null && daysLeft <= 3 && !done,
        ),
    ];

    final hairline = Border(bottom: BorderSide(color: c.border));

    return ListView(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.xxl),
      children: [
        // What the client asked for
        Eyebrow('From the request', color: c.accentText),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.only(bottom: Insets.lg),
          decoration: BoxDecoration(border: hairline),
          child: Text(
            isArtist ? 'What the client asked for' : 'What you asked for',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.2),
          ),
        ),
        if (asked.isNotEmpty)
          for (final (i, item) in asked.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: Insets.lg),
              decoration: BoxDecoration(border: hairline),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 32,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '${i + 1}'.padLeft(2, '0'),
                        style: TextStyle(
                          color: c.text6,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(item, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            )
        else
          Container(
            padding: const EdgeInsets.symmetric(vertical: Insets.lg),
            decoration: BoxDecoration(border: hairline),
            child: Text(
              '${isArtist ? 'The client' : 'You'} did not list specific deliverables. The Brief tab has the full description.',
              style: TextStyle(color: c.text4, fontSize: 14, height: 1.4),
            ),
          ),
        for (final s in specs)
          Padding(
            padding: const EdgeInsets.only(top: Insets.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.label, style: TextStyle(color: c.text5, fontSize: 12)),
                const SizedBox(height: 4),
                Text(s.value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                if (s.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      s.note!,
                      style: TextStyle(
                        color: s.urgent ? HiringTints.softRed : c.text5,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 40),

        // What has actually been delivered
        SectionTitle('Files delivered', count: sent.length),
        if (sent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Insets.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  declined
                      ? 'This request was declined, so nothing was delivered.'
                      : p.isPending
                      ? 'Work starts once the request is accepted.'
                      : isArtist
                      ? 'You have not sent any files yet. Send your work in the conversation and it will be listed here.'
                      : '${p.artistName} has not sent any files yet. They will appear here as soon as they do.',
                  style: TextStyle(color: c.text4, fontSize: 14, height: 1.4),
                ),
                if (isArtist && p.isAccepted) ...[
                  const SizedBox(height: Insets.lg),
                  PrimaryButton(label: 'Send a file', icon: Icons.upload_rounded, onPressed: onOpenChat),
                ],
              ],
            ),
          )
        else
          for (final (m, f) in sent)
            _FileTile(
              message: m,
              file: f,
              detail:
                  '${fileSize(f.size)} · sent by ${isArtist ? 'you' : p.artistName} on ${shortDate(m.createdAt)}',
              onOpenFile: onOpenFile,
            ),
        const SizedBox(height: 40),

        // What has happened, with real dates
        const SectionTitle('Timeline'),
        const SizedBox(height: 20),
        for (final (i, e) in events.indexed)
          _TimelineStep(
            label: e.label,
            detail: e.at == null ? (e.note ?? '') : shortDate(e.at!),
            happened: e.at != null,
            bad: e.label == 'Request declined',
            last: i == events.length - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.label,
    required this.detail,
    required this.happened,
    required this.bad,
    required this.last,
  });

  final String label, detail;
  final bool happened, bad, last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = bad ? c.danger : c.success;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: happened ? tint.withValues(alpha: 0.16) : null,
                  shape: BoxShape.circle,
                  border: happened ? null : Border.all(color: c.muted, width: 1.5),
                ),
                child: happened
                    ? Icon(bad ? Icons.close_rounded : Icons.check_rounded, size: 14, color: tint)
                    : null,
              ),
              if (!last)
                Expanded(
                  child: Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 4), color: c.muted),
                ),
            ],
          ),
          const SizedBox(width: Insets.lg),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: !happened
                          ? c.text5
                          : bad
                          ? HiringTints.softRed
                          : c.text1,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(detail, style: TextStyle(color: c.text5, fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// References: what the client attached to the request (images and links)
/// plus every link shared later in the conversation.
class ReferencesTab extends StatelessWidget {
  const ReferencesTab({super.key, required this.description, required this.messages});

  final String? description;
  final List<ChatMessage> messages;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final brief = parseBrief(description);
    final fromChat = extractUrls([
      for (final m in messages)
        if (m.text != null && !ChatFile.isFileText(m.text)) m.text!,
    ]);
    final briefLinks = brief.links.toSet();
    final links = <String>{...brief.links, ...fromChat}.toList();

    if (brief.images.isEmpty && links.isEmpty && brief.notes.isEmpty) {
      return const StateMessage(
        icon: Icons.link_rounded,
        title: 'No references yet',
        body: 'Images attached to the request and links shared in the conversation appear here',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.xxl),
      children: [
        // Images the client attached when sending the request
        for (final (i, src) in brief.images.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.lg),
            child: Semantics(
              button: true,
              label: 'Open reference image ${i + 1} at full size',
              child: GestureDetector(
                onTap: () => openImageViewer(context, src, title: 'Reference image ${i + 1}'),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CachedNetworkImage(
                        imageUrl: src,
                        height: 208,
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
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Reference image${brief.images.length > 1 ? ' ${i + 1}' : ''}',
                                style: TextStyle(color: c.text2, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TintPill(label: 'From the brief', color: c.accentText),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (links.isNotEmpty) ...[
          SectionTitle('Links', count: links.length),
          for (final url in links)
            InkWell(
              onTap: () => openExternal(context, url),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: Insets.md),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.link_rounded, size: 18, color: c.accentText),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Uri.tryParse(url)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text5, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Insets.sm),
                    Text(
                      briefLinks.contains(url) ? 'From the brief' : 'From the chat',
                      style: TextStyle(color: c.text5, fontSize: 11),
                    ),
                    const SizedBox(width: Insets.sm),
                    Icon(Icons.open_in_new_rounded, size: 14, color: c.text5),
                  ],
                ),
              ),
            ),
        ],
        for (final n in brief.notes)
          Padding(
            padding: const EdgeInsets.only(top: Insets.lg),
            child: Text(n, style: TextStyle(color: c.text3, fontSize: 14, height: 1.4)),
          ),
      ],
    );
  }
}

/// Files: everything either person has sent in the conversation.
class FilesTab extends StatelessWidget {
  const FilesTab({super.key, required this.messages, required this.myId, required this.onOpenFile});

  final List<ChatMessage> messages;
  final String myId;
  final OpenFile onOpenFile;

  @override
  Widget build(BuildContext context) {
    final files = [
      for (final m in messages)
        if (m.file != null && !m.pending) (m, m.file!),
    ];
    if (files.isEmpty) {
      return const StateMessage(
        icon: Icons.attach_file_rounded,
        title: 'No files yet',
        body: 'Files sent in the conversation appear here.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.xxl),
      children: [
        SectionTitle('Files', count: files.length),
        for (final (m, f) in files)
          _FileTile(
            message: m,
            file: f,
            detail:
                '${fileSize(f.size)} · ${m.senderId == myId ? 'you' : (m.senderName ?? 'them')} · ${shortDate(m.createdAt)}',
            onOpenFile: onOpenFile,
          ),
      ],
    );
  }
}
