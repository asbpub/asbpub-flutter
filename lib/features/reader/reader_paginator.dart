import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import 'reader_html_parser.dart';
import 'reader_models.dart';
import 'reader_settings_provider.dart';
import 'reader_touch_selection.dart';

enum ReaderPageEntryKind { cover, blockSlice, figurePage, footnotes, paywall, endSection }

class ReaderPageEntry {
  const ReaderPageEntry({
    required this.kind,
    this.blockIndex,
    this.block,
    this.startChar = 0,
    this.endChar = 0,
    this.isContinuation = false,
    this.isTail = true,
    this.estimatedHeight = 0.0,
    this.footnoteStart,
    this.footnoteEnd,
    this.showFootnotesHeading = true,
  });

  final ReaderPageEntryKind kind;
  final int? blockIndex;
  final ReaderBlock? block;
  final int startChar;
  final int endChar;
  final bool isContinuation;
  final bool isTail;
  final double estimatedHeight;
  final int? footnoteStart;
  final int? footnoteEnd;
  final bool showFootnotesHeading;
}

class ReaderPageData {
  const ReaderPageData({
    required this.pageIndex,
    required this.entries,
    required this.percent,
    this.lineHeightPx = 0.0,
    this.verticalSlack = 0.0,
  });

  final int pageIndex;
  final List<ReaderPageEntry> entries;
  final double percent;
  final double lineHeightPx;
  final double verticalSlack;

  bool get isCover =>
      entries.isNotEmpty && entries.first.kind == ReaderPageEntryKind.cover;

  bool get isFigurePage =>
      entries.length == 1 &&
      entries.first.kind == ReaderPageEntryKind.figurePage;

  bool get isEndOrPaywall =>
      entries.isNotEmpty &&
      entries.every((e) =>
          e.kind == ReaderPageEntryKind.endSection ||
          e.kind == ReaderPageEntryKind.paywall ||
          e.kind == ReaderPageEntryKind.footnotes);

  bool get hasFootnotesEntry =>
      entries.any((e) => e.kind == ReaderPageEntryKind.footnotes);

  bool get hasPaywallEntry =>
      entries.any((e) => e.kind == ReaderPageEntryKind.paywall);

  int? get firstBlockIndex {
    for (final e in entries) {
      if (e.blockIndex != null) return e.blockIndex;
    }
    return null;
  }

  ({String paragraphId, int blockIndex, int charOffset})? get firstProseAnchor {
    for (final e in entries) {
      if (e.kind == ReaderPageEntryKind.blockSlice &&
          e.block != null &&
          e.blockIndex != null &&
          e.block!.id.isNotEmpty) {
        return (
          paragraphId: e.block!.id,
          blockIndex: e.blockIndex!,
          charOffset: e.startChar,
        );
      }
    }
    return null;
  }

  String get primaryParagraphId {
    for (final e in entries) {
      final b = e.block;
      if (b != null && b.id.startsWith('p-') && !b.id.startsWith('p-auto-')) {
        return b.id;
      }
    }
    for (final e in entries) {
      final b = e.block;
      if (b != null && b.id.isNotEmpty) return b.id;
    }
    return '';
  }

  bool containsBlock(int blockIndex) =>
      entries.any((e) => e.blockIndex == blockIndex);
}

/// Ensures [offset] never lands inside a UTF-16 surrogate pair.
int _safeUtf16Boundary(String text, int offset, {bool roundDown = true}) {
  var o = offset.clamp(0, text.length);
  if (o > 0 && o < text.length) {
    final code = text.codeUnitAt(o);
    if (code >= 0xDC00 && code <= 0xDFFF) {
      final prev = text.codeUnitAt(o - 1);
      if (prev >= 0xD800 && prev <= 0xDBFF) {
        o = roundDown ? o - 1 : o + 1;
      }
    }
  }
  return o.clamp(0, text.length);
}

