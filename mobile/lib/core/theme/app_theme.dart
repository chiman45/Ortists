import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'ort_icons.dart';
import 'tokens.dart';

/// Dark theme only in v1 (matches the website default).
/// Archivo for everything, like the website (`DESIGN.md`: one grotesk, no serif in the UI).
/// Archivo is bundled (pubspec `fonts:`), so text never waits for a download.
ThemeData buildAppTheme() {
  const c = OrtistsColors.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Archivo',
    scaffoldBackgroundColor: c.bg,
    // Material widgets (switches, spinners, selection) take the neutral ink, not a colour
    colorScheme: ColorScheme.dark(
      primary: c.ink,
      onPrimary: c.onInk,
      secondary: c.accent,
      onSecondary: c.accentInk,
      surface: c.bg,
      surfaceContainerHighest: c.raised,
      error: c.danger,
      onSurface: c.text1,
      outline: c.borderCard,
    ),
    extensions: const [c],
  );

  final text = base.textTheme.apply(fontFamily: 'Archivo', bodyColor: c.text1, displayColor: c.text1);

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.input),
    borderSide: BorderSide(color: c.border),
  );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text1,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w500, letterSpacing: -0.1),
    ),
    dividerColor: c.border,
    // Every top bar's Back and Close use the Ortists icons
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const OrtIcon(OrtGlyph.back),
      closeButtonIconBuilder: (_) => const OrtIcon(OrtGlyph.close),
    ),
    // Pages slide in a short way while fading, and the page underneath eases
    // back, so moving between screens reads as one continuous surface.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.text2, circularTrackColor: Colors.transparent),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.text1,
      selectionColor: c.muted,
      selectionHandleColor: c.text2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.input,
      hintStyle: TextStyle(color: c.text5),
      labelStyle: TextStyle(color: c.text4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(borderSide: BorderSide(color: c.text4)),
      errorBorder: inputBorder.copyWith(borderSide: BorderSide(color: c.danger)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onInk : c.text4),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.ink : c.subtle),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.ink : c.borderCard,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.ink : null),
      checkColor: WidgetStatePropertyAll(c.onInk),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.ink : c.text5),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: c.ink, thumbColor: c.ink, inactiveTrackColor: c.muted),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bg,
      // No pill behind the icons (it showed behind the "+" button and hid the
      // selected icon): the selected tab is full ink, the others are dimmed.
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(size: 26, color: states.contains(WidgetState.selected) ? c.text1 : c.text5),
      ),
      labelTextStyle: WidgetStatePropertyAll(text.labelSmall),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.raised,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.raised,
      contentTextStyle: TextStyle(color: c.text1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
    ),
  );
}

/// Android page transition: the new page slides in from the right by a
/// fraction of the screen while fading in; the old page slides a little left
/// and dims. Going back plays it in reverse.
class SharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  const SharedAxisPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final incoming = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final outgoing = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-0.06, 0)).animate(outgoing),
      child: FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.6).animate(outgoing),
        child: SlideTransition(
          position: Tween(begin: const Offset(0.12, 0), end: Offset.zero).animate(incoming),
          child: FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.7, curve: Curves.easeOut)),
            // An opaque backdrop so the page underneath doesn't show through while fading
            child: ColoredBox(color: OrtistsColors.dark.bg, child: child),
          ),
        ),
      ),
    );
  }
}
