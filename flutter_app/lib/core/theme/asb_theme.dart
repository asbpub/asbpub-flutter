import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'asb_colors.dart';

/// Manages Light/Dark theme persistence across launches.
class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initialMode = ThemeMode.light})
      : _themeMode = initialMode;

  static const String _prefKey = 'asb_theme_mode';

  ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  Future<void> loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        _themeMode = ThemeMode.dark;
        notifyListeners();
      } else if (saved == 'light') {
        _themeMode = ThemeMode.light;
        notifyListeners();
      }
    } catch (_) {
      // Keep default light editorial paper theme if storage is unavailable.
    }
  }

  Future<void> toggleTheme() async {
    _themeMode =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        _themeMode == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // Non-fatal persistence error.
    }
  }
}

/// Builds Light and Dark Material 3 ThemeData faithful to Asb Publishing tokens.
class AsbTheme {
  AsbTheme._();

  static const String fontBody = 'Vazirmatn';
  static const String fontUi = 'Arad';
  static const String fontDisplay = 'Gandom';
  static const String fontLotus = 'Lotus';
  static const String fontNazanin = 'Nazanin';

  static ThemeData light() => _build(isDark: false);
  static ThemeData dark() => _build(isDark: true);

  static ThemeData _build({required bool isDark}) {
    final palette = isDark ? AsbPalette.dark : AsbPalette.light;
    final brightness = isDark ? Brightness.dark : Brightness.light;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: AsbColors.accentOchre,
      onPrimary: Colors.white,
      secondary: AsbColors.charcoalMain,
      onSecondary: Colors.white,
      error: AsbColors.mountainRed,
      onError: Colors.white,
      surface: palette.bgSurface,
      onSurface: palette.textPrimary,
      outline: palette.border,
    );

    final baseTextTheme = TextTheme(
      displaySmall: TextStyle(
        fontFamily: fontDisplay,
        fontSize: 28,
        height: 1.35,
        color: palette.textPrimary,
      ),
      headlineMedium: TextStyle(
        fontFamily: fontDisplay,
        fontSize: 22,
        height: 1.4,
        color: palette.textPrimary,
      ),
      headlineSmall: TextStyle(
        fontFamily: fontUi,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        height: 1.45,
        color: palette.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: fontUi,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.45,
        color: palette.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: fontBody,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.5,
        color: palette.textPrimary,
      ),
      titleSmall: TextStyle(
        fontFamily: fontBody,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.5,
        color: palette.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontBody,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.8,
        color: palette.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontBody,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.7,
        color: palette.textSecondary,
      ),
      bodySmall: TextStyle(
        fontFamily: fontBody,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.6,
        color: palette.textSecondary,
      ),
      labelLarge: TextStyle(
        fontFamily: fontUi,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: fontBody,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      labelSmall: TextStyle(
        fontFamily: fontBody,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontBody,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.bgBody,
      dividerColor: palette.border,
      textTheme: baseTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.headerBg,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        shape: Border(
          bottom: BorderSide(color: palette.headerBorder, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AsbColors.accentOchre,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(
            fontFamily: fontUi,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.border),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(
            fontFamily: fontUi,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.bgSurface,
        hintStyle: TextStyle(
          fontFamily: fontBody,
          fontSize: 13.5,
          color: palette.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AsbColors.accentOchre,
            width: 1.5,
          ),
        ),
      ),
      extensions: [palette],
    );
  }
}
