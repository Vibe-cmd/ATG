import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Text styles used across the app. Headlines are 800 with tight tracking,
/// body is 600, captions are 11 to 13 px.
abstract final class AtgText {
  static TextStyle headline(double size, {Color color = AtgColors.navy}) =>
      TextStyle(
        fontFamily: atgFontFamily,
        fontSize: size,
        height: 1.05,
        fontWeight: FontWeight.w800,
        letterSpacing: -size * 0.035,
        color: color,
      );

  static TextStyle title({double size = 20, Color color = AtgColors.navy}) =>
      TextStyle(
        fontFamily: atgFontFamily,
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: -size * 0.03,
        color: color,
      );

  static TextStyle body({double size = 14, Color color = AtgColors.ink}) =>
      TextStyle(
        fontFamily: atgFontFamily,
        fontSize: size,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: color,
      );

  static TextStyle caption({double size = 12, Color color = AtgColors.mute}) =>
      TextStyle(
        fontFamily: atgFontFamily,
        fontSize: size,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: color,
      );

  /// Small uppercase label, used on KV tiles and section captions.
  static TextStyle label({Color color = AtgColors.mute}) => TextStyle(
    fontFamily: atgFontFamily,
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    color: color,
  );
}

ThemeData buildAtgTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AtgColors.azure,
        brightness: Brightness.light,
      ).copyWith(
        primary: AtgColors.azure,
        onPrimary: Colors.white,
        secondary: AtgColors.violet,
        error: AtgColors.red,
        surface: AtgColors.sky,
        onSurface: AtgColors.ink,
      );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: atgFontFamily,
    scaffoldBackgroundColor: AtgColors.sky,
    splashFactory: InkRipple.splashFactory,
  );

  OutlineInputBorder border(Color color, [double width = 1.5]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AtgRadii.cardSm),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: atgFontFamily,
      bodyColor: AtgColors.ink,
      displayColor: AtgColors.navy,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AtgColors.navy,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.78),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      labelStyle: AtgText.caption(size: 14),
      hintStyle: AtgText.caption(size: 14),
      errorStyle: AtgText.caption(size: 12, color: AtgColors.red),
      border: border(Colors.white.withValues(alpha: 0.85)),
      enabledBorder: border(Colors.white.withValues(alpha: 0.85)),
      focusedBorder: border(AtgColors.azure, 2),
      errorBorder: border(AtgColors.red),
      focusedErrorBorder: border(AtgColors.red, 2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AtgColors.navy,
      contentTextStyle: AtgText.body(color: Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AtgRadii.cardSm),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      elevation: 0,
    ),
    dividerColor: Colors.white.withValues(alpha: 0.6),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AtgColors.azure
            : AtgColors.mute.withValues(alpha: 0.35),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}
