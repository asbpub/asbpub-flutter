import 'package:flutter/material.dart';

export 'asb_theme.dart' show AsbPalette, AsbThemeContext;

/// Design tokens mirrored 1:1 from `asbpub/css/src/01-tokens.css`.
abstract final class AsbFonts {
  static const String primary = 'Vazirmatn';
  static const String ui = 'Arad';
  static const String cardUi = 'AradCard';
  static const String reading = 'Arad';
  static const String display = 'Gandom';
  static const String brand = 'Gandom';
  static const String lotus = 'Lotus';
  static const String nazanin = 'Nazanin';
}

abstract final class AsbColors {
  // Brand accents & logo cream (`--bg-body` / `favicon-dark.svg`)
  static const Color brandCream = Color(0xFFF3EFE3);
  static const Color ochre = Color(0xFFD49A00);
  static const Color ochreHover = Color(0xFFB8860B);
  static const Color foldLight = Color(0xFF8A6400);
  static const Color foldDark = Color(0xFFF0C24A);

  // Highlight & annotation semantic colors
  static const Color highlightBlue = Color(0xFF34AAE1);
  static const Color highlightRed = Color(0xFFD94848);
  static const Color danger = Color(0xFFD94848);
  static const Color highlightPink = Color(0xFFE83E8C);

  // Light theme surfaces
  static const Color lightBody = Color(0xFFF3EFE3);
  static const Color lightSurface = Color(0xFFFBF8F0);
  static const Color lightSurfaceHover = Color(0xFFEDE6D3);
  static const Color lightBorder = Color(0xFFDCD3BC);
  static const Color lightTextPrimary = Color(0xFF1A1A1A);
  static const Color lightTextSecondary = Color(0xFF555555);
  static const Color lightGlassBg = Color(0x99FFFDF8);
  static const Color lightGlassBorder = Color(0xA6FFFFFF);

  // Dark theme surfaces
  static const Color darkBody = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkSurfaceHover = Color(0xFF2A2A2A);
  static const Color darkBorder = Color(0xFF333333);
  static const Color darkTextPrimary = Color(0xFFEAEAEA);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkGlassBg = Color(0x8C282828);
  static const Color darkGlassBorder = Color(0x14FFFFFF);

  // Reader sepia surfaces
  static const Color sepiaBody = Color(0xFFEAE1C9);
  static const Color sepiaSurface = Color(0xFFF4ECD8);
  static const Color sepiaBorder = Color(0xFFD5C7A3);
  static const Color sepiaTextPrimary = Color(0xFF2B2118);
  static const Color sepiaTextSecondary = Color(0xFF6A5844);

  // Reader dark (OLED-leaning)
  static const Color readerDarkBody = Color(0xFF111111);

  // Charcoal controls (floating reader pill, phone frames)
  static const Color charcoalDark = Color(0xFF151515);
  static const Color charcoalMain = Color(0xFF1A1A1A);
  static const Color charcoalLight = Color(0xFF2A2A2A);

  // Access badges
  static const Color badgeFreeLight = Color(0xFF2E7D32);
  static const Color badgeFreeBgLight = Color(0xFFE8F5E9);
  static const Color badgeLoginLight = Color(0xFF0277BD);
  static const Color badgeLoginBgLight = Color(0xFFE1F5FE);
  static const Color badgePaidLight = Color(0xFFD49A00);
  static const Color badgePaidBgLight = Color(0xFFFFF8E1);

  static const Color badgeFreeDark = Color(0xFF81C784);
  static const Color badgeFreeBgDark = Color(0x332E7D32);
  static const Color badgeLoginDark = Color(0xFF4FC3F7);
  static const Color badgeLoginBgDark = Color(0x330277BD);
  static const Color badgePaidDark = Color(0xFFFFD54F);
  static const Color badgePaidBgDark = Color(0x33D49A00);
}

abstract final class AsbSpacing {
  static const double radiusMd = 8.0;
  static const double radiusLg = 16.0;
  static const double bottomNavHeight = 64.0;
  /// Height the center raised horse search circle protrudes above the bottom nav bar.
  static const double bottomNavHorseCrest = 24.0;
  /// Standard bottom clearance for scrollable screens inside `AsbPersistentShell`
  /// (24px raised horse crest + 20px breathing air = 44px). Never add
  /// `bottomNavHeight` or `MediaQuery.paddingOf(context).bottom` here because
  /// `Scaffold.bottomNavigationBar` already reserves both.
  static const double screenBottomClearance = bottomNavHorseCrest + 20.0;
  static const double paraIndent = 40.0; // 2.5rem
  static const double bookCoverAspectRatio = 1529 / 2048;
}
