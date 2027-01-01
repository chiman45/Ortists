import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import 'router.dart';
import 'splash.dart';

class OrtistsApp extends ConsumerWidget {
  const OrtistsApp({super.key, this.googleFonts = true, this.splash = true});

  /// Off in widget tests (no network for font downloads).
  final bool googleFonts;

  /// The opening logo animation on a cold start.
  final bool splash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Ortists',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(googleFonts: googleFonts),
      darkTheme: buildAppTheme(googleFonts: googleFonts),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => SplashOverlay(enabled: splash, child: child ?? const SizedBox.shrink()),
    );
  }
}
