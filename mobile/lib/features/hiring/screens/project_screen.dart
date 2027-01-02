import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/hiring.dart';
import '../../../data/repositories/hiring_repository.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/providers/feed_providers.dart';
import '../hiring_format.dart';
import '../hiring_uploads.dart';
import '../providers/hiring_providers.dart';
import '../widgets/conversation_panel.dart';
import '../widgets/hire_brief.dart';
import '../widgets/hiring_common.dart';
import '../widgets/project_tabs.dart';
import '../../../core/theme/ort_icons.dart';

enum _Tab {
  brief('Brief'),
  conversation('Conversation'),
  deliverables('Deliverables'),
  references('References'),
  files('Files');

  const _Tab(this.label);
  final String label;
}

/// One commission (website `/hiring/projects/[id]`): the brief, the chat, what
/// was delivered, and the references. Only the client and the artist can open it.
///
/// The chat refreshes every 5 seconds while its tab is on screen (no sockets).
class ProjectScreen extends ConsumerStatefulWidget {
  const ProjectScreen({super.key, required this.projectId});

  final String projectId;

  @override
  ConsumerState<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends ConsumerState<ProjectScreen> with WidgetsBindingObserver {
  HireRequest? _project;
  ApiException? _loadError;

  List<ChatMessage> _messages = const [];
  bool _messagesLoading = false;
  String? _messagesError;
  bool _fetching = false;

  _Tab _tab = _Tab.brief;
  bool? _deciding; // true = accepting, false = declining
  bool _completing = false;
  bool _sendingFile = false;

  Timer? _poll;
  bool _resumed = true;

  /// Links to chat files, kept so bubbles don't ask again on every refresh.
  final _fileUrls = <String, Future<String>>{};

  String? get _myId => ref.read(viewerIdProvider);
  bool get _isArtist => _project != null && _project!.artistClerkId == _myId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didUpdateWidget(ProjectScreen old) {
    super.didUpdateWidget(old);
    if (old.projectId != widget.projectId) {
      _project = null;
      _messages = const [];
      _fileUrls.clear();
      _tab = _Tab.brief;
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncPolling();
    if (_resumed && _tab == _Tab.conversation) unawaited(_loadMessages());
  }

  // ── Loading ──

  Future<void> _load() async {
    if (_myId == null) return; // guests see the log-in prompt; signing in loads it
    setState(() => _loadError = null);
    try {
      final project = await ref.read(hiringRepositoryProvider).request(widget.projectId);
      if (!mounted) return;
      setState(() => _project = project);
      unawaited(_loadMessages(first: true));
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Fetches the conversation. Failures of the background refresh are quiet:
  /// what is on screen stays, and the next tick tries again.
  Future<void> _loadMessages({bool first = false}) async {
    final conv = _project?.conversationId;
    final me = _myId;
    if (conv == null || me == null || _fetching) return;
    _fetching = true;
    if (first || _messagesError != null) {
      setState(() {
        _messagesLoading = true;
        _messagesError = null;
      });
    }
    try {
      final repo = ref.read(hiringRepositoryProvider);
      final fresh = await repo.messages(conv);
      if (!mounted) return;
      final known = {for (final m in _messages) m.id};
      final unseen = fresh.any((m) => m.senderId != me && !m.read && (first || !known.contains(m.id)));
      setState(() {
        // Keep lines that are still on their way to the server
        _messages = [...fresh, ..._messages.where((m) => m.pending)];
        _messagesLoading = false;
      });
      // Everything on screen counts as read (on open, and as new lines arrive)
      if (unseen) unawaited(repo.markRead(conv, me).catchError((Object _) {}));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _messagesLoading = false;
        if (_messages.isEmpty) _messagesError = e.message;
      });
    } finally {
      _fetching = false;
    }
  }

  /// The chat is refreshed every 5 seconds, only while it is actually visible.
  void _syncPolling() {
    final wanted = _tab == _Tab.conversation && _resumed && _project?.conversationId != null;
    if (!wanted) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    _poll ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      // Skip while another page covers this one
      if (ModalRoute.of(context)?.isCurrent == false) return;
      unawaited(_loadMessages());
    });
  }

