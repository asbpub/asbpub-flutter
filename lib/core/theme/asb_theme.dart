import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/platform_utils.dart';
import 'asb_tokens.dart';

/// Semantic colors carried across Light, Dark, and Reader Sepia surfaces.
@immutable
class AsbPalette extends ThemeExtension<AsbPalette> {
  const AsbPalette({
    required this.body,
    required this.surface,
    required this.surfaceHover,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentHover,
    required this.foldForeground,
    required this.badgeFree,
    required this.badgeFreeBg,
    required this.badgeLogin,
    required this.badgeLoginBg,
    required this.badgePaid,
    required this.badgePaidBg,
    this.glassBg = AsbColors.lightGlassBg,
    this.glassBorder = AsbColors.lightGlassBorder,
  });

  final Color body;
  final Color surface;
  final Color surfaceHover;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color accentHover;
  final Color foldForeground;
  final Color badgeFree;
  final Color badgeFreeBg;
  final Color badgeLogin;
  final Color badgeLoginBg;
  final Color badgePaid;
  final Color badgePaidBg;
  final Color glassBg;
  final Color glassBorder;

  Color get surfaceAlt => surfaceHover;
  Color get textMain => textPrimary;
  Color get textMuted => textSecondary;

  static const AsbPalette light = AsbPalette(
    body: AsbColors.lightBody,
    surface: AsbColors.lightSurface,
    surfaceHover: AsbColors.lightSurfaceHover,
    border: AsbColors.lightBorder,
    textPrimary: AsbColors.lightTextPrimary,
    textSecondary: AsbColors.lightTextSecondary,
    accent: AsbColors.ochre,
    accentHover: AsbColors.ochreHover,
    foldForeground: AsbColors.foldLight,
    badgeFree: AsbColors.badgeFreeLight,
    badgeFreeBg: AsbColors.badgeFreeBgLight,
    badgeLogin: AsbColors.badgeLoginLight,
    badgeLoginBg: AsbColors.badgeLoginBgLight,
    badgePaid: AsbColors.badgePaidLight,
    badgePaidBg: AsbColors.badgePaidBgLight,
    glassBg: AsbColors.lightGlassBg,
    glassBorder: AsbColors.lightGlassBorder,
  );

  static const AsbPalette dark = AsbPalette(
    body: AsbColors.darkBody,
    surface: AsbColors.darkSurface,
    surfaceHover: AsbColors.darkSurfaceHover,
    border: AsbColors.darkBorder,
    textPrimary: AsbColors.darkTextPrimary,
    textSecondary: AsbColors.darkTextSecondary,
    accent: AsbColors.ochre,
    accentHover: AsbColors.ochreHover,
    foldForeground: AsbColors.foldDark,
    badgeFree: AsbColors.badgeFreeDark,
    badgeFreeBg: AsbColors.badgeFreeBgDark,
    badgeLogin: AsbColors.badgeLoginDark,
    badgeLoginBg: AsbColors.badgeLoginBgDark,
    badgePaid: AsbColors.badgePaidDark,
    badgePaidBg: AsbColors.badgePaidBgDark,
    glassBg: AsbColors.darkGlassBg,
    glassBorder: AsbColors.darkGlassBorder,
  );

  static const AsbPalette sepia = AsbPalette(
    body: AsbColors.sepiaBody,
    surface: AsbColors.sepiaSurface,
    surfaceHover: AsbColors.lightSurfaceHover,
    border: AsbColors.sepiaBorder,
    textPrimary: AsbColors.sepiaTextPrimary,
    textSecondary: AsbColors.sepiaTextSecondary,
    accent: AsbColors.ochre,
    accentHover: AsbColors.ochreHover,
    foldForeground: AsbColors.foldLight,
    badgeFree: AsbColors.badgeFreeLight,
    badgeFreeBg: AsbColors.badgeFreeBgLight,
    badgeLogin: AsbColors.badgeLoginLight,
    badgeLoginBg: AsbColors.badgeLoginBgLight,
    badgePaid: AsbColors.badgePaidLight,
    badgePaidBg: AsbColors.badgePaidBgLight,
    glassBg: AsbColors.lightGlassBg,
    glassBorder: AsbColors.lightGlassBorder,
  );

