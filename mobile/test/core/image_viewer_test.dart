import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/core/theme/app_theme.dart';
import 'package:ortists/core/theme/skeleton.dart';
import 'package:ortists/core/widgets/image_viewer.dart';

Widget _app(Widget child) => MaterialApp(theme: buildAppTheme(googleFonts: false), home: child);

// Network pictures never finish loading in tests, so step frames instead of settling
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

double _scale(WidgetTester tester) =>
    tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value.getMaxScaleOnAxis();

void main() {
  group('image viewer', () {
    testWidgets('swipes between pictures and shows which one is open', (tester) async {
      await tester.pumpWidget(_app(const ImageGalleryViewer(urls: ['https://x/a.jpg', 'https://x/b.jpg'], title: 'Art')));
      expect(find.text('Art  ·  1 / 2'), findsOneWidget);

      await tester.fling(find.byKey(const Key('image-viewer')), const Offset(-400, 0), 1500);
      await _frames(tester);
      expect(find.text('Art  ·  2 / 2'), findsOneWidget);
    });

    testWidgets('double tap zooms in and stops paging; double tap again zooms out', (tester) async {
      await tester.pumpWidget(_app(const ImageGalleryViewer(urls: ['https://x/a.jpg', 'https://x/b.jpg'])));
      final page = find.byKey(const Key('image-viewer'));

      Future<void> doubleTap() async {
        await tester.tap(page);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(page);
        await _frames(tester);
      }

      await doubleTap();
      expect(_scale(tester), closeTo(2.5, 0.01));
      expect(tester.widget<PageView>(page).physics, isA<NeverScrollableScrollPhysics>());

      await doubleTap();
      expect(_scale(tester), closeTo(1, 0.01));
      expect(tester.widget<PageView>(page).physics, isA<PageScrollPhysics>());
    });

    testWidgets('a single picture has no counter', (tester) async {
      await tester.pumpWidget(_app(const ImageGalleryViewer(urls: ['https://x/a.jpg'], title: 'Reference 1')));
      expect(find.text('Reference 1'), findsOneWidget);
    });
  });

  group('skeletons', () {
    testWidgets('shimmer while loading, and hold still when motion is reduced', (tester) async {
      await tester.pumpWidget(_app(const Scaffold(body: FeedSkeleton())));
      expect(find.byType(Shimmer), findsWidgets);
      expect(find.bySemanticsLabel('Loading'), findsWidgets);
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(
        _app(const MediaQuery(data: MediaQueryData(disableAnimations: true), child: Scaffold(body: FeedSkeleton()))),
      );
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
