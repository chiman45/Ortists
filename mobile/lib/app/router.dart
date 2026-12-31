import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/session.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/phone_screen.dart';
import '../features/auth/screens/welcome_screen.dart';
import '../features/feed/screens/feed_screen.dart';
import '../features/feed/screens/post_detail_screen.dart';
import '../features/search/screens/search_screen.dart';
import '../features/create/screens/create_post_screen.dart';
import '../features/create/screens/edit_post_screen.dart';
import '../features/gallery/screens/cart_screen.dart';
import '../features/gallery/screens/checkout_screen.dart';
import '../features/gallery/screens/gallery_screen.dart';
import '../features/gallery/screens/order_detail_screen.dart';
import '../features/gallery/screens/orders_screen.dart';
import '../features/hiring/screens/hiring_screen.dart';
import '../features/hiring/screens/project_screen.dart';
import '../features/notifications/screens/notifications_screen.dart';
import '../features/profile/screens/address_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/shell/app_shell.dart';

/// Route paths mirror the website where one exists, so shared links
/// (`ortist.art/feed/{id}`, `ortist.art/u/{username}`) map 1:1 later (P7-3).
abstract final class Routes {
  static const feed = '/feed';
  static const gallery = '/gallery';
  static const create = '/create';
  static const hiring = '/hiring';
  static const profile = '/profile';

  static const search = '/search';
  static const notifications = '/notifications';
  static const cart = '/cart';
  static const checkout = '/checkout';
  static const orders = '/orders';
  static const address = '/profile/address';

  /// A public profile, by username or Clerk id (same path as the website).
  static String user(String idOrUsername) => '/u/$idOrUsername';
  static String editPost(String id) => '/feed/$id/edit';
  static String project(String id) => '/hiring/projects/$id';

  /// One artwork — same path as the website, so shared links map 1:1.
  static String post(String id) => '/feed/$id';

  static const login = '/login';
  static const signUp = '/sign-up';

  /// Account set-up steps a signed-in user can't skip.
  static const welcome = '/welcome';
  static const phone = '/phone';
}

/// Where the user must be, given unfinished account steps. Null = no change.
String? gateRedirect(Session? session, String location) {
  final gate = session?.gate ?? Gate.none;
  final target = switch (gate) {
    Gate.agreements => Routes.welcome,
    Gate.phone => Routes.phone,
    Gate.none => null,
  };
  if (target != null) return location == target ? null : target;
  // Steps done (or signed out): leave the set-up screens
  if (location == Routes.welcome || location == Routes.phone) return Routes.feed;
  return null;
}

/// Shared website links can end in "/" (`ortist.art/u/asha/`): drop it so they match.
String? trailingSlashRedirect(Uri uri) {
  final path = uri.path;
  if (path.length <= 1 || !path.endsWith('/')) return null;
  return uri.replace(path: path.replaceFirst(RegExp(r'/+$'), '')).toString();
}

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run the redirect whenever the session changes
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.feed,
    refreshListenable: refresh,
    redirect: (context, state) =>
        trailingSlashRedirect(state.uri) ?? gateRedirect(ref.read(sessionProvider).value, state.matchedLocation),
    // A website link the app has no screen for (e.g. ortist.art/hiring/…/x): open the feed instead of an error
    onException: (_, _, router) => router.go(Routes.feed),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          _branch(Routes.feed, (_, _) => const FeedScreen()),
          _branch(Routes.gallery, (_, _) => const GalleryScreen()),
          _branch(Routes.create, (_, _) => const CreatePostScreen()),
          _branch(
            Routes.hiring,
            (_, state) => HiringScreen(
              // A new key per deep link so "?hire=<artist>" opens the form each time
              key: ValueKey(state.uri.query),
              hireArtistId: state.uri.queryParameters['hire'],
              tab: state.uri.queryParameters['tab'],
            ),
          ),
          _branch(Routes.profile, (_, _) => const ProfileScreen()),
        ],
      ),
      // Full-screen pages (no bottom tabs)
      GoRoute(
        path: '/feed/:id',
        builder: (_, state) => PostDetailScreen(postId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/feed/:id/edit',
        builder: (_, state) => EditPostScreen(postId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/u/:username',
        builder: (_, state) => ProfileScreen(username: state.pathParameters['username']),
      ),
      GoRoute(path: Routes.address, builder: (_, _) => const AddressScreen()),
      GoRoute(path: Routes.cart, builder: (_, _) => const CartScreen()),
      GoRoute(
        path: Routes.checkout,
        builder: (_, state) => CheckoutScreen(buyPostId: state.uri.queryParameters['buy']),
      ),
      GoRoute(path: Routes.orders, builder: (_, _) => const OrdersScreen()),
      GoRoute(
        path: '/orders/:id',
        builder: (_, state) => OrderDetailScreen(orderId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/hiring/projects/:id',
        builder: (_, state) => ProjectScreen(projectId: state.pathParameters['id']!),
      ),
      GoRoute(path: Routes.notifications, builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: Routes.search, builder: (_, _) => const SearchScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.signUp, builder: (_, _) => const LoginScreen(startWithSignUp: true)),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.phone, builder: (_, _) => const PhoneScreen()),
    ],
  );
});

StatefulShellBranch _branch(String path, GoRouterWidgetBuilder builder) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: builder)],
);
