import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/address.dart';
import '../../../data/models/post.dart';
import '../../../data/models/profile.dart';
import '../../../data/repositories/address_repository.dart';
import '../../../data/repositories/post_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../feed/providers/feed_providers.dart';
import '../data/profile_api.dart';

/// A profile looked up by username or Clerk id. Null when nobody matches.
final profileByHandleProvider = FutureProvider.autoDispose.family<Profile?, String>((ref, handle) {
  ref.watch(viewerIdProvider); // your own profile carries private fields
  return ref.watch(profileRepositoryProvider).fetch(handle);
});

final profileStatsProvider = FutureProvider.autoDispose.family<ProfileStats, String>(
  (ref, userId) => ref.watch(profileApiProvider).stats(userId),
);

/// Everything a user has posted, newest first. The website asks for 200 too
/// (the API's default of 12 would hide older work).
final userPostsProvider = FutureProvider.autoDispose.family<List<Post>, String>(
  (ref, userId) async => (await ref.watch(postRepositoryProvider).list(userId: userId, limit: 200)).posts,
);

/// Posts the signed-in user saved (empty for guests).
final savedPostsProvider = FutureProvider.autoDispose<List<Post>>((ref) async {
  final me = ref.watch(viewerIdProvider);
  if (me == null) return const [];
  return ref.watch(profileApiProvider).savedPosts(me);
});

typedef FollowListArgs = ({String userId, bool followers});

final followListProvider = FutureProvider.autoDispose.family<List<FollowUser>, FollowListArgs>(
  (ref, args) => ref.watch(profileApiProvider).followList(args.userId, followers: args.followers),
);

/// The signed-in user's main address (the default one), or null if none.
final myAddressProvider = FutureProvider.autoDispose<Address?>((ref) async {
  if (ref.watch(viewerIdProvider) == null) return null;
  final all = await ref.watch(addressRepositoryProvider).list();
  return all.isEmpty ? null : all.first;
});

/// The courier's answer for a pincode, remembered while something shows it.
final pincodeInfoProvider = FutureProvider.autoDispose.family<PincodeInfo, String>(
  (ref, pincode) => ref.watch(addressRepositoryProvider).checkPincode(pincode),
);
