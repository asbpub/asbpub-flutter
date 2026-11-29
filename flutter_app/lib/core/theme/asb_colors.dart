import 'package:flutter/material.dart';

/// Exact color tokens mirrored from css/src/01-tokens.css, 16-reader-core.css,
/// and verified against the mobile render of https://www.asbpub.ir.
class AsbColors {
  AsbColors._();

  // Brand & Accents
  static const Color accentOchre = Color(0xFFD49A00);
  static const Color accentOchreHover = Color(0xFFB8860B);
  static const Color accentGoldGlow = Color(0xFFF4CC5C);
  static const Color foldLight = Color(0xFF8A6400);
  static const Color foldDark = Color(0xFFF0C24A);

  static const Color charcoalDark = Color(0xFF151515);
  static const Color charcoalMain = Color(0xFF1A1A1A);
  static const Color charcoalLight = Color(0xFF2A2A2A);

  static const Color mountainBlue = Color(0xFF34AAE1);
  static const Color mountainRed = Color(0xFFD94848);
  static const Color brandPink = Color(0xFFE83E8C);

  // Light Mode Palette (exact mobile paper tones)
  static const Color lightBgBody = Color(0xFFF3EFE3);
  static const Color lightBgSurface = Color(0xFFFBF8F0);
  static const Color lightBgSurfaceHover = Color(0xFFEDE6D3);
  static const Color lightBorder = Color(0xFFDCD3BC);
  static const Color lightTextPrimary = Color(0xFF1A1A1A);
  static const Color lightTextSecondary = Color(0xFF555555);
  static const Color lightBadgeFreeText = Color(0xFF2E7D32);
  static const Color lightBadgeFreeBg = Color(0xFFE1EBDC);
  static const Color lightBadgeFreeBorder = Color(0x522E7D32);
  static const Color lightBadgeLoginText = Color(0xFF0277BD);
  static const Color lightBadgeLoginBg = Color(0xFFE1F5FE);
  static const Color lightBadgePaidText = Color(0xFF9C7200);
  static const Color lightBadgePaidBg = Color(0xFFF3E7C3);
  static const Color lightBadgePaidBorder = Color(0x66D49A00);

  // Dark Mode Palette
  static const Color darkBgBody = Color(0xFF121212);
  static const Color darkBgSurface = Color(0xFF1E1E1E);
  static const Color darkBgSurfaceHover = Color(0xFF2A2A2A);
  static const Color darkBorder = Color(0xFF333333);
  static const Color darkTextPrimary = Color(0xFFEAEAEA);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkBadgeFreeText = Color(0xFF81C784);
  static const Color darkBadgeFreeBg = Color(0x2E2E7D32);
  static const Color darkBadgeFreeBorder = Color(0x5581C784);
  static const Color darkBadgeLoginText = Color(0xFF4FC3F7);
  static const Color darkBadgeLoginBg = Color(0x330277BD);
  static const Color darkBadgePaidText = Color(0xFFFFD54F);
  static const Color darkBadgePaidBg = Color(0x2ED49A00);
  static const Color darkBadgePaidBorder = Color(0x66D49A00);

  // Hero & Dark Showcase Text
  static const Color heroCream = Color(0xFFEFE8D8);
  static const Color heroSummary = Color(0xFFC9C1AE);
  static const Color textMutedOnDark = Color(0xFFB0B0B0);

  // Reader Themes (ready for Phase 3 E-Reader)
  static const Color readerPaperBg = Color(0xFFFCFBF8);
  static const Color readerSepiaBg = Color(0xFFF0E6CF);
  static const Color readerSepiaBorder = Color(0xFFD4CBB8);
  static const Color readerNightBg = Color(0xFF1E1E1E);
}

/// Theme-aware semantic palette extension for widgets.
class AsbPalette extends ThemeExtension<AsbPalette> {
  const AsbPalette({
    required this.bgBody,
    required this.bgSurface,
    required this.bgSurfaceHover,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.foldAccent,
    required this.badgeFreeText,
    required this.badgeFreeBg,
    required this.badgeFreeBorder,
    required this.badgePaidText,
    required this.badgePaidBg,
    required this.badgePaidBorder,
    required this.headerBg,
    required this.headerBorder,
  });

  final Color bgBody;
  final Color bgSurface;
  final Color bgSurfaceHover;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color foldAccent;
  final Color badgeFreeText;
  final Color badgeFreeBg;
  final Color badgeFreeBorder;
  final Color badgePaidText;
  final Color badgePaidBg;
  final Color badgePaidBorder;
  final Color headerBg;
  final Color headerBorder;

