import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';

extension OpenOnce on BuildContext {
  /// Opens [location] on top, unless that page is already open further back:
  /// then it goes back to it instead. Round trips like post → cart → post →
  /// cart don't pile up copies, so Back always reaches the feed in a few taps.
  void openOnce(String location) {
    final matches = GoRouter.of(this).routerDelegate.currentConfiguration.matches;
    final path = Uri.parse(location).path;
    final at = matches.lastIndexWhere((m) => m is ImperativeRouteMatch && m.matchedLocation == path);
    if (at == -1) {
      push(location);
      return;
    }
    // Full-screen pages live on the root navigator: pop the ones above the open copy
    var above = matches.length - 1 - at;
    if (above > 0) Navigator.of(this, rootNavigator: true).popUntil((_) => above-- <= 0);
  }

  /// After publishing: land on the feed tab with the new post open on top,
  /// so Back from the post goes to the feed (not an empty screen).
  void showNewPost(String postId) {
    final router = GoRouter.of(this);
    router.go(Routes.feed);
    WidgetsBinding.instance.addPostFrameCallback((_) => router.push(Routes.post(postId)));
  }
}