  @override
  AsbPalette copyWith({
    Color? body,
    Color? surface,
    Color? surfaceHover,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? accentHover,
    Color? foldForeground,
    Color? badgeFree,
    Color? badgeFreeBg,
    Color? badgeLogin,
    Color? badgeLoginBg,
    Color? badgePaid,
    Color? badgePaidBg,
    Color? glassBg,
    Color? glassBorder,
  }) {
    return AsbPalette(
      body: body ?? this.body,
      surface: surface ?? this.surface,
      surfaceHover: surfaceHover ?? this.surfaceHover,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      foldForeground: foldForeground ?? this.foldForeground,
      badgeFree: badgeFree ?? this.badgeFree,
      badgeFreeBg: badgeFreeBg ?? this.badgeFreeBg,
      badgeLogin: badgeLogin ?? this.badgeLogin,
      badgeLoginBg: badgeLoginBg ?? this.badgeLoginBg,
      badgePaid: badgePaid ?? this.badgePaid,
      badgePaidBg: badgePaidBg ?? this.badgePaidBg,
      glassBg: glassBg ?? this.glassBg,
      glassBorder: glassBorder ?? this.glassBorder,
    );
  }

  @override
  AsbPalette lerp(ThemeExtension<AsbPalette>? other, double t) {
    if (other is! AsbPalette) return this;
    return AsbPalette(
      body: Color.lerp(body, other.body, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHover: Color.lerp(surfaceHover, other.surfaceHover, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      foldForeground: Color.lerp(foldForeground, other.foldForeground, t)!,
      badgeFree: Color.lerp(badgeFree, other.badgeFree, t)!,
      badgeFreeBg: Color.lerp(badgeFreeBg, other.badgeFreeBg, t)!,
      badgeLogin: Color.lerp(badgeLogin, other.badgeLogin, t)!,
      badgeLoginBg: Color.lerp(badgeLoginBg, other.badgeLoginBg, t)!,
      badgePaid: Color.lerp(badgePaid, other.badgePaid, t)!,
      badgePaidBg: Color.lerp(badgePaidBg, other.badgePaidBg, t)!,
      glassBg: Color.lerp(glassBg, other.glassBg, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
    );
  }
}

abstract final class AsbTheme {
  static const MethodChannel _barsChannel =
      MethodChannel('ir.asbpub.app/system_bars');

  static SystemUiOverlayStyle overlayStyleFor(
    Color statusBarColor, {
    Color? navBarColor,
    required bool darkIcons,
    bool? darkNavIcons,
  }) {
    final resolvedNavColor = navBarColor ?? statusBarColor;
    final resolvedDarkNav = darkNavIcons ?? darkIcons;
    final statusBrightness = darkIcons ? Brightness.dark : Brightness.light;
    final navBrightness = resolvedDarkNav ? Brightness.dark : Brightness.light;
    final base = darkIcons
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;
    return base.copyWith(
      statusBarColor: statusBarColor,
      statusBarIconBrightness: statusBrightness,
      statusBarBrightness: darkIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: resolvedNavColor,
      systemNavigationBarIconBrightness: navBrightness,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    );
  }

  static Future<void> syncNativeNightMode(ThemeMode mode) async {
    if (!isAndroidNative) return;
    final modeStr = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    try {
      await _barsChannel.invokeMethod<void>('setAppNightMode', {
        'mode': modeStr,
      });
    } catch (_) {
      // Ignore in widget tests / non-Android embedders.
    }
  }

  static void applySystemBars(
    Color statusBarColor, {
    Color? navBarColor,
    required bool darkIcons,
    bool? darkNavIcons,
  }) {
    final resolvedNavColor = navBarColor ?? statusBarColor;
    final resolvedDarkNav = darkNavIcons ?? darkIcons;
    SystemChrome.setSystemUIOverlayStyle(
      overlayStyleFor(
        statusBarColor,
        navBarColor: resolvedNavColor,
        darkIcons: darkIcons,
        darkNavIcons: resolvedDarkNav,
      ),
    );
    _barsChannel
        .invokeMethod<void>('setBars', {
          'bgColor': resolvedNavColor.toARGB32(),
          'statusBarColor': statusBarColor.toARGB32(),
          'navBarColor': resolvedNavColor.toARGB32(),
          'darkIcons': resolvedDarkNav,
          'darkStatusIcons': darkIcons,
          'darkNavIcons': resolvedDarkNav,
        })
        .catchError((_) {});
  }

  static Future<void> setImmersive(bool on) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } catch (_) {
      // Ignore in widget tests / non-Android embedders.
    }
    try {
      await _barsChannel.invokeMethod<void>('setImmersive', {'on': on});
    } catch (_) {
      // Ignore in widget tests / non-Android embedders.
    }
  }

  static Future<void> setKeepScreenOn(bool on) async {
    try {
      await _barsChannel.invokeMethod<void>('setKeepScreenOn', {'on': on});
    } catch (_) {
      // Ignore in widget tests / non-Android embedders.
    }
  }

  static ThemeData light() => _build(Brightness.light, AsbPalette.light);
  static ThemeData sepia() => _build(Brightness.light, AsbPalette.sepia);
  static ThemeData dark() => _build(Brightness.dark, AsbPalette.dark);

  static ThemeData _build(Brightness brightness, AsbPalette palette) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: palette.accent,
      onPrimary: isDark ? AsbColors.charcoalDark : Colors.white,
      secondary: palette.accentHover,
      onSecondary: Colors.white,
      error: AsbColors.highlightRed,
      onError: Colors.white,
      surface: palette.surface,
      onSurface: palette.textPrimary,
      onSurfaceVariant: palette.textSecondary,
      outline: palette.border,
    );

