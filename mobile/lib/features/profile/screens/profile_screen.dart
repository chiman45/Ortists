import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/config/env.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/post.dart';
import '../../../data/models/profile.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/providers/feed_providers.dart';
import '../../feed/widgets/post_card.dart';
import '../providers/profile_providers.dart';
import '../widgets/address_form.dart';
import 'address_screen.dart';
import 'settings_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';

/// A profile page. [username] == null is the signed-in user's own profile
/// (the Profile tab); otherwise a public profile looked up by username or
/// Clerk id (`ortist.art/u/{username}`).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.username});

  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handle = username?.trim().replaceFirst(RegExp(r'^@+'), '');
    return handle == null ? _mine(context, ref) : _public(context, ref, handle);
  }

  Widget _mine(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final s = session.value;
    if (s == null) {
      return _StatusPage(
        title: 'Profile',
        loading: session.isLoading,
        message: 'Could not load your account.',
        onRetry: () => ref.invalidate(sessionProvider),
      );
    }
    if (s.user == null) return const _GuestProfile();
    final profile = s.profile;
    if (profile == null) {
      return _StatusPage(
        title: 'Profile',
        message: s.syncError ?? 'Could not load your profile.',
        onRetry: () => ref.read(sessionProvider.notifier).refresh(),
        extra: TextButton.icon(
          key: const Key('logout'),
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
          icon: const Icon(Icons.logout_rounded, size: 16),
          label: const Text('Log out'),
        ),
      );
    }
    return _ProfileView(profile: profile, isMine: true, fromSession: true);
  }

  Widget _public(BuildContext context, WidgetRef ref, String handle) {
    final lookup = ref.watch(profileByHandleProvider(handle));
    final me = ref.watch(viewerIdProvider);
    final found = lookup.value;
    if (found != null) return _ProfileView(profile: found, isMine: me != null && me == found.clerkId, handle: handle);
    if (lookup.isLoading) return const _StatusPage(title: '', loading: true);
    final error = lookup.error;
    if (error != null) {
      return _StatusPage(
        title: '',
        message: error is ApiException ? error.message : 'Could not load this profile.',
        onRetry: () => ref.invalidate(profileByHandleProvider(handle)),
      );
    }
    return _StatusPage(
      title: '',
      icon: Icons.palette_outlined,
      message: 'Artist not found',
      detail: '@$handle',
      extra: TextButton(onPressed: () => context.go(Routes.feed), child: const Text('Back to feed')),
    );
  }
}

/// Loading, error and "not found" states that fill the page.
class _StatusPage extends StatelessWidget {
  const _StatusPage({
    required this.title,
    this.loading = false,
    this.message,
    this.detail,
    this.icon = Icons.error_outline_rounded,
    this.onRetry,
    this.extra,
  });

  final String title;
  final bool loading;
  final String? message, detail;
  final IconData icon;
  final VoidCallback? onRetry;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: loading
          ? const ProfileSkeleton()
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(Insets.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 44, color: c.text5),
                    const SizedBox(height: Insets.md),
                    Text(
                      message ?? '',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.text2, fontWeight: FontWeight.w600),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: Insets.xs),
                      Text(detail!, style: TextStyle(color: c.text5, fontSize: 12)),
                    ],
                    if (onRetry != null) ...[
                      const SizedBox(height: Insets.lg),
                      SecondaryButton(label: 'Try again', onPressed: onRetry),
                    ],
                    if (extra != null) ...[const SizedBox(height: Insets.sm), extra!],
                  ],
                ),
              ),
      ),
    );
  }
}

