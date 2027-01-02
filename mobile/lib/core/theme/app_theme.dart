import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Dark theme only in v1: the website's default warm studio near-black.
/// Archivo everywhere (bundled, see pubspec); sizes follow [OrtistsType].
ThemeData buildAppTheme() {
  const c = OrtistsColors.dark;

  final text = TextTheme(
    displayLarge: OrtistsType.display,
    displayMedium: OrtistsType.h1,
    displaySmall: OrtistsType.h1,
    headlineLarge: OrtistsType.h1,
    headlineMedium: OrtistsType.h2,
    headlineSmall: OrtistsType.h2,
    titleLarge: OrtistsType.h3,
    titleMedium: OrtistsType.body.copyWith(fontWeight: FontWeight.w500, height: 1.4),
    titleSmall: OrtistsType.small.copyWith(fontWeight: FontWeight.w500),
    bodyLarge: OrtistsType.body,
    bodyMedium: OrtistsType.body,
    bodySmall: OrtistsType.small,
    labelLarge: OrtistsType.body.copyWith(fontWeight: FontWeight.w500, height: 1.2),
    labelMedium: OrtistsType.small.copyWith(fontWeight: FontWeight.w500),
    labelSmall: const TextStyle(fontSize: 11, height: 1.3, fontWeight: FontWeight.w500),
  ).apply(fontFamily: OrtistsType.family, bodyColor: c.text1, displayColor: c.text1);

  OutlineInputBorder field(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.ui),
    borderSide: BorderSide(color: color),
  );
  const uiShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.ui)));

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: OrtistsType.family,
    textTheme: text,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    dividerColor: c.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.hover,
    colorScheme: ColorScheme.dark(
      // No colour accent in the chrome: selection and focus use the ink.
      primary: c.text1,
      onPrimary: c.bg,
      secondary: c.text2,
      onSecondary: c.bg,
      surface: c.bg,
      onSurface: c.text1,
      onSurfaceVariant: c.text3,
      surfaceContainerLowest: c.bg,
      surfaceContainerLow: c.raised,
      surfaceContainer: c.raised,
      surfaceContainerHigh: c.raised,
      surfaceContainerHighest: c.raised,
      outline: c.borderCard,
      outlineVariant: c.border,
      error: c.danger,
      onError: c.text1,
    ),
    extensions: const [c],
    iconTheme: IconThemeData(color: c.icon, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text1,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.input,
      hintStyle: OrtistsType.body.copyWith(color: c.text6),
      labelStyle: OrtistsType.body.copyWith(color: c.text4),
      floatingLabelStyle: OrtistsType.small.copyWith(color: c.text3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: field(c.borderCard),
      enabledBorder: field(c.borderCard),
      focusedBorder: field(c.text4),
      errorBorder: field(c.danger),
      focusedErrorBorder: field(c.danger),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.text1,
      selectionColor: c.muted,
      selectionHandleColor: c.text1,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.text2,
        textStyle: OrtistsType.small.copyWith(fontWeight: FontWeight.w500),
        shape: uiShape,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.text2, linearTrackColor: c.muted),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall!.copyWith(color: s.contains(WidgetState.selected) ? c.text1 : c.text5),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? c.text1 : c.text5),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.raised,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.muted,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.card))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.raised,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.card))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      surfaceTintColor: Colors.transparent,
      shape: uiShape,
      textStyle: OrtistsType.small.copyWith(color: c.text1),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.raised,
      contentTextStyle: OrtistsType.small.copyWith(color: c.text1),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(Radii.ui)),
        side: BorderSide(color: c.borderCard),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.subtle,
      selectedColor: c.buyBg,
      side: BorderSide(color: c.border),
      shape: uiShape,
      labelStyle: OrtistsType.small.copyWith(color: c.text2, fontWeight: FontWeight.w500),
      secondaryLabelStyle: OrtistsType.small.copyWith(color: c.buyText, fontWeight: FontWeight.w500),
      showCheckmark: false,
    ),
  );
}
