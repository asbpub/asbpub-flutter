import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';

enum ReaderThemeKind { light, sepia, dark }

enum ReaderFontKind { vazirmatn, arad, lotus, nazanin }

enum ReaderWidthKind { compact, standard, wide }

enum ReaderNavigationMode { vertical, horizontal }

enum ReaderPageSpread { single, double }

extension ReaderNavigationModeX on ReaderNavigationMode {
  String get label => switch (this) {
        ReaderNavigationMode.vertical => 'پیمایش عمودی',
        ReaderNavigationMode.horizontal => 'پیمایش افقی',
      };

  String get storageKey => name;

  static ReaderNavigationMode fromKey(String? key) {
    for (final v in ReaderNavigationMode.values) {
      if (v.name == key) return v;
    }
    return ReaderNavigationMode.vertical;
  }
}

extension ReaderPageSpreadX on ReaderPageSpread {
  String get label => switch (this) {
        ReaderPageSpread.single => 'تک‌صفحه',
        ReaderPageSpread.double => 'دوصفحه',
      };

  String get storageKey => name;

  static ReaderPageSpread fromKey(String? key) {
    for (final v in ReaderPageSpread.values) {
      if (v.name == key) return v;
    }
    return ReaderPageSpread.single;
  }
}

extension ReaderWidthKindX on ReaderWidthKind {
  String get label => switch (this) {
        ReaderWidthKind.compact => 'باریک',
        ReaderWidthKind.standard => 'معمولی',
        ReaderWidthKind.wide => 'عریض',
      };

  double get maxWidth => switch (this) {
        ReaderWidthKind.compact => 660.0,
        ReaderWidthKind.standard => 780.0,
        ReaderWidthKind.wide => 1020.0,
      };

  String get storageKey => name;

  static ReaderWidthKind fromKey(String? key) {
    for (final v in ReaderWidthKind.values) {
      if (v.name == key) return v;
    }
    return ReaderWidthKind.standard;
  }
}

extension ReaderFontKindX on ReaderFontKind {
  String get label => switch (this) {
        ReaderFontKind.vazirmatn => 'وزیرمتن',
        ReaderFontKind.arad => 'آراد',
        ReaderFontKind.lotus => 'لوتوس',
        ReaderFontKind.nazanin => 'نازنین',
      };

  String get fontFamily => switch (this) {
        ReaderFontKind.vazirmatn => AsbFonts.primary,
        ReaderFontKind.arad => AsbFonts.ui,
        ReaderFontKind.lotus => AsbFonts.lotus,
        ReaderFontKind.nazanin => AsbFonts.nazanin,
      };

  String get storageKey => name;

  double get readingScale => switch (this) {
        ReaderFontKind.vazirmatn => 1.0,
        ReaderFontKind.arad => 0.99,
        ReaderFontKind.lotus => 1.1,
        ReaderFontKind.nazanin => 1.12,
      };

  double get desktopLeading => switch (this) {
        ReaderFontKind.vazirmatn => 2.2,
        ReaderFontKind.arad => 2.15,
        ReaderFontKind.lotus => 1.95,
        ReaderFontKind.nazanin => 1.9,
      };

  double effectiveFontSize(double baseSize, {bool isMobile = true}) =>
      baseSize * readingScale * (isMobile ? 0.94 : 1.0);

  double effectiveLineHeight(double leadingScale, {bool isMobile = true}) =>
      isMobile
          ? math.max(1.7, 1.95 * leadingScale)
          : math.max(1.75, desktopLeading * leadingScale);

  static ReaderFontKind fromKey(String? key) {
    for (final v in ReaderFontKind.values) {
      if (v.name == key) return v;
    }
    return ReaderFontKind.vazirmatn;
  }
}

extension ReaderThemeKindX on ReaderThemeKind {
  Color get background => switch (this) {
        ReaderThemeKind.light => AsbColors.lightSurface,
        ReaderThemeKind.sepia => AsbColors.sepiaBody,
        ReaderThemeKind.dark => AsbColors.readerDarkBody,
      };

