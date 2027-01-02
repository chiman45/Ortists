import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/hiring.dart';
import '../brief.dart';
import '../hiring_format.dart';
import '../providers/hiring_providers.dart';
import 'hire_brief.dart';
import 'hiring_common.dart';
import '../../../core/theme/ort_icons.dart';

/// One commission, seen from the signed-in user's side.
class _Row {
  _Row(this.request, {required this.iHired}) : brief = parseBrief(request.projectDescription);

  final HireRequest request;

  /// true = I hired the artist; false = I was hired.
  final bool iHired;
  final ParsedBrief brief;

  String get id => request.id;
  String get other => iHired ? request.artistName : (request.clientName ?? 'a client');
  String? get avatar => iHired ? request.artistAvatar : request.clientAvatar;
  String? get summary => brief.text.firstOrNull;
  String? get thumb => brief.images.firstOrNull;

  /// The stored amount is the client's price, so only the client sees it.
  num? get budget => iHired && (request.budget ?? 0) > 0 ? request.budget : null;
  DateTime get updatedAt => request.updatedAt ?? (iHired ? null : request.acceptedAt) ?? request.createdAt;
}

({String text, bool urgent})? _deadlineText(String? deadline) {
  if (deadline == null || deadline.isEmpty) return null;
  final date = parseDeadline(deadline);
  final d = daysUntil(deadline);
  if (date == null || d == null) return (text: 'Due $deadline', urgent: false);
  if (d < 0) return (text: 'Was due ${shortDate(date)}', urgent: true);
  if (d == 0) return (text: 'Due today', urgent: true);
  return (text: 'Due ${shortDate(date)} · ${plural(d, 'day')} left', urgent: d <= 3);
}

/// The "My Projects" tab: the Commissions page (website `MyProjectsView`).
/// Shows only what is really stored for each commission.
class MyProjectsView extends ConsumerStatefulWidget {
  const MyProjectsView({super.key, required this.onBrowseArtists});

  final VoidCallback onBrowseArtists;

  @override
  ConsumerState<MyProjectsView> createState() => _MyProjectsViewState();
}

class _MyProjectsViewState extends ConsumerState<MyProjectsView> {
  bool _pastOpen = false;

  /// The request being accepted or declined right now.
  String? _deciding;

  void _open(String id) => context.push('/hiring/projects/$id');