  void _selectTab(_Tab tab) {
    setState(() => _tab = tab);
    _syncPolling();
    if (tab == _Tab.conversation) unawaited(_loadMessages());
  }

  void _updated(HireRequest project) {
    setState(() => _project = project);
    ref.invalidate(commissionsProvider); // the Commissions list shows the new status
    _syncPolling();
  }

  // ── Actions ──

  /// The artist's answer to a pending request, given after reading the brief.
  Future<void> _decide({required bool accept}) async {
    final project = _project;
    final me = _myId;
    if (project == null || me == null || _deciding != null) return;
    if (!accept) {
      final sure = await _confirm(
        title: 'Decline this request?',
        body: '${project.clientName ?? 'The client'} will be told you declined. This cannot be undone.',
        action: 'Decline',
        destructive: true,
      );
      if (!sure || !mounted) return;
    }
    setState(() => _deciding = accept);
    try {
      final updated = await ref.read(hiringRepositoryProvider).decide(project.id, myId: me, accept: accept);
      if (!mounted) return;
      _updated(updated);
      showSnack(context, accept ? 'Request accepted. You can now message the client.' : 'Request declined.');
      if (accept) unawaited(_loadMessages(first: true));
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _deciding = null);
    }
  }

  Future<void> _complete() async {
    final project = _project;
    final me = _myId;
    if (project == null || me == null || _completing) return;
    final sure = await _confirm(
      title: 'Complete this project?',
      body: 'Mark the commission as finished. Messaging closes once it is completed.',
      action: 'Complete',
    );
    if (!sure || !mounted) return;
    setState(() => _completing = true);
    try {
      final updated = await ref
          .read(hiringRepositoryProvider)
          .complete(project.id, myId: me, asArtist: _isArtist);
      if (!mounted) return;
      _updated(updated);
      showSnack(context, 'Project completed.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1C),
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: destructive ? const TextStyle(color: HiringTints.softRed) : null),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Shows the line at once, then swaps in the saved one (or takes it back).
  Future<bool> _sendText(String text) async {
    final conv = _project?.conversationId;
    final user = ref.read(authRepositoryProvider).currentUser;
    if (conv == null || user == null) return false;
    final optimistic = ChatMessage(
      id: 'opt-${DateTime.now().microsecondsSinceEpoch}',
      senderId: user.id,
      senderName: user.name,
      senderAvatar: user.imageUrl,
      text: text,
      createdAt: DateTime.now(),
      pending: true,
    );
    setState(() => _messages = [..._messages, optimistic]);
    try {
      final saved = await ref.read(hiringRepositoryProvider).sendMessage(conv, user, text);
      if (!mounted) return true;
      setState(() {
        final rest = _messages.where((m) => m.id != optimistic.id && m.id != saved.id).toList();
        // Saved lines first, lines still being sent after them
        _messages = [...rest.where((m) => !m.pending), saved, ...rest.where((m) => m.pending)];
      });
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      setState(() => _messages = _messages.where((m) => m.id != optimistic.id).toList());
      showSnack(context, 'Message not sent. ${e.message}');
      return false;
    }
  }

  Future<void> _attach() async {
    final c = context.colors;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF1C1C1C),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, icon, label) in const [
              ('gallery', Icons.photo_library_outlined, 'Photo from your gallery'),
              ('camera', Icons.photo_camera_outlined, 'Take a photo'),
              ('video', Icons.videocam_outlined, 'Video from your gallery'),
            ])
              ListTile(
                minTileHeight: 52,
                leading: Icon(icon, color: c.text2),
                title: Text(label),
                onTap: () => Navigator.pop(ctx, value),
              ),
            const SizedBox(height: Insets.sm),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final XFile? picked;
    try {
      final picker = ImagePicker();
      picked = switch (choice) {
        'camera' => await picker.pickImage(source: ImageSource.camera),
        'video' => await picker.pickVideo(source: ImageSource.gallery),
        _ => await picker.pickImage(source: ImageSource.gallery),
      };
    } on PlatformException {
      if (mounted) {
        showSnack(
          context,
          'Could not open that. Check the app has permission to use your photos and camera.',
        );
      }
      return;
    }
    if (picked == null || !mounted) return;

    final send = await _confirm(title: 'Send this file?', body: picked.name, action: 'Send');
    if (!send || !mounted) return;

    final conv = _project?.conversationId;
    final user = ref.read(authRepositoryProvider).currentUser;
    if (conv == null || user == null) return;
    setState(() => _sendingFile = true);
    try {
      final file = await ref.read(hiringUploaderProvider).uploadChatFile(picked);
      final saved = await ref.read(hiringRepositoryProvider).sendMessage(conv, user, file.encode());
      if (!mounted) return;
      setState(() {
        _messages = [
          ..._messages.where((m) => m.id != saved.id && !m.pending),
          saved,
          ..._messages.where((m) => m.pending),
        ];
      });
    } on ApiException catch (e) {
      if (mounted) showSnack(context, 'File not sent. ${e.message}');
    } finally {
      if (mounted) setState(() => _sendingFile = false);
    }
  }

  /// A link to a chat file: its public one, or a 1-hour signed link for private files.
  Future<String> _fileUrl(ChatMessage message) {
    final file = message.file;
    final conv = _project?.conversationId;
    if (file == null || conv == null) {
      return Future.error(const ApiException('This file is no longer available.'));
    }
    final cached = _fileUrls[message.id];
    if (cached != null) return cached;
    final future = ref.read(hiringRepositoryProvider).fileUrl(file, conv);
    _fileUrls[message.id] = future;
    // A failed lookup is forgotten so the next try asks again
    future.then<void>(
      (_) {},
      onError: (Object _) {
        _fileUrls.remove(message.id);
      },
    );
    return future;
  }

  /// Pictures open full screen; [download] (and every other kind of file)
  /// hands the link to the system, which saves or opens it.
  Future<void> _openFile(ChatMessage message, {required bool download}) async {
    final file = message.file;
    if (file == null) return;
    final String url;
    try {
      url = await _fileUrl(message);
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
      return;
    }
    if (!mounted) return;
    if (file.isImage && !download) {
      openImageViewer(context, url, title: file.name, onDownload: () => _openFile(message, download: true));
      return;
    }
    // Storage sends the file as a download when asked with ?download=<name>
    final uri = Uri.tryParse(url);
    final link = uri == null
        ? url
        : uri.replace(queryParameters: {...uri.queryParameters, 'download': file.name}).toString();
    await openExternal(context, link);
  }

  // ── UI ──

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      ref.read(showMyProjectsProvider.notifier).request();
      context.go(Routes.hiring);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Signing in or out changes what this person may see
    ref.listen(viewerIdProvider, (prev, next) {
      if (prev != next) {
        _project = null;
        _messages = const [];
        _fileUrls.clear();
        _load();
      }
    });
    final me = ref.watch(viewerIdProvider);
    final project = _project;

    final backButton = IconButton(
      tooltip: 'Back to commissions',
      icon: const OrtIcon(OrtGlyph.back),
      onPressed: _back,
    );

    if (project == null) {
      final error = _loadError;
      final Widget body;
      if (me == null) {
        body = StateMessage(
          icon: Icons.lock_outline_rounded,
          title: 'Log in to see this project',
          body: 'Commissions are private to the client and the artist.',
          actionLabel: 'Log in',
          onAction: () => requireLogin(context, ref, action: 'see this project'),
        );
      } else if (error == null) {
        body = const CardsSkeleton(heights: [110, 200, 140]);
      } else if (error.isNotFound) {
        body = StateMessage(
          icon: Icons.search_off_rounded,
          title: 'Project not found',
          body: 'It may have been deleted.',
          actionLabel: 'Back to Hiring',
          onAction: _back,
        );
      } else if (error.isForbidden) {
        body = StateMessage(
          icon: Icons.lock_outline_rounded,
          title: "You can't open this project",
          body: 'Only the client and the artist of a commission can see it.',
          actionLabel: 'Back to Hiring',
          onAction: _back,
        );
      } else {
        body = StateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load this project',
          body: error.message,
          actionLabel: 'Try again',
          onAction: _load,
        );
      }
      return Scaffold(
        appBar: AppBar(leading: backButton, title: const Text('Custom artwork')),
        body: body,
      );
    }

    final isArtist = project.artistClerkId == me;
    final pill = statusPill(context, project.status, isArtist: isArtist);

    return Scaffold(
      appBar: AppBar(
        leading: backButton,
        titleSpacing: 0,
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              project.projectTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: pill.color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  pill.label,
                  style: TextStyle(color: pill.color, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (project.isAccepted)
            Padding(
              padding: const EdgeInsets.only(right: Insets.md),
              child: Center(
                child: PrimaryButton(
                  label: _completing ? 'Completing…' : 'Complete',
                  loading: _completing,
                  onPressed: _complete,
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(57),
          child: Container(
            height: 57,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: c.border),
                bottom: BorderSide(color: c.border),
              ),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: 6),
              children: [
                for (final t in _Tab.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: _TabPill(label: t.label, selected: _tab == t, onTap: () => _selectTab(t)),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: switch (_tab) {
        _Tab.brief => _briefTab(project, isArtist: isArtist),
        _Tab.conversation => ConversationPanel(
          messages: _messages,
          myId: me ?? '',
          isArtist: isArtist,
          canChat: project.isAccepted && project.conversationId != null,
          status: project.status,
          loading: _messagesLoading,
          error: _messagesError,
          sendingFile: _sendingFile,
          onRetry: () => _loadMessages(first: true),
          onSend: _sendText,
          onAttach: _attach,
          fileUrl: _fileUrl,
          onOpenFile: _openFile,
        ),
        _Tab.deliverables => DeliverablesTab(
          project: project,
          messages: _messages,
          isArtist: isArtist,
          onOpenChat: () => _selectTab(_Tab.conversation),
          onOpenFile: _openFile,
        ),
        _Tab.references => ReferencesTab(description: project.projectDescription, messages: _messages),
        _Tab.files => FilesTab(messages: _messages, myId: me ?? '', onOpenFile: _openFile),
      },
    );
  }

  Widget _briefTab(HireRequest project, {required bool isArtist}) {
    final c = context.colors;
    final who = isArtist ? (project.clientName ?? 'A client') : project.artistName;
    final avatar = isArtist ? project.clientAvatar : project.artistAvatar;
    final pill = statusPill(context, project.status, isArtist: isArtist);
    final deciding = _deciding;

    return RefreshIndicator(
      onRefresh: () async {
        try {
          final fresh = await ref.read(hiringRepositoryProvider).request(project.id);
          if (mounted) _updated(fresh);
        } on ApiException catch (e) {
          if (mounted) showSnack(context, e.message);
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.xxl),
        children: [
          // Who sent it, when, and where it stands
          Container(
            padding: const EdgeInsets.only(bottom: Insets.xl),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Face(url: avatar, name: who, size: 52),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow(isArtist ? 'Custom artwork request from' : 'Your request to', color: c.text5),
                      const SizedBox(height: 2),
                      Text(
                        who,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, height: 1.2),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Sent ${shortDate(project.createdAt)}',
                        style: TextStyle(color: c.text5, fontSize: 12),
                      ),
                      const SizedBox(height: Insets.sm),
                      TintPill(label: pill.label, color: pill.color),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Insets.xxl),

          // The budget is the client's price, so only the client sees it
          HireBriefView(
            description: project.projectDescription,
            deadline: project.deadline,
            budget: isArtist ? null : project.budget,
          ),

          if (isArtist && project.isPending) ...[
            const SizedBox(height: Insets.xxl),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Insets.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: deciding != null ? null : () => _decide(accept: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: HiringTints.softRed,
                      backgroundColor: c.danger.withValues(alpha: 0.1),
                      minimumSize: const Size(44, 44),
                      side: BorderSide(color: c.danger.withValues(alpha: 0.3)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    child: Text(deciding == false ? 'Declining…' : 'Decline'),
                  ),
                ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: PrimaryButton(
                    label: deciding == true ? 'Accepting…' : 'Accept request',
                    loading: deciding == true,
                    expand: true,
                    onPressed: deciding != null ? null : () => _decide(accept: true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.pill),
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? c.ink : null,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? c.onInk : c.text4,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
