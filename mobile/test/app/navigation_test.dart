import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ortists/app/navigation.dart';

void main() {
  testWidgets('openOnce goes back to a page that is already open instead of stacking a copy', (tester) async {
    final router = GoRouter(
      initialLocation: '/feed',
      routes: [
        GoRoute(path: '/feed', builder: (_, _) => const Text('feed')),
        GoRoute(path: '/feed/:id', builder: (_, s) => Text('post ${s.pathParameters['id']}')),
        GoRoute(path: '/cart', builder: (_, _) => const Text('cart')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    int depth() => router.routerDelegate.currentConfiguration.matches.length;
    Future<void> open(String location) async {
      router.routerDelegate.navigatorKey.currentContext!.openOnce(location);
      await tester.pumpAndSettle();
    }

    await open('/feed/a'); // feed → post a
    await open('/cart'); // → cart
    expect(depth(), 3);

    await open('/feed/a'); // post a is already open underneath: back to it
    expect(find.text('post a'), findsOneWidget);
    expect(depth(), 2);

    await open('/cart');
    await open('/feed/b'); // a new post stacks normally
    expect(depth(), 4);
    await open('/cart'); // cart again: back to the one already open
    expect(find.text('cart'), findsOneWidget);
    expect(depth(), 3);

    await open('/cart'); // already on top: nothing happens
    expect(depth(), 3);
  });
}
