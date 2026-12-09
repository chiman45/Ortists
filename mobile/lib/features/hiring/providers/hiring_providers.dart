import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../data/models/hiring.dart';
import '../../../data/models/profile.dart';
import '../../../data/repositories/hiring_repository.dart';
import '../../feed/providers/feed_providers.dart';

/// Everyone who can be hired (`GET /api/profiles`), most followed first.
final artistsProvider = FutureProvider<List<Profile>>((ref) => ref.watch(hiringRepositoryProvider).artists());

/// My commissions from both sides: [sent] = I hired the artist,
/// [received] = I was hired.
typedef Commissions = ({List<HireRequest> sent, List<HireRequest> received});

const Commissions _none = (sent: [], received: []);

final commissionsProvider = AsyncNotifierProvider.autoDispose<CommissionsNotifier, Commissions>(
  CommissionsNotifier.new,
);

class CommissionsNotifier extends AsyncNotifier<Commissions> {
  Future<Commissions> _fetch(String me) async {
    final repo = ref.read(hiringRepositoryProvider);
    // Future.wait rethrows the first failure as-is (an ApiException)
    final both = await Future.wait([repo.sentBy(me), repo.receivedBy(me)]);
    return (sent: both[0], received: both[1]);
  }

  @override
  Future<Commissions> build() async {
    final me = ref.watch(viewerIdProvider);
    if (me == null) return _none;
    // New requests show up (and the tab badge updates) without a manual refresh
    final timer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_quietReload()));
    ref.onDispose(timer.cancel);
    return _fetch(me);
  }

  Future<void> _quietReload() async {
    try {
      await reload();
    } on ApiException {
      // A background refresh that fails keeps what is already on screen
    }
  }

  /// Fetches again, keeping the current list on screen meanwhile.
  /// Throws [ApiException] when it fails.
  Future<void> reload() async {
    final me = ref.read(viewerIdProvider);
    if (me == null) return;
    final fresh = await _fetch(me);
    if (ref.mounted) state = AsyncData(fresh);
  }

  /// Puts an updated request (accepted, declined, completed…) into the lists.
  void put(HireRequest updated) {
    final cur = state.value;
    if (cur == null) return;
    List<HireRequest> swap(List<HireRequest> list) => [
      for (final r in list) r.id == updated.id ? updated : r,
    ];
    state = AsyncData((sent: swap(cur.sent), received: swap(cur.received)));
  }

  /// The artist's answer to a pending request. Throws [ApiException].
  Future<void> decide(String id, {required bool accept}) async {
    final me = ref.read(viewerIdProvider);
    if (me == null) return;
    final updated = await ref.read(hiringRepositoryProvider).decide(id, myId: me, accept: accept);
    if (ref.mounted) put(updated);
  }

  /// Removes a request for good. Throws [ApiException].
  Future<void> delete(String id) async {
    await ref.read(hiringRepositoryProvider).delete(id);
    final cur = state.value;
    if (cur == null || !ref.mounted) return;
    state = AsyncData((
      sent: cur.sent.where((r) => r.id != id).toList(),
      received: cur.received.where((r) => r.id != id).toList(),
    ));
  }
}

/// Requests sent to me that I haven't answered (the red badge on "My Projects").
final pendingRequestsProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(commissionsProvider).value?.received.where((r) => r.isPending).length ?? 0,
);

/// Set by other screens (a notification, a finished hire form) to make the
/// Hiring tab open on "My Projects" the next time it is shown.
final showMyProjectsProvider = NotifierProvider<ShowMyProjects, bool>(ShowMyProjects.new);

class ShowMyProjects extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;
  void done() => state = false;
}