  Color get cardSurface => switch (this) {
        ReaderThemeKind.light => AsbColors.lightSurface,
        ReaderThemeKind.sepia => AsbColors.sepiaSurface,
        ReaderThemeKind.dark => AsbColors.darkSurface,
      };

  Color get border => switch (this) {
        ReaderThemeKind.light => AsbColors.lightBorder,
        ReaderThemeKind.sepia => AsbColors.sepiaBorder,
        ReaderThemeKind.dark => AsbColors.darkBorder,
      };

  Color get textPrimary => switch (this) {
        ReaderThemeKind.light => AsbColors.lightTextPrimary,
        ReaderThemeKind.sepia => AsbColors.sepiaTextPrimary,
        ReaderThemeKind.dark => AsbColors.darkTextPrimary,
      };

  Color get textSecondary => switch (this) {
        ReaderThemeKind.light => AsbColors.lightTextSecondary,
        ReaderThemeKind.sepia => AsbColors.sepiaTextSecondary,
        ReaderThemeKind.dark => AsbColors.darkTextSecondary,
      };

  Color get barBackground => switch (this) {
        ReaderThemeKind.light => const Color(0xFFF1EAD8),
        ReaderThemeKind.sepia => const Color(0xFFDFD4B8),
        ReaderThemeKind.dark => const Color(0xFF1C1C1C),
      };

  Color get barBorder => switch (this) {
        ReaderThemeKind.light => const Color(0xFFDCD3BC),
        ReaderThemeKind.sepia => const Color(0xFFCCBC94),
        ReaderThemeKind.dark => const Color(0xFF2C2C2C),
      };

  Color get pillBg => this == ReaderThemeKind.dark
      ? const Color(0xFF444444)
      : const Color(0xFF222222);

  Color get sheetBorder => switch (this) {
        ReaderThemeKind.light => const Color(0xFFE6E2D6),
        ReaderThemeKind.sepia => AsbColors.sepiaBorder,
        ReaderThemeKind.dark => AsbColors.darkBorder,
      };

  double get watermarkOpacity => this == ReaderThemeKind.dark ? 0.03 : 0.015;

  static ReaderThemeKind fromKey(String? key) {
    if (key == 'night' || key == 'dark') return ReaderThemeKind.dark;
    if (key == 'sepia') return ReaderThemeKind.sepia;
    return ReaderThemeKind.light;
  }
}

enum ReaderBlockType {
  heading2,
  heading3,
  heading4,
  paragraph,
  blockquote,
  divider,
  horizontalRule,
  editorialNote,
  admonition,
  details,
  pullquote,
  poem,
  figure,
  listItem,
}

class ReaderInlineSpan {
  const ReaderInlineSpan({
    required this.start,
    required this.end,
    this.bold = false,
    this.italic = false,
    this.href,
    this.colorClass,
    this.isSceneStart = false,
    this.isDropCap = false,
    this.isMark = false,
    this.isStrike = false,
    this.isSub = false,
  });

  final int start;
  final int end;
  final bool bold;
  final bool italic;
  final String? href;
  final String? colorClass;
  final bool isSceneStart;
  final bool isDropCap;
  final bool isMark;
  final bool isStrike;
  final bool isSub;
}

class ReaderFootnoteRef {
  const ReaderFootnoteRef({
    required this.number,
    required this.id,
    required this.offset,
  });

  final int number;
  final String id;
  final int offset;
}

class ReaderBlock {
  const ReaderBlock({
    required this.id,
    required this.type,
    required this.plainText,
    this.inlineSpans = const [],
    this.footnoteRefs = const [],
    this.indentFirstLine = false,
    this.imageUrl = '',
    this.imageAlt = '',
    this.listMarker = '',
    this.isLtr = false,
    this.isFirstProseParagraph = false,
    this.isSceneStartParagraph = false,
    this.isColophon = false,
    this.isSmall = false,
    this.tightTop = false,
    this.afterColophon = false,
    this.boxTitle,
    this.boxTone,
    this.colorClass,
    this.textAlign,
  });