  static const AsbPalette light = AsbPalette(
    bgBody: AsbColors.lightBgBody,
    bgSurface: AsbColors.lightBgSurface,
    bgSurfaceHover: AsbColors.lightBgSurfaceHover,
    border: AsbColors.lightBorder,
    textPrimary: AsbColors.lightTextPrimary,
    textSecondary: AsbColors.lightTextSecondary,
    foldAccent: AsbColors.foldLight,
    badgeFreeText: AsbColors.lightBadgeFreeText,
    badgeFreeBg: AsbColors.lightBadgeFreeBg,
    badgeFreeBorder: AsbColors.lightBadgeFreeBorder,
    badgePaidText: AsbColors.lightBadgePaidText,
    badgePaidBg: AsbColors.lightBadgePaidBg,
    badgePaidBorder: AsbColors.lightBadgePaidBorder,
    headerBg: AsbColors.lightBgSurface,
    headerBorder: AsbColors.lightBorder,
  );

  static const AsbPalette dark = AsbPalette(
    bgBody: AsbColors.darkBgBody,
    bgSurface: AsbColors.darkBgSurface,
    bgSurfaceHover: AsbColors.darkBgSurfaceHover,
    border: AsbColors.darkBorder,
    textPrimary: AsbColors.darkTextPrimary,
    textSecondary: AsbColors.darkTextSecondary,
    foldAccent: AsbColors.foldDark,
    badgeFreeText: AsbColors.darkBadgeFreeText,
    badgeFreeBg: AsbColors.darkBadgeFreeBg,
    badgeFreeBorder: AsbColors.darkBadgeFreeBorder,
    badgePaidText: AsbColors.darkBadgePaidText,
    badgePaidBg: AsbColors.darkBadgePaidBg,
    badgePaidBorder: AsbColors.darkBadgePaidBorder,
    headerBg: AsbColors.charcoalMain,
    headerBorder: AsbColors.darkBorder,
  );

  @override
  AsbPalette copyWith({
    Color? bgBody,
    Color? bgSurface,
    Color? bgSurfaceHover,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? foldAccent,
    Color? badgeFreeText,
    Color? badgeFreeBg,
    Color? badgeFreeBorder,
    Color? badgePaidText,
    Color? badgePaidBg,
    Color? badgePaidBorder,
    Color? headerBg,
    Color? headerBorder,
  }) {
    return AsbPalette(
      bgBody: bgBody ?? this.bgBody,
      bgSurface: bgSurface ?? this.bgSurface,
      bgSurfaceHover: bgSurfaceHover ?? this.bgSurfaceHover,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      foldAccent: foldAccent ?? this.foldAccent,
      badgeFreeText: badgeFreeText ?? this.badgeFreeText,
      badgeFreeBg: badgeFreeBg ?? this.badgeFreeBg,
      badgeFreeBorder: badgeFreeBorder ?? this.badgeFreeBorder,
      badgePaidText: badgePaidText ?? this.badgePaidText,
      badgePaidBg: badgePaidBg ?? this.badgePaidBg,
      badgePaidBorder: badgePaidBorder ?? this.badgePaidBorder,
      headerBg: headerBg ?? this.headerBg,
      headerBorder: headerBorder ?? this.headerBorder,
    );
  }

  @override
  AsbPalette lerp(ThemeExtension<AsbPalette>? other, double t) {
    if (other is! AsbPalette) return this;
    return AsbPalette(
      bgBody: Color.lerp(bgBody, other.bgBody, t) ?? bgBody,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t) ?? bgSurface,
      bgSurfaceHover:
          Color.lerp(bgSurfaceHover, other.bgSurfaceHover, t) ?? bgSurfaceHover,
      border: Color.lerp(border, other.border, t) ?? border,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      foldAccent: Color.lerp(foldAccent, other.foldAccent, t) ?? foldAccent,
      badgeFreeText:
          Color.lerp(badgeFreeText, other.badgeFreeText, t) ?? badgeFreeText,
      badgeFreeBg: Color.lerp(badgeFreeBg, other.badgeFreeBg, t) ?? badgeFreeBg,
      badgeFreeBorder:
          Color.lerp(badgeFreeBorder, other.badgeFreeBorder, t) ??
              badgeFreeBorder,
      badgePaidText:
          Color.lerp(badgePaidText, other.badgePaidText, t) ?? badgePaidText,
      badgePaidBg: Color.lerp(badgePaidBg, other.badgePaidBg, t) ?? badgePaidBg,
      badgePaidBorder:
          Color.lerp(badgePaidBorder, other.badgePaidBorder, t) ??
              badgePaidBorder,
      headerBg: Color.lerp(headerBg, other.headerBg, t) ?? headerBg,
      headerBorder:
          Color.lerp(headerBorder, other.headerBorder, t) ?? headerBorder,
    );
  }
}

extension AsbPaletteContext on BuildContext {
  AsbPalette get asb =>
      Theme.of(this).extension<AsbPalette>() ?? AsbPalette.light;
}
