import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';

enum ReaderThemeKind { light, sepia, dark }

enum ReaderFontKind { vazirmatn, arad, lotus, nazanin }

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

  static ReaderFontKind fromKey(String? key) {
    for (final v in ReaderFontKind.values) {
      if (v.name == key) return v;
    }
    return ReaderFontKind.arad;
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
  });

  final int start;
  final int end;
  final bool bold;
  final bool italic;
  final String? href;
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
    this.isColophon = false,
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
  final bool isColophon;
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
  });

  final int number;
  final String id;
  final String text;
  final List<ReaderInlineSpan> inlineSpans;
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
  });

  final List<ReaderBlock> blocks;
  final List<ReaderFootnote> footnotes;
  final List<ReaderTocEntry> toc;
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
      _ => AsbColors.ochre.withValues(alpha: isDark ? 0.34 : 0.28),
    };
  }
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
