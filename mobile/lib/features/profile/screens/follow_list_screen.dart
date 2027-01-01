import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../feed/widgets/post_card.dart';
import '../providers/profile_providers.dart';
import 'profile_screen.dart';

/// Who follows a user ([followers] = true) or whom that user follows.
/// Tapping a row opens that person's profile.
class FollowListScreen extends ConsumerWidget {
  const FollowListScreen({super.key, required this.userId, required this.followers});

  final String userId;
  final bool followers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final args = (userId: userId, followers: followers);
    final list = ref.watch(followListProvider(args));

    Widget message(String text, {Widget? action}) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Insets.xl, 96, Insets.xl, Insets.xl),
      children: [
        Icon(Icons.group_outlined, size: 40, color: c.text6),
        const SizedBox(height: Insets.md),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.text3),
        ),
        if (action != null) ...[const SizedBox(height: Insets.lg), Center(child: action)],
      ],
    );

    return Scaffold(
      appBar: AppBar(title: Text(followers ? 'Followers' : 'Following')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(followListProvider(args).future),
        child: list.when(
          skipLoadingOnRefresh: true,
          loading: () => const ListSkeleton(trailing: true),
          error: (e, _) => message(
            e is ApiException ? e.message : 'Could not load this list.',
            action: SecondaryButton(
              label: 'Try again',
              onPressed: () => ref.invalidate(followListProvider(args)),
            ),
          ),
          data: (users) => users.isEmpty
              ? message(followers ? 'No followers yet' : 'Not following anyone yet')
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: users.length,
                  separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
                  itemBuilder: (context, i) {
                    final u = users[i];
                    final sub = [if (u.handle != null) '@${u.handle}', if ((u.tag ?? '').isNotEmpty) u.tag!];
                    return ListTile(
                      key: ValueKey(u.clerkId),
                      minTileHeight: 64,
                      contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg),
                      leading: Avatar(url: u.avatarUrl, size: 44),
                      title: Text(
                        u.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                      subtitle: sub.isEmpty
                          ? null
                          : Text(
                              sub.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.text5, fontSize: 12),
                            ),
                      trailing: Icon(Icons.chevron_right_rounded, color: c.text5),
                      // The Clerk id always resolves, unlike a handle with odd characters
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => ProfileScreen(username: u.clerkId)),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
