import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ortists/core/auth/session.dart';
import 'package:ortists/core/theme/app_theme.dart';
import 'package:ortists/core/widgets/image_viewer.dart';
import 'package:ortists/data/models/post.dart';
import 'package:ortists/data/models/profile.dart';
import 'package:ortists/data/repositories/post_repository.dart';
import 'package:ortists/data/repositories/profile_repository.dart';
import 'package:ortists/features/feed/screens/post_detail_screen.dart';
import 'package:ortists/features/feed/wall_preview.dart';
import 'package:ortists/features/hiring/widgets/conversation_panel.dart';

import '../helpers/fakes.dart';

// Network pictures never finish loading in tests, so step frames instead of settling
Future<void> _frames(WidgetTester tester, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

// The post page uses the app router (Back, opening profiles)
Widget _postApp() => MaterialApp.router(
  theme: buildAppTheme(),
  routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const PostDetailScreen(postId: 'p1'))]),
);

void main() {
  testWidgets('the post page slides from the pictures straight on to the rooms', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadRooms); // read rooms.json before the fake clock takes over

    const post = Post(
      id: 'p1',
      userId: 'artist_1',
      authorName: 'Gaurav',
      title: 'The sunset',
      imageUrl: 'https://x/sunset.jpg',
      galleryUrls: ['https://x/detail.jpg'],
      description: '{"_price":"₹6499","_dimensions":"24x36 in","_desc":"Oil"}',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository(profile: const Profile(clerkId: 'x'))),
          postRepositoryProvider.overrideWithValue(FakePostRepository(posts: [post])),
        ],
        child: _postApp(),
      ),
    );
    await _frames(tester);
    // the rooms list was loaded on the real clock, so let its callbacks run there
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await _frames(tester);

    // No button to find: 2 pictures + 3 rooms are all in the slider
    expect(find.byKey(const Key('view-on-wall')), findsNothing);
    expect(find.text('1 / 5'), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      // a bit over half a page, then let it snap fully into place
      await tester.drag(find.byKey(const Key('post-slides')), const Offset(-220, 0));
      await _frames(tester, 30);
    }
    expect(find.text('3 / 5'), findsOneWidget);
    expect(find.byType(WallPreview), findsWidgets);
    expect(find.textContaining('Shown at its real size, 24 × 36 in'), findsOneWidget);

    // Tapping the room opens it full screen, on that room
    await tester.tap(find.byKey(const Key('post-room-0')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await _frames(tester);
    expect(find.byType(ImageGalleryViewer), findsOneWidget);
    expect(find.textContaining('On the wall'), findsOneWidget);
  });

  testWidgets('the artist shows with their current profile, not the handle saved on the post', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const post = Post(
      id: 'p1',
      userId: 'artist_1',
      authorName: 'user_3LrS6bA',
      authorUsername: 'user_3LrS6bA',
      title: 'The sunset',
      imageUrl: 'https://x/sunset.jpg',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          profileRepositoryProvider.overrideWithValue(
            FakeProfileRepository(
              profile: const Profile(clerkId: 'artist_1', username: 'gauravchandrakar', displayName: 'Gaurav Chandrakar'),
            ),
          ),
          postRepositoryProvider.overrideWithValue(FakePostRepository(posts: [post])),
        ],
        child: _postApp(),
      ),
    );
    await _frames(tester);

    expect(tester.widget<Text>(find.byKey(const Key('artist-name'))).data, 'Gaurav Chandrakar');
    expect(tester.widget<Text>(find.byKey(const Key('artist-handle'))).data, '@gauravchandrakar');
    expect(find.text('@user_3LrS6bA'), findsNothing);
  });

  test('a closed chat says why it is closed', () {
    expect(lockedChatText('completed', isArtist: false), 'This project is completed, so messaging is closed');
    expect(lockedChatText('declined', isArtist: false), 'The artist declined this request');
    expect(lockedChatText('pending', isArtist: true), 'Accept this request to start messaging');
    expect(lockedChatText('pending', isArtist: false), 'Messaging is available once the artist accepts your request');
  });
}