/// The Profile tab for someone who isn't logged in.
class _GuestProfile extends StatelessWidget {
  const _GuestProfile();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(Insets.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.person_outline_rounded, size: 44, color: c.accentText),
              const SizedBox(height: Insets.md),
              const Text(
                'Log in to see your profile',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: Insets.xs),
              Text(
                'Post your work, follow artists and keep track of your orders.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text4),
              ),
              const SizedBox(height: Insets.xl),
              PrimaryButton(
                key: const Key('account-login'),
                label: 'Log in',
                expand: true,
                onPressed: () => context.push(Routes.login),
              ),
              const SizedBox(height: Insets.sm),
              SecondaryButton(
                key: const Key('account-sign-up'),
                label: 'Create account',
                onPressed: () => context.push(Routes.signUp),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Tab { posts, saved, about }

class _ProfileView extends ConsumerStatefulWidget {
  const _ProfileView({required this.profile, required this.isMine, this.fromSession = false, this.handle});

  final Profile profile;
  final bool isMine;

  /// True on the Profile tab, where the profile comes from the session.
  final bool fromSession;

  /// What a public profile was looked up by (to reload it).
  final String? handle;

  @override
  ConsumerState<_ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<_ProfileView> {
  _Tab _tab = _Tab.posts;

  Profile get _p => widget.profile;
  String get _id => _p.clerkId;

  String? get _handle {
    final h = (_p.username ?? '').trim().replaceFirst(RegExp(r'^@+'), '');
    return h.isEmpty ? null : h;
  }

  String get _name => (_p.displayName ?? '').trim().isNotEmpty ? _p.displayName!.trim() : (_handle ?? 'Artist');

  void _snack(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _refresh() async {
    ref.invalidate(profileStatsProvider(_id));
    ref.invalidate(userPostsProvider(_id));
    if (widget.isMine) {
      ref.invalidate(savedPostsProvider);
      ref.invalidate(myAddressProvider);
    }
    try {
      if (widget.fromSession) {
        await ref.read(sessionProvider.notifier).refresh();
      } else if (widget.handle != null) {
        final _ = await ref.refresh(profileByHandleProvider(widget.handle!).future);
      }
      await ref.read(userPostsProvider(_id).future);
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  void _share() => SharePlus.instance.share(
    ShareParams(
      uri: Uri.parse('${Env.siteUrl}/u/${Uri.encodeComponent(_handle ?? _id)}'),
      subject: '$_name on Ortists',
    ),
  );

  Future<void> _openEdit() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()));
    if (!mounted) return;
    // A public copy of my own profile doesn't come from the session
    if (!widget.fromSession && widget.handle != null) ref.invalidate(profileByHandleProvider(widget.handle!));
  }

  void _openAddress() =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const AddressScreen()));

  void _openSettings() =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  void _openFollowList({required bool followers}) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => FollowListScreen(userId: _id, followers: followers)),
  );

  Future<void> _toggleFollow() async {
    if (!requireLogin(context, ref, action: 'follow artists')) return;
    try {
      await ref.read(followProvider(_id).notifier).toggle();
      ref.invalidate(profileStatsProvider(_id));
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  void _hire() {
    if (!requireLogin(context, ref, action: 'hire artists')) return;
    context.push('/hiring?hire=${Uri.encodeQueryComponent(_id)}');
  }

  Future<void> _logout() async {
    final c = context.colors;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can log back in at any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            key: const Key('logout-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log out', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on Exception {
      if (mounted) _snack('Could not log out. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tabs = [_Tab.posts, if (widget.isMine) _Tab.saved, _Tab.about];
    final tab = tabs.contains(_tab) ? _tab : _Tab.posts;
    final postCount = ref.watch(userPostsProvider(_id)).value?.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_handle == null ? _name : '@$_handle', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const Key('profile-share'),
            tooltip: 'Share profile',
            onPressed: _share,
            icon: const Icon(Icons.ios_share_rounded, size: 20),
          ),
          if (widget.isMine)
            PopupMenuButton<String>(
              key: const Key('profile-menu'),
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined, size: 22),
              onSelected: (v) => switch (v) {
                'edit' => _openEdit(),
                'address' => _openAddress(),
                'settings' => _openSettings(),
                _ => _logout(),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: _MenuRow(icon: Icons.edit_outlined, label: 'Edit profile'),
                ),
                const PopupMenuItem(
                  value: 'address',
                  child: _MenuRow(icon: Icons.place_outlined, label: 'My address'),
                ),
                const PopupMenuItem(
                  key: Key('open-settings'),
                  value: 'settings',
                  child: _MenuRow(icon: Icons.tune_rounded, label: 'Settings'),
                ),
                PopupMenuItem(
                  key: const Key('logout'),
                  value: 'logout',
                  child: _MenuRow(icon: Icons.logout_rounded, label: 'Log out', color: c.danger),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header()),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 60,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.sm),
                  itemCount: tabs.length,
                  separatorBuilder: (_, _) => const SizedBox(width: Insets.xs),
                  itemBuilder: (_, i) {
                    final t = tabs[i];
                    return _TabPill(
                      key: Key('profile-tab-${t.name}'),
                      label: switch (t) {
                        _Tab.posts => 'Posts',
                        _Tab.saved => 'Saved',
                        _Tab.about => 'About',
                      },
                      count: t == _Tab.posts ? postCount : null,
                      selected: tab == t,
                      onTap: () => setState(() => _tab = t),
                    );
                  },
                ),
              ),
            ),
            switch (tab) {
              _Tab.posts => _postsSliver(
                ref.watch(userPostsProvider(_id)),
                empty: widget.isMine ? 'No posts yet. Share your first artwork!' : 'No posts yet',
                onRetry: () => ref.invalidate(userPostsProvider(_id)),
              ),
              _Tab.saved => _postsSliver(
                ref.watch(savedPostsProvider),
                empty: 'Nothing saved yet. Tap the bookmark on any artwork to keep it here.',
                icon: Icons.bookmark_border_rounded,
                onRetry: () => ref.invalidate(savedPostsProvider),
              ),
              _Tab.about => SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                sliver: SliverToBoxAdapter(child: _about()),
              ),
            },
            const SliverToBoxAdapter(child: SizedBox(height: Insets.xxl)),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final c = context.colors;
    final banner = _p.bannerUrl;
    final stats = ref.watch(profileStatsProvider(_id)).value;
    final hasLocation = (_p.location ?? '').trim().isNotEmpty;
    final hasTag = (_p.tag ?? '').trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 164,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 120,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [c.accentDeep.withValues(alpha: 0.45), c.accentDeep],
                    ),
                  ),
                  child: banner == null || banner.isEmpty
                      ? null
                      : CachedNetworkImage(
                          imageUrl: banner,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                ),
              ),
              Positioned(
                left: Insets.lg,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: c.bg, shape: BoxShape.circle),
                  child: Avatar(url: _p.avatarUrl, size: 82),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Insets.sm,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(_name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  if (_p.available) _Badge(label: 'Available', color: c.success),
                ],
              ),
              if (_handle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('@$_handle', style: TextStyle(color: c.accentText, fontSize: 14)),
                ),
              if (hasLocation || hasTag)
                Padding(
                  padding: const EdgeInsets.only(top: Insets.sm),
                  child: Wrap(
                    spacing: Insets.sm,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (hasLocation)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.place_outlined, size: 14, color: c.text5),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                _p.location!.trim(),
                                style: TextStyle(color: c.text5, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      if (hasTag) _Badge(label: _p.tag!.trim(), color: c.accentText),
                    ],
                  ),
                ),
              if ((_p.bio ?? '').trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Insets.sm),
                  child: Text(
                    _p.bio!.trim(),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text3, fontSize: 13, height: 1.45),
                  ),
                ),
              const SizedBox(height: Insets.lg),
              if (widget.isMine)
                Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        key: const Key('edit-profile'),
                        label: 'Edit profile',
                        icon: Icons.edit_outlined,
                        expand: true,
                        onPressed: _openEdit,
                      ),
                    ),
                    const SizedBox(width: Insets.md),
                    SecondaryButton(label: 'Share', icon: Icons.ios_share_rounded, onPressed: _share),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: FollowButton(
                          key: const Key('follow-button'),
                          following: ref.watch(followProvider(_id)).value ?? false,
                          onPressed: _toggleFollow,
                        ),
                      ),
                    ),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: PrimaryButton(
                        key: const Key('hire-button'),
                        label: 'Hire',
                        icon: Icons.work_outline_rounded,
                        expand: true,
                        onPressed: _hire,
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: Insets.lg),
              Container(
                padding: const EdgeInsets.symmetric(vertical: Insets.sm),
                decoration: BoxDecoration(
                  border: Border.symmetric(horizontal: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    _Stat(label: 'Posts', value: stats?.posts),
                    _Stat(
                      key: const Key('stat-followers'),
                      label: 'Followers',
                      value: stats?.followers ?? _p.followersCount,
                      onTap: () => _openFollowList(followers: true),
                    ),
                    _Stat(
                      key: const Key('stat-following'),
                      label: 'Following',
                      value: stats?.following ?? _p.followingCount,
                      onTap: () => _openFollowList(followers: false),
                    ),
                    _Stat(label: 'Likes', value: stats?.likes),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _postsSliver(
    AsyncValue<List<Post>> posts, {
    required String empty,
    required VoidCallback onRetry,
    IconData icon = Icons.palette_outlined,
  }) {
    final c = context.colors;
    Widget box(Widget child) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.xl, vertical: 56),
        child: Center(child: child),
      ),
    );

    final list = posts.value;
    if (list == null) {
      if (posts.isLoading) {
        return const SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: Insets.md),
          sliver: PostGridSkeleton(count: 4),
        );
      }
      final e = posts.error;
      return box(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              e is ApiException ? e.message : 'Could not load these posts.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text3),
            ),
            const SizedBox(height: Insets.lg),
            SecondaryButton(label: 'Try again', onPressed: onRetry),
          ],
        ),
      );
    }
    if (list.isEmpty) {
      return box(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: c.text6),
            const SizedBox(height: Insets.md),
            Text(
              empty,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text4),
            ),
          ],
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Insets.md),
      sliver: SliverMasonryGrid.count(
        crossAxisCount: 2,
        mainAxisSpacing: Insets.md,
        crossAxisSpacing: Insets.md,
        childCount: list.length,
        itemBuilder: (context, i) => _PostTile(
          key: ValueKey(list[i].id),
          post: list[i],
          // Visitors pay the artist's price plus the platform fee, so only the
          // artist sees their own figure here
          showPrice: widget.isMine && list[i].userId == _id,
          onTap: () => context.push(Routes.post(list[i].id)),
        ),
      ),
    );
  }

  Widget _about() {
    final c = context.colors;
    final bio = (_p.bio ?? '').trim();
    final rows = <(String, String)>[
      if (widget.isMine) ...[('Display Name', _name), ('Username', _handle == null ? 'Not set' : '@$_handle')],
      ('Location', (_p.location ?? '').trim().isEmpty ? 'Not set' : _p.location!.trim()),
      ('Tag / Role', (_p.tag ?? '').trim().isEmpty ? 'Artist' : _p.tag!.trim()),
      ('Response Time', (_p.responseTime ?? '').trim().isEmpty ? 'Within 24 hours' : _p.responseTime!.trim()),
      ('Availability', _p.available ? 'Available for new projects' : 'Currently busy'),
    ];

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, value) in rows)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: c.text5, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: Insets.lg),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 14,
                        color: label == 'Availability' && _p.available ? c.success : c.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Insets.md),
          Text(
            'Bio',
            style: TextStyle(color: c.text5, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            bio.isEmpty ? (widget.isMine ? 'Tell people about your art in Edit profile.' : 'No bio yet.') : bio,
            style: TextStyle(color: bio.isEmpty ? c.text5 : c.text3, fontSize: 14, height: 1.45),
          ),
          if (widget.isMine) ...[const SizedBox(height: Insets.lg), _addressSection()],
        ],
      ),
    );
  }

  /// My address: private, used for courier pickup and delivery.
  Widget _addressSection() {
    final c = context.colors;
    final address = ref.watch(myAddressProvider);
    final value = address.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Address',
                style: TextStyle(color: c.text5, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            if (address.hasValue)
              TextButton(
                key: const Key('address-edit'),
                onPressed: _openAddress,
                style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: c.accentText),
                child: Text(value == null ? 'Add address' : 'Edit'),
              ),
          ],
        ),
        if (value != null)
          AddressSummary(address: value)
        else if (address.isLoading)
          Text('Loading…', style: TextStyle(color: c.text4, fontSize: 14))
        else if (address.hasError)
          Row(
            children: [
              Expanded(
                child: Text(
                  address.error is ApiException
                      ? (address.error! as ApiException).message
                      : 'Could not load your address.',
                  style: TextStyle(color: c.danger, fontSize: 13),
                ),
              ),
              TextButton(onPressed: () => ref.invalidate(myAddressProvider), child: const Text('Retry')),
            ],
          )
        else ...[
          Text(
            'No address added yet. You need one to sell artwork.',
            style: TextStyle(color: c.text4, fontSize: 14),
          ),
          const SizedBox(height: Insets.sm),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 12, color: c.text5),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Only you and the courier can see this address.',
                  style: TextStyle(color: c.text5, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.colors.text1;
    return Row(
      children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: Insets.md),
        Text(label, style: TextStyle(color: fg)),
      ],
    );
  }
}

