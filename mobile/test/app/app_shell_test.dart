import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/app/app.dart';
import 'package:ortists/core/auth/session.dart';
import 'package:ortists/core/theme/ort_icons.dart';
import 'package:ortists/data/repositories/post_repository.dart';

import '../helpers/fakes.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          postRepositoryProvider.overrideWithValue(FakePostRepository()),
        ],
        child: const OrtistsApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('starts on the Feed tab with five bottom-nav destinations', (tester) async {
    await pumpApp(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Feed'), findsWidgets);
    expect(find.text('Artist 1'), findsOneWidget);
  });

  testWidgets('switching tabs shows that screen', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey(OrtGlyph.gallery)));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Gallery'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(OrtGlyph.profile)));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Profile'), findsOneWidget);
  });

  testWidgets('uses the website\'s warm near-black background', (tester) async {
    await pumpApp(tester);
    final theme = Theme.of(tester.element(find.byType(NavigationBar)));
    expect(theme.scaffoldBackgroundColor, const Color(0xFF161513)); // globals.css --bg
  });
}