  Future<void> _reload() async {
    try {
      await ref.read(commissionsProvider.notifier).reload();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  Future<void> _decide(HireRequest r, {required bool accept}) async {
    if (_deciding != null) return;
    if (!accept) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1C1C1C),
          title: const Text('Decline this request?'),
          content: Text('${r.clientName ?? 'The client'} will be told you declined. This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Decline', style: TextStyle(color: HiringTints.softRed)),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _deciding = r.id);
    try {
      await ref.read(commissionsProvider.notifier).decide(r.id, accept: accept);
      if (mounted) {
        showSnack(
          context,
          accept ? 'Request accepted. You can now message the client.' : 'Request declined.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _deciding = null);
    }
  }

  Future<void> _delete(_Row row) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1C),
        title: const Text('Delete Project?'),
        content: const Text('This action cannot be undone. The request will be permanently removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ref.read(commissionsProvider.notifier).delete(row.id);
      if (mounted) showSnack(context, 'Request deleted.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final async = ref.watch(commissionsProvider);

    final data = async.value;
    if (data == null) {
      if (async.hasError) {
        return StateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your commissions',
          body: errorText(async.error!),
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(commissionsProvider),
        );
      }
      return const ListSkeleton(count: 5);
    }

    final rows = [
      for (final r in data.sent) _Row(r, iHired: true),
      for (final r in data.received) _Row(r, iHired: false),
    ];

    if (rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: LayoutBuilder(
          builder: (_, box) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: box.maxHeight,
              child: StateMessage(
                icon: Icons.work_outline_rounded,
                title: 'No projects yet',
                body: 'Hire an artist to start your first commission. Your projects will appear here.',
                actionLabel: 'Browse Artists',
                onAction: widget.onBrowseArtists,
              ),
            ),
          ),
        ),
      );
    }

    int byNewest(_Row a, _Row b) => b.updatedAt.compareTo(a.updatedAt);
    final needReply = data.received.where((r) => r.isPending).toList();
    final active = rows.where((r) => r.request.isAccepted).toList()..sort(byNewest);
    final waiting = rows.where((r) => r.request.isPending && r.iHired).toList()..sort(byNewest);
    final past = rows.where((r) => r.request.isCompleted || r.request.isDeclined).toList()..sort(byNewest);

    // The dated commission in progress that is due soonest
    ({_Row row, int days})? nextDue;
    for (final r in active) {
      final d = daysUntil(r.request.deadline);
      if (d != null && d >= 0 && (nextDue == null || d < nextDue.days)) nextDue = (row: r, days: d);
    }

    final facts = [
      (
        label: 'Need your reply',
        value: '${needReply.length}',
        note: needReply.isEmpty ? 'Nothing waiting' : 'Read the brief, then accept or decline',
      ),
      (
        label: 'In progress',
        value: '${active.length}',
        note: waiting.isEmpty ? 'Accepted and under way' : '${waiting.length} more waiting for an artist',
      ),
      (
        label: 'Next deadline',
        value: nextDue == null ? 'None' : (nextDue.days == 0 ? 'Today' : plural(nextDue.days, 'day')),
        note: nextDue == null
            ? 'No dated work in progress'
            : '${shortDate(parseDeadline(nextDue.row.request.deadline)!)} · ${nextDue.row.other}',
      ),
    ];

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.xxl),
        children: [
          // Heading
          Eyebrow('Your work', color: c.accentText),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Commissions',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.6),
                ),
              ),
              PrimaryButton(
                label: 'New commission',
                icon: Icons.add_rounded,
                onPressed: widget.onBrowseArtists,
              ),
            ],
          ),
          const SizedBox(height: Insets.xl),

          // Three real numbers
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
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: Insets.lg),
                    decoration: BoxDecoration(
                      border: i == 0 ? null : Border(top: BorderSide(color: c.border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.label,
                                style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                f.note,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: c.text5, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Insets.md),
                        Text(f.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 40),

          // Requests waiting for my answer (artist)
          if (needReply.isNotEmpty) ...[
            SectionTitle('Needs your reply', count: needReply.length),
            for (final r in needReply)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: _ReplyCard(
                  request: r,
                  busy: _deciding != null,
                  saving: _deciding == r.id,
                  onOpen: () => _open(r.id),
                  onAccept: () => _decide(r, accept: true),
                  onDecline: () => _decide(r, accept: false),
                ),
              ),
            const SizedBox(height: 48),
          ],

          // Accepted and under way: both the artists I hired and the clients who hired me
          if (active.isNotEmpty) ...[
            SectionTitle('In progress', count: active.length),
            for (final row in active) _CommissionTile(row: row, onOpen: () => _open(row.id)),
            const SizedBox(height: 48),
          ],

          // Sent by me, not answered yet
          if (waiting.isNotEmpty) ...[
            SectionTitle('Waiting for the artist', count: waiting.length),
            for (final row in waiting)
              _CommissionTile(row: row, onOpen: () => _open(row.id), onDelete: () => _delete(row)),
            const SizedBox(height: 48),
          ],

          if (needReply.isEmpty && active.isEmpty && waiting.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 48),
              child: Text(
                'Nothing is open right now. Your finished and declined commissions are below.',
                style: TextStyle(color: c.text4, fontSize: 14),
              ),
            ),

          // Completed and declined
          if (past.isNotEmpty) ...[
            Semantics(
              button: true,
              expanded: _pastOpen,
              child: InkWell(
                onTap: () => setState(() => _pastOpen = !_pastOpen),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: _pastOpen ? 0.25 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.chevron_right_rounded, size: 18, color: c.text3),
                      ),
                      const SizedBox(width: Insets.sm),
                      Text(
                        'Completed and declined',
                        style: TextStyle(color: c.text3, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: Insets.sm),
                      Text(
                        '${past.length}',
                        style: TextStyle(color: c.text5, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_pastOpen) ...[
              Divider(height: 1, color: c.border),
              for (final row in past)
                _CommissionTile(
                  row: row,
                  onOpen: () => _open(row.id),
                  onDelete: row.iHired ? () => _delete(row) : null,
                ),
            ],
          ],
        ],
      ),
    );
  }
}

