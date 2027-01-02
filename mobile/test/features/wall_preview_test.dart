import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/core/theme/app_theme.dart';
import 'package:ortists/features/gallery/widgets/wall_preview.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildAppTheme(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('a listed size shows the wall mockup with that size', (tester) async {
    await tester.pumpWidget(_app(const WallPreview(imageUrl: 'https://example.com/a.jpg', dimensions: '24x36 in')));
    expect(find.byKey(const Key('wall-preview')), findsOneWidget);
    expect(find.text('24 × 36 in · 61 × 91 cm'), findsOneWidget);
  });

  testWidgets('no mockup when the size cannot be read or there is no picture', (tester) async {
    await tester.pumpWidget(_app(const WallPreview(imageUrl: 'https://example.com/a.jpg', dimensions: 'large')));
    expect(find.byKey(const Key('wall-preview')), findsNothing);
    await tester.pumpWidget(_app(const WallPreview(imageUrl: '', dimensions: '24x36 in')));
    expect(find.byKey(const Key('wall-preview')), findsNothing);
  });
}