  final String id;
  final ReaderBlockType type;
  final String plainText;
  final List<ReaderInlineSpan> inlineSpans;
  final List<ReaderFootnoteRef> footnoteRefs;
  final bool indentFirstLine;
  final String imageUrl;
  final String imageAlt;
  final String listMarker;
  final bool isLtr;
  final bool isFirstProseParagraph;
  final bool isSceneStartParagraph;
  final bool isColophon;
  final bool isSmall;
  final bool tightTop;
  final bool afterColophon;
  final String? boxTitle;
  final String? boxTone;
  final String? colorClass;
  final TextAlign? textAlign;

  bool get isHeading =>
      type == ReaderBlockType.heading2 ||
      type == ReaderBlockType.heading3 ||
      type == ReaderBlockType.heading4;
}

class ReaderFootnote {
  const ReaderFootnote({
    required this.number,
    required this.id,
    required this.text,
    this.inlineSpans = const [],
    this.isTitleNote = false,
  });

  final int number;
  final String id;
  final String text;
  final List<ReaderInlineSpan> inlineSpans;
  final bool isTitleNote;
}

class ReaderTocEntry {
  const ReaderTocEntry({
    required this.id,
    required this.level,
    required this.title,
    required this.blockIndex,
    this.isLocked = false,
  });

  final String id;
  final int level;
  final String title;
  final int blockIndex;
  final bool isLocked;
}

class ParsedReaderDocument {
  const ParsedReaderDocument({
    required this.blocks,
    required this.footnotes,
    required this.toc,
    this.sourcesStartBlockIndex,
  });

  final List<ReaderBlock> blocks;
  final List<ReaderFootnote> footnotes;
  final List<ReaderTocEntry> toc;
  final int? sourcesStartBlockIndex;
}

class ReaderHighlightItem {
  const ReaderHighlightItem({
    required this.id,
    this.remoteId,
    required this.contentSlug,
    required this.paragraphId,
    required this.startOffset,
    required this.endOffset,
    required this.selectedText,
    required this.color,
    required this.updatedAt,
  });

  final String id;
  final String? remoteId;
  final String contentSlug;
  final String paragraphId;
  final int startOffset;
  final int endOffset;
  final String selectedText;
  final String color; // yellow | red | blue | pink
  final DateTime updatedAt;

  Color highlightFill(ReaderThemeKind theme) {
    final isDark = theme == ReaderThemeKind.dark;
    return switch (color) {
      'red' => AsbColors.highlightRed.withValues(alpha: isDark ? 0.34 : 0.24),
      'blue' => AsbColors.highlightBlue.withValues(alpha: isDark ? 0.34 : 0.24),
      'pink' => AsbColors.highlightPink.withValues(alpha: isDark ? 0.28 : 0.16),
      _ => AsbColors.ochre.withValues(alpha: isDark ? 0.34 : 0.25),
    };
  }

  Color get swatchColor => switch (color) {
        'red' => AsbColors.highlightRed,
        'blue' => AsbColors.highlightBlue,
        'pink' => AsbColors.highlightPink,
        _ => AsbColors.ochre,
      };
}

class ReaderNoteItem {
  const ReaderNoteItem({
    required this.id,
    this.remoteId,
    required this.contentSlug,
    required this.paragraphId,
    this.startOffset,
    this.endOffset,
    this.selectedText = '',
    required this.noteText,
    required this.updatedAt,
  });

  final String id;
  final String? remoteId;
  final String contentSlug;
  final String paragraphId;
  final int? startOffset;
  final int? endOffset;
  final String selectedText;
  final String noteText;
  final DateTime updatedAt;
}

class ReaderBookmarkItem {
  const ReaderBookmarkItem({
    required this.id,
    this.remoteId,
    required this.contentSlug,
    required this.paragraphId,
    this.snippet = '',
    required this.updatedAt,
  });

  final String id;
  final String? remoteId;
  final String contentSlug;
  final String paragraphId;
  final String snippet;
  final DateTime updatedAt;
}