/// Small tinted pill ("Available", the artist's tag).
class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(Radii.pill),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w600),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.label, required this.value, this.onTap});

  final String label;
  final int? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Semantics(
        button: onTap != null,
        label: '${value ?? ''} $label',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.button),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value == null ? '–' : compactCount(value!),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(label, style: TextStyle(color: c.text5, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({super.key, required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        foregroundColor: selected ? c.accentText : c.text4,
        backgroundColor: selected ? c.accent.withValues(alpha: 0.15) : Colors.transparent,
        side: BorderSide(color: selected ? c.accent.withValues(alpha: 0.3) : Colors.transparent),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      child: Text(count != null && count! > 0 ? '$label  $count' : label),
    );
  }
}

/// One artwork in a profile grid: the image at its natural shape with the
/// title, likes and (for the artist) the price.
class _PostTile extends StatelessWidget {
  const _PostTile({super.key, required this.post, required this.onTap, required this.showPrice});

  final Post post;
  final VoidCallback onTap;
  final bool showPrice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tag = !post.isForSale && post.price == null ? null : (showPrice ? post.price : null) ?? 'For sale';
    return Semantics(
      button: true,
      label: post.title,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  ArtworkImage(url: post.imageUrl, placeholderHeight: 180),
                  if (tag != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: c.accent.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          tag,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text2, fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(Icons.favorite_border_rounded, size: 13, color: c.text5),
                const SizedBox(width: 3),
                Text(compactCount(post.likesCount), style: TextStyle(color: c.text5, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