/// A pending request to me, with everything the client sent and the two answers.
class _ReplyCard extends StatelessWidget {
  const _ReplyCard({
    required this.request,
    required this.busy,
    required this.saving,
    required this.onOpen,
    required this.onAccept,
    required this.onDecline,
  });

  final HireRequest request;
  final bool busy, saving;
  final VoidCallback onOpen, onAccept, onDecline;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hairline = BorderSide(color: c.border);
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(Insets.lg),
            decoration: BoxDecoration(border: Border(bottom: hairline)),
            child: Row(
              children: [
                Face(url: request.clientAvatar, name: request.clientName ?? 'Client'),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.clientName ?? 'A client',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Sent ${shortDate(request.createdAt)}',
                        style: TextStyle(color: c.text5, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Description, size, deadline and reference images — never the client's budget
          Padding(
            padding: const EdgeInsets.all(Insets.lg),
            child: HireBriefView(description: request.projectDescription, deadline: request.deadline),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.lg),
            decoration: BoxDecoration(border: Border(top: hairline)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onOpen,
                    style: TextButton.styleFrom(
                      foregroundColor: c.text4,
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      'Open full request',
                      style: TextStyle(fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
                    ),
                  ),
                ),
                const SizedBox(height: Insets.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : onDecline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: HiringTints.softRed,
                          minimumSize: const Size(44, 44),
                          side: BorderSide(color: c.danger.withValues(alpha: 0.35)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        child: const Text('Decline'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: saving ? 'Saving…' : 'Accept',
                        loading: saving,
                        expand: true,
                        onPressed: busy ? null : onAccept,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One commission as a hairline row.
class _CommissionTile extends StatelessWidget {
  const _CommissionTile({required this.row, required this.onOpen, this.onDelete});

  final _Row row;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = row.request;
    final due = r.isAccepted || r.isPending ? _deadlineText(r.deadline) : null;
    final meta = r.isPending
        ? 'Sent ${shortDate(r.createdAt)}'
        : r.isAccepted
        ? 'Last update ${timeAgo(row.updatedAt).toLowerCase()}'
        : r.isCompleted
        ? 'Completed ${shortDate(row.updatedAt)}'
        : r.isDeclined
        ? 'Declined ${shortDate(row.updatedAt)}'
        : null;
    final budget = row.budget;
    final small = TextStyle(color: c.text5, fontSize: 12);

    return InkWell(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Insets.lg),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            if (row.thumb != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  imageUrl: row.thumb!,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(width: 56, height: 56, color: c.subtle),
                  errorWidget: (_, _, _) => Face(url: row.avatar, name: row.other, size: 56),
                ),
              )
            else
              Face(url: row.avatar, name: row.other, size: 56),
            const SizedBox(width: Insets.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.iHired ? 'Commission with ${row.other}' : 'Commission for ${row.other}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  if (row.summary != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        row.summary!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text4, fontSize: 14),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: Insets.md,
                    runSpacing: 2,
                    children: [
                      Text(row.iHired ? 'You hired' : 'You were hired', style: small),
                      if (meta != null) Text(meta, style: small),
                      if (budget != null) Text(inr(budget), style: small.copyWith(color: c.text3)),
                      if (due != null)
                        Text(
                          due.text,
                          style: small.copyWith(
                            color: due.urgent ? HiringTints.softRed : c.text5,
                            fontWeight: due.urgent ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onDelete != null)
              PopupMenuButton<String>(
                tooltip: 'More options',
                color: const Color(0xFF1C1C1C),
                icon: OrtIcon(OrtGlyph.more, color: c.text4, size: 20),
                onSelected: (_) => onDelete!(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 18, color: c.danger),
                        const SizedBox(width: Insets.sm),
                        Text('Delete', style: TextStyle(color: c.danger)),
                      ],
                    ),
                  ),
                ],
              )
            else
              Icon(Icons.chevron_right_rounded, size: 18, color: c.text6),
          ],
        ),
      ),
    );
  }
}