/// Slices a [ReaderBlock] strictly to `[startChar, endChar)` while remapping
/// inline spans and footnote offsets and suppressing first-line indent / drop
/// cap / scene-start emphasis on continuation slices.
ReaderBlock sliceReaderBlock(
  ReaderBlock block,
  int startChar,
  int endChar, {
  required bool isContinuation,
  bool isTail = true,
}) {
  final text = block.plainText;
  final s = _safeUtf16Boundary(text, startChar, roundDown: true);
  final e = _safeUtf16Boundary(text, endChar, roundDown: false).clamp(s, text.length);
  final slicedText = text.substring(s, e);
  final sliceLen = slicedText.length;

  final remappedSpans = <ReaderInlineSpan>[];
  for (final sp in block.inlineSpans) {
    if (sp.end <= s || sp.start >= e) continue;
    final ns = (sp.start - s).clamp(0, sliceLen);
    final ne = (sp.end - s).clamp(0, sliceLen);
    if (ne <= ns) continue;
    remappedSpans.add(
      ReaderInlineSpan(
        start: ns,
        end: ne,
        bold: sp.bold,
        italic: sp.italic,
        href: sp.href,
        colorClass: sp.colorClass,
        isSceneStart: isContinuation ? false : sp.isSceneStart,
        isDropCap: isContinuation ? false : sp.isDropCap,
        isMark: sp.isMark,
        isStrike: sp.isStrike,
        isSub: sp.isSub,
      ),
    );
  }

  final remappedFootnotes = <ReaderFootnoteRef>[];
  for (final fn in block.footnoteRefs) {
    final inSlice = isContinuation
        ? (fn.offset > s && fn.offset <= e)
        : (fn.offset >= s && fn.offset <= e);
    if (!inSlice) continue;
    remappedFootnotes.add(
      ReaderFootnoteRef(
        number: fn.number,
        id: fn.id,
        offset: (fn.offset - s).clamp(0, sliceLen),
      ),
    );
  }

  return ReaderBlock(
    id: block.id,
    type: block.type,
    plainText: slicedText,
    inlineSpans: remappedSpans,
    footnoteRefs: remappedFootnotes,
    indentFirstLine: isContinuation ? false : block.indentFirstLine,
    imageUrl: block.imageUrl,
    imageAlt: block.imageAlt,
    listMarker: isContinuation ? '' : block.listMarker,
    isLtr: block.isLtr,
    isFirstProseParagraph: isContinuation ? false : block.isFirstProseParagraph,
    isSceneStartParagraph: isContinuation ? false : block.isSceneStartParagraph,
    isColophon: block.isColophon,
    isSmall: block.isSmall,
    tightTop: isContinuation ? true : block.tightTop,
    afterColophon: isContinuation ? false : block.afterColophon,
    boxTitle: isContinuation ? null : block.boxTitle,
    boxTone: block.boxTone,
    colorClass: block.colorClass,
    textAlign: block.textAlign,
  );
}

/// Remaps highlights intersecting `[startChar, endChar)` to slice-local offsets.
List<ReaderHighlightItem> sliceHighlightsForRange(
  List<ReaderHighlightItem> items,
  int startChar,
  int endChar,
) {
  if (items.isEmpty || endChar <= startChar) return const [];
  final out = <ReaderHighlightItem>[];
  for (final h in items) {
    if (h.endOffset <= startChar || h.startOffset >= endChar) continue;
    final ns = (h.startOffset - startChar).clamp(0, endChar - startChar);
    final ne = (h.endOffset - startChar).clamp(0, endChar - startChar);
    if (ne <= ns) continue;
    out.add(
      ReaderHighlightItem(
        id: h.id,
        remoteId: h.remoteId,
        contentSlug: h.contentSlug,
        paragraphId: h.paragraphId,
        startOffset: ns,
        endOffset: ne,
        selectedText: h.selectedText,
        color: h.color,
        updatedAt: h.updatedAt,
      ),
    );
  }
  return out;
}

/// Remaps notes intersecting `[startChar, endChar)` to slice-local offsets.
/// Full-block notes (null offsets) are emitted only on the first slice.
List<ReaderNoteItem> sliceNotesForRange(
  List<ReaderNoteItem> items,
  int startChar,
  int endChar, {
  bool isContinuation = false,
}) {
  if (items.isEmpty) return const [];
  final out = <ReaderNoteItem>[];
  for (final n in items) {
    if (n.startOffset == null || n.endOffset == null) {
      if (!isContinuation) out.add(n);
      continue;
    }
    if (n.endOffset! <= startChar || n.startOffset! >= endChar) continue;
    final ns = (n.startOffset! - startChar).clamp(0, endChar - startChar);
    final ne = (n.endOffset! - startChar).clamp(0, endChar - startChar);
    if (ne <= ns) continue;
    out.add(
      ReaderNoteItem(
        id: n.id,
        remoteId: n.remoteId,
        contentSlug: n.contentSlug,
        paragraphId: n.paragraphId,
        startOffset: ns,
        endOffset: ne,
        selectedText: n.selectedText,
        noteText: n.noteText,
        updatedAt: n.updatedAt,
      ),
    );
  }
  return out;
}

/// Finds the best page index for restoring or jumping to an anchor.
int findPageForAnchor(
  List<ReaderPageData> pages, {
  String? paragraphId,
  int? blockIndex,
  double? percent,
  int? charOffset,
}) {
  if (pages.isEmpty) return 0;

  if (blockIndex != null && blockIndex >= 0) {
    if (charOffset != null && charOffset >= 0) {
      for (final p in pages) {
        for (final e in p.entries) {
          if (e.blockIndex == blockIndex &&
              charOffset >= e.startChar &&
              (charOffset < e.endChar || e.isTail)) {
            return p.pageIndex;
          }
        }
      }
    }
    for (final p in pages) {
      if (p.containsBlock(blockIndex)) return p.pageIndex;
    }
  }

  if (paragraphId != null && paragraphId.isNotEmpty) {
    for (final p in pages) {
      for (final e in p.entries) {
        if (e.block?.id == paragraphId) return p.pageIndex;
      }
    }
  }

  if (percent != null && percent > 0.0) {
    final target = percent.clamp(0.0, 100.0);
    var bestIdx = 0;
    var bestDiff = double.infinity;
    for (final p in pages) {
      final diff = (p.percent - target).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestIdx = p.pageIndex;
      }
    }
    return bestIdx;
  }

  return 0;
}

