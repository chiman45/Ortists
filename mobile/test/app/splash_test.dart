import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/app/splash.dart';

Widget _app({bool enabled = true}) => MaterialApp(
  home: SplashOverlay(enabled: enabled, child: const Scaffold(body: Text('app'))),
);

void main() {
  testWidgets('plays over the app, then leaves it on its own', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('ART & ARTISTS COMMUNITY'), findsOneWidget);
    expect(find.text('app'), findsOneWidget); // loading underneath meanwhile

    await tester.pumpAndSettle();
    expect(find.text('ART & ARTISTS COMMUNITY'), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('a tap skips to the end', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(200, 300));
    await tester.pump(); // the skipped-to exit starts on this frame
    await tester.pump(const Duration(milliseconds: 450)); // the exit takes 400 ms
    await tester.pump();
    expect(find.text('ART & ARTISTS COMMUNITY'), findsNothing);
  });

  testWidgets('can be turned off', (tester) async {
    await tester.pumpWidget(_app(enabled: false));
    expect(find.text('ART & ARTISTS COMMUNITY'), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });
}
