import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/profile.dart';
import '../../auth/widgets/login_prompt.dart';
import '../../feed/providers/feed_providers.dart';
import '../categories.dart';
import '../hiring_format.dart';
import '../providers/hiring_providers.dart';
import '../widgets/hiring_common.dart';
import '../widgets/my_projects_view.dart';
import 'hire_form_screen.dart';

enum _Tab { hire, projects }

/// The Hiring tab (website `/hiring`): "Hire Artists" to browse and send a
/// request, "My Projects" for the commissions I sent or received.
///
/// [hireArtistId] (website `/hiring?hire=<clerk id>`) opens the hire form for
/// that artist once the list has loaded. [tab] = `projects` (website
/// `/hiring?tab=projects`) starts on My Projects.
class HiringScreen extends ConsumerStatefulWidget {
  const HiringScreen({super.key, this.hireArtistId, this.tab});

  final String? hireArtistId;
  final String? tab;

  @override
  ConsumerState<HiringScreen> createState() => _HiringScreenState();
}

class _HiringScreenState extends ConsumerState<HiringScreen> {
  _Tab _tab = _Tab.hire;
  final _search = TextEditingController();
  String? _category;
  String? _subcategory;

  /// The deep-linked artist still waiting for the list to load.
  String? _pendingHireId;