    final textTheme = TextTheme(
      displayLarge: TextStyle(
        fontFamily: AsbFonts.display,
        fontWeight: FontWeight.w400,
        color: palette.textPrimary,
      ),
      headlineMedium: TextStyle(
        fontFamily: AsbFonts.ui,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: AsbFonts.ui,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: AsbFonts.primary,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontFamily: AsbFonts.primary,
        fontWeight: FontWeight.w400,
        color: palette.textPrimary,
        height: 1.9,
      ),
      bodyMedium: TextStyle(
        fontFamily: AsbFonts.primary,
        fontWeight: FontWeight.w400,
        color: palette.textSecondary,
        height: 1.75,
      ),
      labelLarge: TextStyle(
        fontFamily: AsbFonts.ui,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: AsbFonts.ui,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
    );

    final clickableCursor = WidgetStateProperty.resolveWith<MouseCursor?>(
      (states) => states.contains(WidgetState.disabled)
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.body,
      fontFamily: AsbFonts.primary,
      textTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.windows: _AsbDesktopPageTransitionsBuilder(),
          TargetPlatform.macOS: _AsbDesktopPageTransitionsBuilder(),
          TargetPlatform.linux: _AsbDesktopPageTransitionsBuilder(),
        },
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      popupMenuTheme: PopupMenuThemeData(mouseCursor: clickableCursor),
      checkboxTheme: CheckboxThemeData(mouseCursor: clickableCursor),
      radioTheme: RadioThemeData(mouseCursor: clickableCursor),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(mouseCursor: clickableCursor),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(
          fontFamily: AsbFonts.primary,
          color: palette.textSecondary.withValues(alpha: 0.68),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.body,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: isDark
            ? overlayStyleFor(
                AsbColors.darkBody,
                navBarColor: AsbColors.darkBody,
                darkIcons: false,
              )
            : overlayStyleFor(
                AsbColors.lightBody,
                navBarColor: AsbColors.lightBody,
                darkIcons: true,
              ),
        titleTextStyle: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
          side: BorderSide(color: palette.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        backgroundColor:
            isDark ? const Color(0xFF2B2823) : const Color(0xFF1F1C18),
        contentTextStyle: const TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 13.5,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 6,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return 8.5;
          }
          return 6.0;
        }),
        radius: const Radius.circular(999),
        crossAxisMargin: 2.5,
        mainAxisMargin: 4.0,
        trackVisibility: const WidgetStatePropertyAll<bool>(false),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged)) {
            return AsbColors.ochre.withValues(alpha: 0.90);
          }
          if (states.contains(WidgetState.hovered)) {
            return AsbColors.ochre.withValues(alpha: 0.72);
          }
          return isDark
              ? const Color(0xFFB88A1E).withValues(alpha: 0.42)
              : AsbColors.ochreHover.withValues(alpha: 0.36);
        }),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 650),
        showDuration: const Duration(seconds: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        verticalOffset: 10,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF26231F) : const Color(0xFF1F1C18),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark
                ? const Color(0xFF3E382E)
                : const Color(0xFF3A342B),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        textStyle: const TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Color(0xFFF3EFE3),
        ),
      ),
      extensions: [palette],
    );
  }
}