/// Finds the footnotes page index if present.
int? findFootnotesPageIndex(List<ReaderPageData> pages) {
  for (final p in pages) {
    if (p.hasFootnotesEntry) return p.pageIndex;
  }
  return null;
}

/// Finds the paywall page index if present.
int? findPaywallPageIndex(List<ReaderPageData> pages) {
  for (final p in pages) {
    if (p.hasPaywallEntry) return p.pageIndex;
  }
  return null;
}

/// Deterministic line-level paginator matching `ReaderSelectableParagraph` and
/// `ReaderScreen._buildBlock` font metrics 1:1.
class ReaderPaginator {
  const ReaderPaginator._();

  static double _headingFontSize(ReaderBlockType type, double bodySize) =>
      switch (type) {
        ReaderBlockType.heading2 => bodySize * 1.24,
        ReaderBlockType.heading3 => bodySize * 1.12,
        _ => bodySize * 1.04,
      };

  static Color? _resolveColorClass(String? colorClass, ReaderThemeKind t) =>
      switch (colorClass) {
        'ochre' => AsbColors.ochre,
        'blue' => AsbColors.highlightBlue,
        'red' => AsbColors.highlightRed,
        'white' => Colors.white,
        'gray' => t.textSecondary,
        _ => null,
      };

  static TextStyle _baseStyleForBlock(
    ReaderBlock block,
    ReaderSettings settings,
    ReaderThemeKind theme, {
    required bool isMobile,
  }) {
    final effectiveSize =
        settings.font.effectiveFontSize(settings.fontSize, isMobile: isMobile);
    final effectiveHeight =
        settings.font.effectiveLineHeight(settings.lineHeight, isMobile: isMobile);

    if (block.isHeading) {
      return TextStyle(
        fontFamily: AsbFonts.display,
        fontSize: _headingFontSize(block.type, effectiveSize),
        fontWeight: FontWeight.w700,
        color: _resolveColorClass(block.colorClass, theme) ?? AsbColors.ochre,
        height: 1.6,
      );
    }
    if (block.type == ReaderBlockType.admonition ||
        block.type == ReaderBlockType.details) {
      return TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize * 0.94,
        height: effectiveHeight,
        color: theme.textPrimary,
      );
    }
    if (block.type == ReaderBlockType.pullquote) {
      return TextStyle(
        fontFamily: AsbFonts.display,
        fontSize: isMobile ? (effectiveSize + 1.0) : (effectiveSize + 4.5),
        fontWeight: FontWeight.w700,
        height: 1.8,
        color: theme.textPrimary,
      );
    }
    if (block.type == ReaderBlockType.listItem) {
      return TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize - 1,
        height: effectiveHeight,
        color: theme.textPrimary,
      );
    }

    var style = TextStyle(
      fontFamily: settings.font.fontFamily,
      fontSize: effectiveSize,
      height: effectiveHeight,
      color: _resolveColorClass(block.colorClass, theme) ?? theme.textPrimary,
    );
    if (block.isColophon) {
      style = style.copyWith(
        fontFamily: AsbFonts.ui,
        fontSize: effectiveSize * 0.80,
        height: 1.75,
        color: _resolveColorClass(block.colorClass, theme) ?? theme.textSecondary,
      );
    } else if (block.type == ReaderBlockType.editorialNote) {
      style = style.copyWith(
        fontFamily: AsbFonts.ui,
        fontSize: effectiveSize * 0.82,
        height: 1.95,
        fontStyle: FontStyle.italic,
        color: _resolveColorClass(block.colorClass, theme) ?? theme.textSecondary,
      );
    } else if (block.isSmall) {
      style = style.copyWith(
        fontSize: effectiveSize * 0.82,
        height: 1.9,
        color: _resolveColorClass(block.colorClass, theme) ?? theme.textSecondary,
      );
    }
    return style;
  }

  static TextAlign _textAlignForBlock(ReaderBlock block) {
    if (block.type == ReaderBlockType.pullquote ||
        block.type == ReaderBlockType.poem) {
      return TextAlign.center;
    }
    if (block.isHeading || block.type == ReaderBlockType.listItem) {
      return TextAlign.start;
    }
    return block.textAlign ??
        (block.isColophon
            ? TextAlign.end
            : (block.type == ReaderBlockType.editorialNote
                ? TextAlign.start
                : TextAlign.justify));
  }

  static ({double top, double bottom}) _verticalMarginsForBlock(
    ReaderBlock block, {
    required bool isMobile,
    bool isContinuation = false,
    bool isTail = true,
    bool isAtPageTop = false,
  }) {
    if (block.type == ReaderBlockType.divider ||
        block.type == ReaderBlockType.horizontalRule) {
      return (top: 0.0, bottom: 0.0);
    }
    if (block.isHeading) {
      return (top: isAtPageTop ? 12.0 : 24.0, bottom: 12.0);
    }
    if (block.type == ReaderBlockType.figure) {
      return (top: 16.0, bottom: 16.0);
    }
    if (block.type == ReaderBlockType.admonition ||
        block.type == ReaderBlockType.details) {
      return (top: 16.0, bottom: 16.0);
    }
    if (block.type == ReaderBlockType.pullquote) {
      return (top: 24.0, bottom: 24.0);
    }
    if (block.type == ReaderBlockType.poem) {
      return (top: 18.0, bottom: 18.0);
    }
    if (block.type == ReaderBlockType.listItem) {
      return (top: 0.0, bottom: 8.0);
    }
    if (block.type == ReaderBlockType.blockquote) {
      return (
        top: isContinuation ? 4.0 : 12.0,
        bottom: isTail ? 22.0 : 4.0,
      );
    }
    if (block.type == ReaderBlockType.editorialNote) {
      return (
        top: isContinuation ? 4.0 : 26.0,
        bottom: isTail ? 10.0 : 0.0,
      );
    }
    final top = block.isColophon
        ? (block.tightTop ? 2.0 : 34.0)
        : (block.afterColophon && !isContinuation
            ? (isMobile ? 22.0 : 28.0)
            : 0.0);
    final bottom = block.isColophon ? 2.0 : 0.0;
    return (top: top, bottom: bottom);
  }

  static ({TextPainter painter, bool hasIndentPlaceholder}) _layoutTextBlock(
    ReaderBlock block, {
    required TextStyle baseStyle,
    required ReaderThemeKind theme,
    required double maxWidth,
    required double indentWidth,
    required TextScaler textScaler,
    bool allowDropCap = true,
  }) {
    final text = block.plainText;
    final cuts = <int>{0, text.length};
    ({int start, int end})? leadRange;
    if (allowDropCap &&
        (block.isFirstProseParagraph || block.isSceneStartParagraph) &&
        text.isNotEmpty) {
      leadRange = findAsbOpeningLeadRange(block);
      if (leadRange != null) {
        cuts.add(leadRange.start);
        cuts.add(leadRange.end);
      }
    }
    for (final s in block.inlineSpans) {
      cuts.add(s.start.clamp(0, text.length));
      cuts.add(s.end.clamp(0, text.length));
    }
    for (final f in block.footnoteRefs) {
      cuts.add(f.offset.clamp(0, text.length));
    }
    final sortedCuts = cuts.toList()..sort();
    final children = <InlineSpan>[];
    final hasIndent =
        block.indentFirstLine && block.type == ReaderBlockType.paragraph;
    if (hasIndent) {
      children.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SizedBox(width: indentWidth, height: 1),
        ),
      );
    }

    final baseFontSize = baseStyle.fontSize ?? 18.0;
    TextSpan fnPlaceholder(int number) => TextSpan(
          text: footnoteSpanText(number),
          style: TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: (baseFontSize * 0.65).clamp(9.5, 13.0),
            fontWeight: FontWeight.w600,
            color: Colors.transparent,
            height: 1.0,
          ),
        );

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];
      for (final f in block.footnoteRefs) {
        if (f.offset == start) children.add(fnPlaceholder(f.number));
      }
      if (end <= start) continue;
      final seg = text.substring(start, end);
      var style = baseStyle;
      final isFirstLead =
          leadRange != null && start >= leadRange.start && end <= leadRange.end;
      if (isFirstLead) {
        style = style.copyWith(
          fontWeight: FontWeight.w700,
          fontSize:
              baseStyle.fontSize != null ? baseStyle.fontSize! * 1.08 : null,
          color: AsbColors.ochre,
        );
      }
      for (final s in block.inlineSpans) {
        if (s.start <= start && s.end >= end) {
          final modColor = _resolveColorClass(s.colorClass, theme);
          style = style.copyWith(
            fontWeight: (s.bold || s.isSceneStart || s.isDropCap)
                ? ((isFirstLead || s.isSceneStart || s.isDropCap)
                    ? FontWeight.w700
                    : FontWeight.w600)
                : style.fontWeight,
            fontStyle: s.italic ? FontStyle.italic : style.fontStyle,
            color: (s.isSceneStart || s.isDropCap)
                ? AsbColors.ochre
                : (modColor ?? style.color),
            fontSize: s.isDropCap && baseStyle.fontSize != null
                ? baseStyle.fontSize! * 1.5
                : (s.isSub && baseStyle.fontSize != null
                    ? baseStyle.fontSize! * 0.78
                    : style.fontSize),
          );
        }
      }
      children.add(TextSpan(text: seg, style: style));
    }
    for (final f in block.footnoteRefs) {
      if (f.offset == text.length) children.add(fnPlaceholder(f.number));
    }

    final painter = TextPainter(
      text: TextSpan(style: baseStyle, children: children),
      textAlign: _textAlignForBlock(block),
      textDirection: block.isLtr ? TextDirection.ltr : TextDirection.rtl,
      textScaler: textScaler,
    );
    if (hasIndent) {
      painter.setPlaceholderDimensions([
        PlaceholderDimensions(
          size: Size(indentWidth, 1),
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
        ),
      ]);
    }
    painter.layout(maxWidth: math.max(40.0, maxWidth));
    return (painter: painter, hasIndentPlaceholder: hasIndent);
  }

  static bool _isSplittableProse(ReaderBlock block) =>
      block.type == ReaderBlockType.paragraph ||
      block.type == ReaderBlockType.blockquote ||
      block.type == ReaderBlockType.editorialNote;

  static double _measureBlockContentHeight(
    ReaderBlock block, {
    required ReaderSettings settings,
    required ReaderThemeKind theme,
    required double pageWidth,
    required double indentWidth,
    required bool isMobile,
    required TextScaler textScaler,
    required double lineHeightPx,
    bool isAtPageTop = false,
  }) {
    final style = _baseStyleForBlock(block, settings, theme, isMobile: isMobile);
    final margins = _verticalMarginsForBlock(
      block,
      isMobile: isMobile,
      isAtPageTop: isAtPageTop,
    );
    if (block.type == ReaderBlockType.divider ||
        block.type == ReaderBlockType.horizontalRule) {
      // Exact 1-line scene break aligned on the baseline grid.
      return lineHeightPx;
    }
    if (block.type == ReaderBlockType.figure) {
      final capH = block.plainText.isEmpty ? 0.0 : 28.0;
      return margins.top + math.min(280.0, pageWidth * 0.62) + capH + margins.bottom;
    }
    if (block.type == ReaderBlockType.details) {
      final raw = margins.top + 56.0 + margins.bottom;
      return (raw / lineHeightPx).ceil() * lineHeightPx;
    }
    if (block.type == ReaderBlockType.admonition) {
      final innerW = math.max(40.0, pageWidth - 47.0);
      final titleH =
          (block.boxTitle != null && block.boxTitle!.isNotEmpty) ? 34.0 : 0.0;
      final res = _layoutTextBlock(
        block,
        baseStyle: style,
        theme: theme,
        maxWidth: innerW,
        indentWidth: indentWidth,
        textScaler: textScaler,
        allowDropCap: false,
      );
      final h = res.painter.height;
      res.painter.dispose();
      final raw = margins.top + 28.0 + titleH + h + margins.bottom;
      return (raw / lineHeightPx).ceil() * lineHeightPx;
    }
    if (block.type == ReaderBlockType.pullquote) {
      final maxW = math.min(isMobile ? 270.0 : 340.0, pageWidth);
      final res = _layoutTextBlock(
        block,
        baseStyle: style,
        theme: theme,
        maxWidth: maxW,
        indentWidth: 0,
        textScaler: textScaler,
        allowDropCap: false,
      );
      final h = res.painter.height;
      res.painter.dispose();
      final raw = margins.top + 42.0 + h + margins.bottom;
      return (raw / lineHeightPx).ceil() * lineHeightPx;
    }
    if (block.type == ReaderBlockType.poem) {
      final res = _layoutTextBlock(
        block,
        baseStyle: style,
        theme: theme,
        maxWidth: math.max(40.0, pageWidth - 38.0),
        indentWidth: 0,
        textScaler: textScaler,
        allowDropCap: false,
      );
      final h = res.painter.height;
      res.painter.dispose();
      final raw = margins.top + 34.0 + h + margins.bottom;
      return (raw / lineHeightPx).ceil() * lineHeightPx;
    }
    if (block.type == ReaderBlockType.listItem) {
      final res = _layoutTextBlock(
        block,
        baseStyle: style,
        theme: theme,
        maxWidth: math.max(40.0, pageWidth - 28.0),
        indentWidth: 0,
        textScaler: textScaler,
        allowDropCap: false,
      );
      final h = res.painter.height;
      res.painter.dispose();
      final raw = margins.top + h + margins.bottom;
      return (raw / lineHeightPx).ceil() * lineHeightPx;
    }

    final widthDelta =
        block.type == ReaderBlockType.blockquote ? 29.0 : 0.0;
    final boxPad = block.type == ReaderBlockType.blockquote ? 20.0 : 0.0;
    final res = _layoutTextBlock(
      block,
      baseStyle: style,
      theme: theme,
      maxWidth: math.max(40.0, pageWidth - widthDelta),
      indentWidth: indentWidth,
      textScaler: textScaler,
      allowDropCap: !block.isHeading,
    );
    final h = res.painter.height;
    res.painter.dispose();
    final raw = margins.top + boxPad + h + margins.bottom;
    return (raw / lineHeightPx).ceil() * lineHeightPx;
  }

  static final RegExp _persianRe = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _latinRe = RegExp(r'[A-Za-z]');

  /// Paginates [footnotes] independently using their own typography metrics
  /// so footnote pages flip cleanly horizontally with zero vertical scrolling.
  static List<List<ReaderPageEntry>> _paginateFootnotes(
    List<ReaderFootnote> footnotes, {
    required double pageWidth,
    required double pageHeight,
    required TextScaler textScaler,
  }) {
    if (footnotes.isEmpty) return const [];
    final result = <List<ReaderPageEntry>>[];
    const headingH = 55.0; // 12 top + ~27 heading + 16 bottom
    final budget = math.max(80.0, pageHeight - 4.0);

    var start = 0;
    var used = headingH;
    for (var i = 0; i < footnotes.length; i++) {
      final fn = footnotes[i];
      final isLtr = !_persianRe.hasMatch(fn.text) && _latinRe.hasMatch(fn.text);
      final numW = fn.isTitleNote ? 18.0 : (fn.number >= 10 ? 32.0 : 24.0);
      final maxW = math.max(80.0, pageWidth - numW - 8.0);
      final painter = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(text: fn.text),
            if (!fn.isTitleNote)
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: SizedBox(width: 24, height: 15),
              ),
          ],
          style: const TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: 14.4,
            height: 1.8,
          ),
        ),
        textDirection: isLtr ? TextDirection.ltr : TextDirection.rtl,
        textScaler: textScaler,
      );
      if (!fn.isTitleNote) {
        painter.setPlaceholderDimensions(const [
          PlaceholderDimensions(
            size: Size(24, 15),
            alignment: PlaceholderAlignment.middle,
          ),
        ]);
      }
      painter.layout(maxWidth: maxW);
      final itemH = painter.height + 15.0; // 12px bottom pad + 3px safety
      painter.dispose();

      if (i > start && used + itemH > budget) {
        result.add([
          ReaderPageEntry(
            kind: ReaderPageEntryKind.footnotes,
            footnoteStart: start,
            footnoteEnd: i,
            showFootnotesHeading: start == 0,
            estimatedHeight: used,
          ),
        ]);
        start = i;
        used = itemH;
      } else {
        used += itemH;
      }
    }
    if (start < footnotes.length) {
      result.add([
        ReaderPageEntry(
          kind: ReaderPageEntryKind.footnotes,
          footnoteStart: start,
          footnoteEnd: footnotes.length,
          showFootnotesHeading: start == 0,
          estimatedHeight: used,
        ),
      ]);
    }
    return result;
  }

  /// Paginates [doc] onto a strict baseline grid (`L = effectiveSize * lineHeight`)
  /// where Page 0 is always the isolated cover, every `##` chapter begins on a
  /// fresh page, scene breaks occupy exactly `1 * L`, figures get their own
  /// standalone illustration page, and prose splits strictly on complete lines.
  static List<ReaderPageData> paginate({
    required ParsedReaderDocument doc,
    required double pageWidth,
    required double pageHeight,
    required ReaderSettings settings,
    required bool isMobile,
    required ReaderThemeKind theme,
    bool isPaywallLocked = false,
    bool hasFootnotes = false,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final safeW = math.max(120.0, pageWidth);
    final safeH = math.max(160.0, pageHeight);
    final indentWidth = isMobile ? 24.0 : 40.0;
    final effectiveSize =
        settings.font.effectiveFontSize(settings.fontSize, isMobile: isMobile);
    final effectiveLineH = effectiveSize *
        settings.font.effectiveLineHeight(settings.lineHeight, isMobile: isMobile);
    final scaledLineH = math.max(12.0, textScaler.scale(effectiveLineH));

    // Quantize prose page budget onto exact multiples of one body line height.
    final gridLines = math.max(4, (safeH / scaledLineH).floor());
    final gridH = gridLines * scaledLineH;
    final slack = math.max(0.0, safeH - gridH);
    final minKeepWithHeading = scaledLineH * 2.0;

    final rawPages = <List<ReaderPageEntry>>[];

    // Page 0: isolated cover header (never overflows into Page 1).
    rawPages.add([
      ReaderPageEntry(
        kind: ReaderPageEntryKind.cover,
        estimatedHeight: safeH,
      ),
    ]);

    var currentEntries = <ReaderPageEntry>[];
    var usedH = 0.0;

    void flushPage() {
      if (currentEntries.isNotEmpty) {
        rawPages.add(currentEntries);
        currentEntries = <ReaderPageEntry>[];
        usedH = 0.0;
      }
    }

    final footnotesAtSources =
        doc.sourcesStartBlockIndex != null && !isPaywallLocked && hasFootnotes;

    for (var i = 0; i < doc.blocks.length; i++) {
      if (footnotesAtSources && doc.sourcesStartBlockIndex == i) {
        flushPage();
        rawPages.addAll(
          _paginateFootnotes(
            doc.footnotes,
            pageWidth: safeW,
            pageHeight: safeH,
            textScaler: textScaler,
          ),
        );
      }

      final block = doc.blocks[i];

      // Figures get their own standalone illustration plate page.
      if (block.type == ReaderBlockType.figure) {
        flushPage();
        rawPages.add([
          ReaderPageEntry(
            kind: ReaderPageEntryKind.figurePage,
            blockIndex: i,
            block: block,
            startChar: 0,
            endChar: block.plainText.length,
            isContinuation: false,
            isTail: true,
            estimatedHeight: safeH,
          ),
        ]);
        continue;
      }

      // Every ## chapter heading starts cleanly at the top of a fresh page.
      if (block.type == ReaderBlockType.heading2 && currentEntries.isNotEmpty) {
        flushPage();
      }

      if (!_isSplittableProse(block)) {
        final isDivider = block.type == ReaderBlockType.divider;
        final isRule = block.type == ReaderBlockType.horizontalRule;
        if (isDivider) {
          // Omit scene-break breath at the very top of a fresh page.
          if (currentEntries.isEmpty) {
            continue;
          }
          // If fewer than ~1 line remains after the breath, turn cleanly without stranding.
          if (usedH + scaledLineH + scaledLineH > gridH - 1.0) {
            flushPage();
            continue;
          }
          currentEntries.add(
            ReaderPageEntry(
              kind: ReaderPageEntryKind.blockSlice,
              blockIndex: i,
              block: block,
              startChar: 0,
              endChar: block.plainText.length,
              isContinuation: false,
              isTail: true,
              estimatedHeight: scaledLineH,
            ),
          );
          usedH += scaledLineH;
          continue;
        }
        var h = _measureBlockContentHeight(
          block,
          settings: settings,
          theme: theme,
          pageWidth: safeW,
          indentWidth: indentWidth,
          isMobile: isMobile,
          textScaler: textScaler,
          lineHeightPx: scaledLineH,
          isAtPageTop: currentEntries.isEmpty,
        );

        if (isRule && currentEntries.isNotEmpty) {
          if (usedH + scaledLineH + 2.0 * scaledLineH > gridH + 0.5) {
            flushPage();
          }
        } else if (block.isHeading && currentEntries.isNotEmpty) {
          if (usedH + h + minKeepWithHeading > gridH + 0.5) {
            flushPage();
            h = _measureBlockContentHeight(
              block,
              settings: settings,
              theme: theme,
              pageWidth: safeW,
              indentWidth: indentWidth,
              isMobile: isMobile,
              textScaler: textScaler,
              lineHeightPx: scaledLineH,
              isAtPageTop: true,
            );
          }
        } else if (currentEntries.isNotEmpty && usedH + h > gridH + 0.5) {
          flushPage();
        }

        currentEntries.add(
          ReaderPageEntry(
            kind: ReaderPageEntryKind.blockSlice,
            blockIndex: i,
            block: block,
            startChar: 0,
            endChar: block.plainText.length,
            isContinuation: false,
            isTail: true,
            estimatedHeight: math.min(h, gridH),
          ),
        );
        usedH += h;
        if (usedH >= gridH - 0.5) {
          flushPage();
        }
        continue;
      }

      // Splittable prose block (`paragraph`, `blockquote`, `editorialNote`).
      final totalLen = block.plainText.length;
      if (totalLen == 0) continue;

      final style =
          _baseStyleForBlock(block, settings, theme, isMobile: isMobile);
      final widthDelta =
          block.type == ReaderBlockType.blockquote ? 29.0 : 0.0;
      final innerW = math.max(40.0, safeW - widthDelta);
      final boxPad = block.type == ReaderBlockType.blockquote ? 20.0 : 0.0;

      var charCursor = 0;
      var isContinuation = false;

      while (charCursor < totalLen) {
        final sliceSource = charCursor == 0 && !isContinuation
            ? block
            : sliceReaderBlock(
                block,
                charCursor,
                totalLen,
                isContinuation: true,
                isTail: true,
              );
        final margins = _verticalMarginsForBlock(
          block,
          isMobile: isMobile,
          isContinuation: isContinuation,
          isTail: true,
        );
        final res = _layoutTextBlock(
          sliceSource,
          baseStyle: style,
          theme: theme,
          maxWidth: innerW,
          indentWidth: indentWidth,
          textScaler: textScaler,
          allowDropCap: !isContinuation,
        );
        final painter = res.painter;
        final lines = painter.computeLineMetrics();
        final exactTextH = math.max(
          painter.height,
          lines.fold<double>(0.0, (a, lm) => a + lm.height),
        );
        final fullH = margins.top + boxPad + exactTextH + margins.bottom + 0.5;
        final remaining = gridH - usedH;

        // Whole remaining block fits cleanly on this page.
        if (fullH <= remaining - 0.5) {
          painter.dispose();
          final entryBlock = charCursor == 0 && !isContinuation
              ? block
              : sliceSource;
          currentEntries.add(
            ReaderPageEntry(
              kind: ReaderPageEntryKind.blockSlice,
              blockIndex: i,
              block: entryBlock,
              startChar: charCursor,
              endChar: totalLen,
              isContinuation: isContinuation,
              isTail: true,
              estimatedHeight: fullH,
            ),
          );
          usedH += fullH;
          charCursor = totalLen;
          break;
        }

        // Compute how many complete lines fit in the remaining grid height
        // using cumulative line heights so pages fill flush without clipping.
        final availTextH = remaining -
            margins.top -
            (block.type == ReaderBlockType.blockquote ? 10.0 : 0.0);
        var fitLineCount = 0;
        var cumLineH = 0.0;
        for (final lm in lines) {
          final nextCum = cumLineH + lm.height;
          if (nextCum <= availTextH - 0.5) {
            fitLineCount += 1;
            cumLineH = nextCum;
          } else {
            break;
          }
        }

        final totalLines = lines.length;
        // Widow & orphan control (2-line rule):
        // 1. Never leave a single orphan line at the bottom of a non-empty page.
        // 2. Keep short 2-3 line paragraphs intact on the next page when a
        //    fresh page can fit them (avoids 2+1 splits like a lone trailing line).
        if (currentEntries.isNotEmpty &&
            fitLineCount > 0 &&
            fitLineCount < totalLines) {
          final remLines = totalLines - fitLineCount;
          if (fitLineCount == 1 ||
              (totalLines == 3 && remLines == 1 && gridLines >= 3)) {
            painter.dispose();
            flushPage();
            continue;
          }
        }
        // 3. For 4+ line paragraphs (even on a fresh page), if only 1 widow
        //    line would spill onto the next page, pull 1 line forward so the
        //    next page starts with at least 2 lines.
        if (fitLineCount >= 3 && (totalLines - fitLineCount) == 1) {
          fitLineCount -= 1;
          cumLineH = 0.0;
          for (var k = 0; k < fitLineCount; k++) {
            cumLineH += lines[k].height;
          }
        }

        // If no complete line fits on a non-empty page, push to next page.
        if (fitLineCount == 0) {
          painter.dispose();
          if (currentEntries.isNotEmpty) {
            flushPage();
            continue;
          }
          fitLineCount = 1;
          cumLineH = lines.isNotEmpty ? lines.first.height : gridH;
        }
        final lastFitBottom = cumLineH;

        // Find the exact end character offset of the last fitting complete line.
        final cutLineIdx = (fitLineCount - 1).clamp(0, lines.length - 1);
        final cutLine = lines[cutLineIdx];
        final probeY = cutLine.baseline - cutLine.ascent * 0.25;
        final pos = painter.getPositionForOffset(
          Offset(innerW * 0.5, probeY),
        );
        final boundary = painter.getLineBoundary(pos);
        var localCut = spanOffsetToPlainOffset(sliceSource, boundary.end);
        painter.dispose();

        final slicePlainLen = sliceSource.plainText.length;
        if (localCut <= 0) {
          localCut = slicePlainLen;
        }
        final nextChar = _safeUtf16Boundary(
          block.plainText,
          charCursor + localCut,
          roundDown: true,
        );
        final effectiveNext =
            nextChar <= charCursor ? math.min(totalLen, charCursor + 1) : nextChar;
        final isTail = effectiveNext >= totalLen;

        final entryBlock = sliceReaderBlock(
          block,
          charCursor,
          effectiveNext,
          isContinuation: isContinuation,
          isTail: isTail,
        );
        final entryH = margins.top +
            (block.type == ReaderBlockType.blockquote ? 10.0 : 0.0) +
            lastFitBottom +
            (isTail ? margins.bottom : 0.0);

        currentEntries.add(
          ReaderPageEntry(
            kind: ReaderPageEntryKind.blockSlice,
            blockIndex: i,
            block: entryBlock,
            startChar: charCursor,
            endChar: effectiveNext,
            isContinuation: isContinuation,
            isTail: isTail,
            estimatedHeight: entryH,
          ),
        );

        charCursor = effectiveNext;
        isContinuation = !isTail;
        flushPage();
      }
    }

    flushPage();

    // End / paywall / footnotes pages.
    if (isPaywallLocked) {
      rawPages.add([
        ReaderPageEntry(
          kind: ReaderPageEntryKind.paywall,
          estimatedHeight: safeH,
        ),
      ]);
      if (hasFootnotes) {
        rawPages.addAll(
          _paginateFootnotes(
            doc.footnotes,
            pageWidth: safeW,
            pageHeight: safeH,
            textScaler: textScaler,
          ),
        );
      }
    } else {
      if (doc.sourcesStartBlockIndex == null && hasFootnotes) {
        rawPages.addAll(
          _paginateFootnotes(
            doc.footnotes,
            pageWidth: safeW,
            pageHeight: safeH,
            textScaler: textScaler,
          ),
        );
      }
      rawPages.add([
        ReaderPageEntry(
          kind: ReaderPageEntryKind.endSection,
          estimatedHeight: safeH,
        ),
      ]);
    }

    final total = rawPages.length;
    return [
      for (var idx = 0; idx < total; idx++)
        ReaderPageData(
          pageIndex: idx,
          entries: rawPages[idx],
          percent: total <= 1
              ? 0.0
              : (idx / (total - 1) * 100.0).clamp(0.0, 100.0),
          lineHeightPx: scaledLineH,
          verticalSlack: slack,
        ),
    ];
  }
}