  @override
  void initState() {
    super.initState();
    _pendingHireId = widget.hireArtistId;
    final signedIn = ref.read(viewerIdProvider) != null;
    if (signedIn && (widget.tab == 'projects' || ref.read(showMyProjectsProvider))) _tab = _Tab.projects;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(showMyProjectsProvider)) ref.read(showMyProjectsProvider.notifier).done();
      _openPendingHire();
    });
  }

  @override
  void didUpdateWidget(HiringScreen old) {
    super.didUpdateWidget(old);
    if (widget.hireArtistId != null && widget.hireArtistId != old.hireArtistId) {
      _pendingHireId = widget.hireArtistId;
      _tab = _Tab.hire;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingHire());
    } else if (widget.tab != old.tab && widget.tab != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _switchTo(widget.tab == 'projects' ? _Tab.projects : _Tab.hire);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Opens the hire form for the deep-linked artist as soon as profiles arrive.
  void _openPendingHire() {
    final id = _pendingHireId;
    if (id == null || !mounted) return;
    final artists = ref.read(artistsProvider).value;
    if (artists == null) return; // still loading: the listener in build() calls again
    _pendingHireId = null;
    final linked = artists.where((a) => a.clerkId == id).firstOrNull;
    if (linked == null || linked.clerkId == ref.read(viewerIdProvider)) return; // unknown artist, or myself
    HireFormScreen.open(context, ref, linked);
  }

  void _switchTo(_Tab tab) {
    if (tab == _Tab.projects && !requireLogin(context, ref, action: 'see your projects')) return;
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;
    final pending = signedIn ? ref.watch(pendingRequestsProvider) : 0;

    ref.listen(artistsProvider, (_, next) {
      if (next.hasValue) _openPendingHire();
    });
    // Another screen asked for My Projects (a notification, a request just sent)
    ref.listen(showMyProjectsProvider, (_, wanted) {
      if (!wanted) return;
      ref.read(showMyProjectsProvider.notifier).done();
      if (ref.read(viewerIdProvider) != null) setState(() => _tab = _Tab.projects);
    });

    // Signing out while on My Projects goes back to browsing
    final tab = signedIn ? _tab : _Tab.hire;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Tab pills
            Container(
              padding: const EdgeInsets.symmetric(vertical: Insets.md),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TabPill(
                      label: 'Hire Artists',
                      selected: tab == _Tab.hire,
                      onTap: () => _switchTo(_Tab.hire),
                    ),
                    _TabPill(
                      label: 'My Projects',
                      selected: tab == _Tab.projects,
                      badge: pending,
                      onTap: () => _switchTo(_Tab.projects),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: tab == _Tab.projects
                  ? MyProjectsView(onBrowseArtists: () => setState(() => _tab = _Tab.hire))
                  : _browse(c),
            ),
          ],
        ),
      ),
    );
  }

  Widget _browse(OrtistsColors c) {
    final async = ref.watch(artistsProvider);
    final me = ref.watch(viewerIdProvider);
    final term = _search.text.trim();
    final filtering = term.isNotEmpty || _category != null;
    final subs = _category == null ? null : subcategories[_category];

    final all = async.value;
    final shown = all == null
        ? const <Profile>[]
        : all
              .where((a) => matchesArtist(a, search: term, category: _category, subcategory: _subcategory))
              .toList();

    return RefreshIndicator(
      onRefresh: () async {
        try {
          final _ = await ref.refresh(artistsProvider.future);
        } on Exception catch (e) {
          if (mounted) showSnack(context, errorText(e, 'Could not refresh the artists.'));
        }
      },
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.md),
              child: Column(
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Find your next ',
                      children: [
                        TextSpan(
                          text: 'creative collaborator',
                          style: TextStyle(color: c.accentText),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.2),
                  ),
                  const SizedBox(height: Insets.sm),
                  Text(
                    'Commission artists across every tradition, medium and discipline.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.text5, fontSize: 14),
                  ),
                  const SizedBox(height: Insets.lg),
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search artists, styles or locations',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Categories, then the styles inside the chosen one
          SliverToBoxAdapter(
            child: _ChipRow(
              children: [
                for (final cat in mainCategories)
                  _Chip(
                    label: cat,
                    selected: _category == cat,
                    solid: true,
                    onTap: () => setState(() {
                      _category = _category == cat ? null : cat;
                      _subcategory = null;
                    }),
                  ),
              ],
            ),
          ),
          if (subs != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: Insets.sm),
                child: _ChipRow(
                  children: [
                    _Chip(
                      label: 'Clear',
                      icon: Icons.close_rounded,
                      selected: false,
                      onTap: () => setState(() {
                        _category = null;
                        _subcategory = null;
                      }),
                    ),
                    for (final sub in subs)
                      _Chip(
                        label: sub,
                        selected: _subcategory == sub,
                        onTap: () => setState(() => _subcategory = _subcategory == sub ? null : sub),
                      ),
                  ],
                ),
              ),
            ),

          if (all == null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: async.hasError
                  ? StateMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load artists',
                      body: errorText(async.error!),
                      actionLabel: 'Try again',
                      onAction: () => ref.invalidate(artistsProvider),
                    )
                  : const ListSkeleton(count: 6, trailing: true, scrollable: false),
            )
          else if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: StateMessage(
                icon: Icons.palette_outlined,
                title: filtering ? 'No artists found${term.isEmpty ? '' : ' for "$term"'}' : 'No artists yet',
                body: filtering ? 'Try adjusting your filters or search term' : null,
              ),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        term.isNotEmpty
                            ? 'Search Results'
                            : _subcategory != null
                            ? '$_subcategory Artists'
                            : _category != null
                            ? '$_category Artists'
                            : 'Browse All Artists',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: Insets.sm),
                    Text(plural(shown.length, 'artist'), style: TextStyle(color: c.text5, fontSize: 13)),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) => _ArtistTile(artist: shown[i], isMe: shown[i].clerkId == me),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Insets.xxl)),
          ],
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.selected, required this.onTap, this.badge = 0});

  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: badge > 0 ? '$label, ${plural(badge, 'new request')}' : label,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(Radii.pill),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: selected ? c.primaryGradient : null,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        label,
                        style: TextStyle(
                          color: selected ? Colors.white : c.text4,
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
          if (badge > 0)
            Positioned(
              top: -4,
              right: -2,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: HiringTints.badge,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.bg, width: 2),
                  ),
                  child: Text(
                    badge > 9 ? '9+' : '$badge',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row of chips that scrolls sideways.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
    child: Row(
      children: [
        for (final child in children)
          Padding(
            padding: const EdgeInsets.only(right: Insets.sm),
            child: child,
          ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.solid = false,
    this.icon,
  });

  final String label;
  final bool selected;

  /// Main categories fill with the brand gradient; styles get a soft tint.
  final bool solid;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = !selected
        ? c.text3
        : solid
        ? Colors.white
        : c.accentText;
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
              gradient: selected && solid ? c.primaryGradient : null,
              color: selected ? (solid ? null : c.accent.withValues(alpha: 0.18)) : c.subtle,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(
                color: !selected
                    ? c.border
                    : solid
                    ? Colors.transparent
                    : c.accent.withValues(alpha: 0.5),
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 13, color: ink), const SizedBox(width: 6)],
                    Text(
                      label,
                      style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One artist: avatar, name, what they make, whether they're free, and Hire.
/// Tapping the row opens their profile.
class _ArtistTile extends ConsumerWidget {
  const _ArtistTile({required this.artist, required this.isMe});

  final Profile artist;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final a = artist;
    final name = a.displayName ?? a.username ?? 'Artist';
    final medium = (a.tag ?? '').split(',').first.trim();
    final subtitle = [
      if (medium.isNotEmpty) medium,
      if ((a.location ?? '').trim().isNotEmpty) a.location!.trim(),
    ];
    final handle = ((a.username ?? '').trim().isNotEmpty ? a.username!.trim() : a.clerkId).replaceFirst(
      RegExp(r'^@+'),
      '',
    );
    final tint = a.available ? c.success : HiringTints.amber;

    return InkWell(
      onTap: () => context.push('/u/${Uri.encodeComponent(handle)}'),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: Insets.lg),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Face(url: a.avatarUrl, name: name, size: 52),
            const SizedBox(width: Insets.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text4, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        a.available ? 'Available' : 'Busy',
                        style: TextStyle(color: tint, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: Insets.md),
            if (isMe)
              Text(
                'You',
                style: TextStyle(color: c.text5, fontSize: 12, fontWeight: FontWeight.w600),
              )
            else
              PrimaryButton(label: 'Hire', onPressed: () => HireFormScreen.open(context, ref, a)),
          ],
        ),
      ),
    );
  }
}