extension AsbThemeContext on BuildContext {
  AsbPalette get asb =>
      Theme.of(this).extension<AsbPalette>() ?? AsbPalette.light;
}

/// Keeps desktop vertical scrollbars strictly tangent to a rounded container's
/// corners by setting `mainAxisMargin` equal to the corner [radius].
class AsbRoundedScrollbarScope extends StatelessWidget {
  const AsbRoundedScrollbarScope({
    super.key,
    required this.radius,
    required this.child,
    this.crossAxisMargin = 4.5,
  });

  final double radius;
  final double crossAxisMargin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final isDark = baseTheme.brightness == Brightness.dark;
    return Theme(
      data: baseTheme.copyWith(
        scrollbarTheme: baseTheme.scrollbarTheme.copyWith(
          thickness: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)) {
              return 6.5;
            }
            return 4.5;
          }),
          radius: const Radius.circular(999),
          crossAxisMargin: crossAxisMargin,
          mainAxisMargin: radius,
          trackVisibility: const WidgetStatePropertyAll<bool>(false),
          thumbColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.dragged)) {
              return AsbColors.ochre.withValues(alpha: 0.90);
            }
            if (states.contains(WidgetState.hovered)) {
              return AsbColors.ochre.withValues(alpha: 0.72);
            }
            return isDark
                ? const Color(0xFFB88A1E).withValues(alpha: 0.45)
                : AsbColors.ochreHover.withValues(alpha: 0.40);
          }),
        ),
      ),
      child: child,
    );
  }
}

class _AsbDesktopPageTransitionsBuilder extends PageTransitionsBuilder {
  const _AsbDesktopPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.014),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Keeps the screen awake during active reading and automatically releases
/// after [idleTimeout] of inactivity (no scroll/tap) so battery never drains
/// overnight if the reader falls asleep.
class AsbKeepAwakeGuard {
  AsbKeepAwakeGuard({
    this.idleTimeout = const Duration(minutes: 5),
    Future<void> Function(bool on)? onToggle,
  }) : _onToggle = onToggle ?? AsbTheme.setKeepScreenOn;

  final Duration idleTimeout;
  final Future<void> Function(bool on) _onToggle;

  Timer? _idleTimer;
  bool _active = false;
  bool _disposed = false;

  bool get isActive => _active;

  void touch() {
    if (_disposed) return;
    if (!_active) {
      _active = true;
      unawaited(_onToggle(true));
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(idleTimeout, pause);
  }

  void pause() {
    _idleTimer?.cancel();
    _idleTimer = null;
    if (_active) {
      _active = false;
      unawaited(_onToggle(false));
    }
  }

  void dispose() {
    _disposed = true;
    pause();
  }
}
