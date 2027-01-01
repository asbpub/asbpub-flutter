import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'quote_card_sheet.dart';
import 'reader_html_parser.dart';
import 'reader_models.dart';
import 'reader_overlays.dart';
import 'reader_touch_selection.dart';

/// Block types eligible for custom selection, highlights, notes, bookmarks,
/// and quote cards in both the full Reader and inline prose pages.
bool isSelectableReaderBlock(ReaderBlock block) => switch (block.type) {
      ReaderBlockType.paragraph ||
      ReaderBlockType.blockquote ||
      ReaderBlockType.editorialNote ||
      ReaderBlockType.pullquote ||
      ReaderBlockType.poem ||
      ReaderBlockType.listItem =>
        true,
      _ => false,
    };

class ReaderJumpFlashState {
  const ReaderJumpFlashState({
    required this.blockIndex,
    this.startOffset,
    this.endOffset,
    this.footnoteId,
    this.footnoteNumber,
    this.isBookmark = false,
    this.isHeading = false,
  });

  final int blockIndex;
  final int? startOffset;
  final int? endOffset;
  final String? footnoteId;
  final int? footnoteNumber;
  final bool isBookmark;
  final bool isHeading;
}

typedef ReaderFootnoteSpanRange = ({
  ReaderFootnoteRef ref,
  int spanStart,
  int spanEnd,
});

/// Shared prose paragraph widget powering custom touch/mouse selection,
/// highlights, notes, bookmark ribbons, and superscript footnote refs across
/// both [ReaderScreen] and inline [WorkDetailScreen] pages.
class ReaderSelectableParagraph extends StatefulWidget {
  const ReaderSelectableParagraph({
    super.key,
    required this.block,
    required this.richTextKey,
    required this.selectionSlice,
    required this.hasActiveSelection,
    required this.gutterWidth,
    required this.indentWidth,
    required this.baseStyle,
    required this.theme,
    required this.highlights,
    required this.notes,
    required this.hasBookmark,
    this.isLeavingBookmark = false,
    this.activeFootnoteId,
    this.jumpFlash,
    this.enableSelection = true,
    this.allowDropCap = true,
    this.justifyLastLine = false,
    this.justifyMaxLines,
    this.textAlignOverride,
    this.marginOverride,
    this.blockquoteBackgroundColor,
    this.blockquoteBorderRadius,
    required this.onTapProse,
    required this.onLongPressAt,
    required this.onTapHighlight,
    required this.onTapNote,
    required this.onTapBookmarkRibbon,
    required this.onTapFootnoteRef,
  });

  final ReaderBlock block;
  final GlobalKey richTextKey;
  final ({int start, int end})? selectionSlice;
  final bool hasActiveSelection;
  final double gutterWidth;
  final double indentWidth;
  final TextStyle baseStyle;
  final ReaderThemeKind theme;
  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final bool hasBookmark;
  final bool isLeavingBookmark;
  final String? activeFootnoteId;
  final ReaderJumpFlashState? jumpFlash;
  final bool enableSelection;
  final bool allowDropCap;
  final bool justifyLastLine;
  final int? justifyMaxLines;
  final TextAlign? textAlignOverride;
  final EdgeInsetsGeometry? marginOverride;
  final Color? blockquoteBackgroundColor;
  final BorderRadius? blockquoteBorderRadius;
  final VoidCallback onTapProse;
  final ValueChanged<Offset> onLongPressAt;
  final ValueChanged<ReaderHighlightItem> onTapHighlight;
  final ValueChanged<ReaderNoteItem> onTapNote;
  final VoidCallback onTapBookmarkRibbon;
  final void Function(Rect anchorGlobalRect, ReaderFootnoteRef refItem)
      onTapFootnoteRef;

  @override
  State<ReaderSelectableParagraph> createState() =>
      _ReaderSelectableParagraphState();
}

class _ReaderSelectableParagraphState
    extends State<ReaderSelectableParagraph> {
  List<ReaderFootnoteSpanRange> _footnoteSpanRanges = const [];
  bool _hoveringFootnote = false;

  @override
  void didUpdateWidget(covariant ReaderSelectableParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.block.footnoteRefs.isEmpty && _hoveringFootnote) {
      _hoveringFootnote = false;
    }
  }

  Color? _resolveModifierColor(String? colorClass) {
    return switch (colorClass) {
      'ochre' => AsbColors.ochre,
      'blue' => AsbColors.highlightBlue,
      'red' => AsbColors.highlightRed,
      'white' => Colors.white,
      'gray' => widget.theme.textSecondary,
      _ => null,
    };
  }

  TextSpan _buildParagraphSpan({required bool justifyLastLine}) {
    final block = widget.block;
    final text = block.plainText;
    final baseStyle = widget.baseStyle;
    final cuts = <int>{0, text.length};

    ({int start, int end})? leadRange;
    if (widget.allowDropCap &&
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
    for (final h in widget.highlights) {
      cuts.add(h.startOffset.clamp(0, text.length));
      cuts.add(h.endOffset.clamp(0, text.length));
    }
    for (final n in widget.notes) {
      if (n.startOffset != null && n.endOffset != null) {
        cuts.add(n.startOffset!.clamp(0, text.length));
        cuts.add(n.endOffset!.clamp(0, text.length));
      }
    }
    for (final f in block.footnoteRefs) {
      cuts.add(f.offset.clamp(0, text.length));
    }

    final sortedCuts = cuts.toList()..sort();
    final children = <InlineSpan>[];
    final ranges = <ReaderFootnoteSpanRange>[];
    var cursor = 0;

    if (block.indentFirstLine && block.type == ReaderBlockType.paragraph) {
      // Exact `--para-indent` (`2.5rem` = `40px`) rendered inside a
      // non-collapsible 1-char `WidgetSpan` under RTL `TextAlign.justify`.
      children.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SizedBox(width: widget.indentWidth, height: 1),
        ),
      );
      cursor += 1;
    }

    final baseFontSize = baseStyle.fontSize ?? 18.0;

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];

      for (final f in block.footnoteRefs) {
        if (f.offset == start) {
          final fnText = footnoteSpanText(f.number);
          final fnStart = cursor;
          cursor += fnText.length;
          ranges.add((ref: f, spanStart: fnStart, spanEnd: cursor));
          children.add(_footnoteRefPlaceholderSpan(fnText, baseFontSize));
        }
      }

      if (end <= start) continue;
      final segment = text.substring(start, end);
      cursor += segment.length;
      var style = baseStyle;

      final isFirstLead = leadRange != null &&
          start >= leadRange.start &&
          end <= leadRange.end;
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
          final modColor = _resolveModifierColor(s.colorClass);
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
            backgroundColor: s.isMark
                ? AsbColors.ochre.withValues(alpha: 0.22)
                : style.backgroundColor,
            decoration:
                s.isStrike ? TextDecoration.lineThrough : style.decoration,
            fontSize: s.isDropCap && baseStyle.fontSize != null
                ? baseStyle.fontSize! * 1.5
                : (s.isSub && baseStyle.fontSize != null
                    ? baseStyle.fontSize! * 0.78
                    : style.fontSize),
          );
        }
      }

      for (final h in widget.highlights) {
        if (h.startOffset <= start && h.endOffset >= end) {
          style = style.copyWith(backgroundColor: h.highlightFill(widget.theme));
        }
      }

      children.add(TextSpan(text: segment, style: style));
    }

    for (final f in block.footnoteRefs) {
      if (f.offset == text.length) {
        final fnText = footnoteSpanText(f.number);
        final fnStart = cursor;
        cursor += fnText.length;
        ranges.add((ref: f, spanStart: fnStart, spanEnd: cursor));
        children.add(_footnoteRefPlaceholderSpan(fnText, baseFontSize));
      }
    }

    if (justifyLastLine) {
      if (!text.endsWith(' ')) {
        children.add(const TextSpan(text: ' '));
      }
      children.add(
        const WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SizedBox(width: 2400, height: 1),
        ),
      );
    }

    _footnoteSpanRanges = ranges;
    return TextSpan(style: baseStyle, children: children);
  }

  ({ReaderFootnoteRef ref, Rect globalRect})? _hitTestFootnoteRef(
    Offset globalPosition, {
    required double pad,
  }) {
    final roCtx = widget.richTextKey.currentContext;
    final ro = (roCtx != null && roCtx.mounted) ? roCtx.findRenderObject() : null;
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) return null;
    final baseFontSize = widget.baseStyle.fontSize ?? 18.0;
    final lift = baseFontSize * 0.22;
    final local = ro.globalToLocal(globalPosition);

    for (final item in _footnoteSpanRanges) {
      final digitStart = (item.spanStart + 2).clamp(0, item.spanEnd);
      final digitEnd = (item.spanEnd - 1).clamp(digitStart, item.spanEnd);
      var boxes = ro.getBoxesForSelection(
        TextSelection(baseOffset: digitStart, extentOffset: digitEnd),
      );
      if (boxes.isEmpty) {
        boxes = ro.getBoxesForSelection(
          TextSelection(baseOffset: item.spanStart, extentOffset: item.spanEnd),
        );
      }
      if (boxes.isEmpty) continue;
      var rect = boxes.first.toRect();
      for (final b in boxes.skip(1)) {
        rect = rect.expandToInclude(b.toRect());
      }
      final hitRect = Rect.fromLTRB(
        rect.left - pad,
        rect.top - lift - pad,
        rect.right + pad,
        rect.bottom + pad,
      );
      if (hitRect.contains(local)) {
        final globalRect = ro.localToGlobal(rect.topLeft) & rect.size;
        return (ref: item.ref, globalRect: globalRect);
      }
    }
    return null;
  }

  void _handleParagraphHover(PointerHoverEvent event) {
    final hit = !widget.hasActiveSelection &&
        _hitTestFootnoteRef(event.position, pad: 5.0) != null;
    if (hit != _hoveringFootnote) {
      setState(() => _hoveringFootnote = hit);
    }
  }

  void _handleParagraphTapUp(TapUpDetails details) {
    if (widget.hasActiveSelection) {
      widget.onTapProse();
      return;
    }
    final fnHit = _hitTestFootnoteRef(details.globalPosition, pad: 10.0);
    if (fnHit != null) {
      widget.onTapFootnoteRef(fnHit.globalRect, fnHit.ref);
      return;
    }
    final roCtx = widget.richTextKey.currentContext;
    final ro = (roCtx != null && roCtx.mounted) ? roCtx.findRenderObject() : null;
    if (ro is RenderParagraph && ro.attached && ro.hasSize) {
      final local = ro.globalToLocal(details.globalPosition);

      for (final n in widget.notes) {
        if (n.startOffset != null && n.endOffset != null) {
          final boxes = ro.getBoxesForSelection(
            TextSelection(
              baseOffset: plainOffsetToSpanOffset(widget.block, n.startOffset!),
              extentOffset: plainOffsetToSpanOffset(widget.block, n.endOffset!),
            ),
          );
          if (boxes.any((b) => b.toRect().inflate(3.0).contains(local))) {
            widget.onTapNote(n);
            return;
          }
        }
      }
      for (final h in widget.highlights) {
        final boxes = ro.getBoxesForSelection(
          TextSelection(
            baseOffset: plainOffsetToSpanOffset(widget.block, h.startOffset),
            extentOffset: plainOffsetToSpanOffset(widget.block, h.endOffset),
          ),
        );
        if (boxes.any((b) => b.toRect().inflate(3.0).contains(local))) {
          widget.onTapHighlight(h);
          return;
        }
      }

      final pos = ro.getPositionForOffset(local);
      final plainPos = spanOffsetToPlainOffset(widget.block, pos.offset);
      for (final n in widget.notes) {
        if (n.startOffset != null &&
            n.endOffset != null &&
            plainPos >= n.startOffset! &&
            plainPos <= n.endOffset!) {
          widget.onTapNote(n);
          return;
        }
      }
      for (final h in widget.highlights) {
        if (plainPos >= h.startOffset && plainPos <= h.endOffset) {
          widget.onTapHighlight(h);
          return;
        }
      }
    }
    widget.onTapProse();
  }

  TextSpan _footnoteRefPlaceholderSpan(
    String fnText,
    double baseFontSize,
  ) {
    return TextSpan(
      text: fnText,
      style: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: (baseFontSize * 0.65).clamp(9.5, 13.0),
        fontWeight: FontWeight.w600,
        color: Colors.transparent,
        height: 1.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final align = widget.textAlignOverride ??
        block.textAlign ??
        (block.isColophon
            ? TextAlign.end
            : (block.type == ReaderBlockType.editorialNote
                ? TextAlign.start
                : TextAlign.justify));
    final dir = block.isLtr ? TextDirection.ltr : TextDirection.rtl;

    List<TextBox> selectionBoxes = const [];
    List<TextBox> jumpBoxes = const [];
    final slice = widget.selectionSlice;
    final jf = widget.jumpFlash;
    final hasJumpRange = jf != null &&
        jf.startOffset != null &&
        jf.endOffset != null &&
        jf.endOffset! > jf.startOffset!;
    if (slice != null || hasJumpRange) {
      RenderObject? ro;
      try {
        final roCtx = widget.richTextKey.currentContext;
        if (roCtx != null && roCtx.mounted) {
          ro = roCtx.findRenderObject();
        }
      } catch (_) {
        ro = null;
      }
      if (ro is RenderParagraph && ro.attached && ro.hasSize) {
        if (slice != null) {
          selectionBoxes = ro.getBoxesForSelection(
            TextSelection(
              baseOffset: plainOffsetToSpanOffset(block, slice.start),
              extentOffset: plainOffsetToSpanOffset(block, slice.end),
            ),
          );
        }
        if (hasJumpRange) {
          jumpBoxes = ro.getBoxesForSelection(
            TextSelection(
              baseOffset: plainOffsetToSpanOffset(block, jf.startOffset!),
              extentOffset: plainOffsetToSpanOffset(block, jf.endOffset!),
            ),
          );
        }
      }
    }

    final selColor = widget.theme == ReaderThemeKind.dark
        ? const Color(0x57E2B02A) // rgba(226, 176, 42, 0.34)
        : const Color(0x52D49A00); // rgba(212, 154, 0, 0.32)

    final shouldJustifyLastLine = widget.justifyLastLine &&
        align == TextAlign.justify &&
        widget.justifyMaxLines != null &&
        widget.justifyMaxLines! > 0 &&
        block.plainText.trim().isNotEmpty;
    final builtSpan = _buildParagraphSpan(
      justifyLastLine: shouldJustifyLastLine,
    );
    final baseFontSize = widget.baseStyle.fontSize ?? 18.0;

    final isDark = widget.theme == ReaderThemeKind.dark;
    final hasPositionedNotes = widget.notes.any(
      (n) =>
          n.startOffset != null &&
          n.endOffset != null &&
          n.endOffset! > n.startOffset!,
    );

    Widget prose = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: _handleParagraphTapUp,
      onLongPressStart: widget.enableSelection
          ? (details) => widget.onLongPressAt(details.globalPosition)
          : null,
      child: CustomPaint(
        painter: jumpBoxes.isEmpty
            ? null
            : ReaderSelectionHighlightPainter(
                boxes: jumpBoxes,
                color: const Color(0x61D49A00), // rgba(212, 154, 0, 0.38)
              ),
        child: CustomPaint(
          painter: !hasPositionedNotes
              ? null
              : ReaderNoteHighlightPainter(
                  richTextKey: widget.richTextKey,
                  block: block,
                  notes: widget.notes,
                  isDark: isDark,
                  baseFontSize: baseFontSize,
                ),
          child: CustomPaint(
            painter: selectionBoxes.isEmpty
                ? null
                : ReaderSelectionHighlightPainter(
                    boxes: selectionBoxes,
                    color: selColor,
                  ),
            foregroundPainter: _footnoteSpanRanges.isEmpty
                ? null
                : ReaderFootnoteSuperscriptPainter(
                    richTextKey: widget.richTextKey,
                    ranges: _footnoteSpanRanges,
                    baseFontSize: baseFontSize,
                    textScaler: MediaQuery.textScalerOf(context),
                    jumpFlash: jf,
                    activeFootnoteId: widget.activeFootnoteId,
                    activeColor: widget.theme.textPrimary,
                  ),
            child: RichText(
              key: widget.richTextKey,
              text: builtSpan,
              textAlign: align,
              textDirection: dir,
              maxLines: shouldJustifyLastLine ? widget.justifyMaxLines : null,
              overflow: TextOverflow.clip,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
      ),
    );

    if (widget.enableSelection || _footnoteSpanRanges.isNotEmpty) {
      prose = MouseRegion(
        cursor: _hoveringFootnote
            ? SystemMouseCursors.click
            : (widget.enableSelection
                ? SystemMouseCursors.text
                : MouseCursor.defer),
        onHover: _footnoteSpanRanges.isEmpty ? null : _handleParagraphHover,
        onExit: _footnoteSpanRanges.isEmpty
            ? null
            : (_) {
                if (_hoveringFootnote) {
                  setState(() => _hoveringFootnote = false);
                }
              },
        child: prose,
      );
    }

    if (block.type == ReaderBlockType.blockquote) {
      prose = Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(
          border: const BorderDirectional(
            start: BorderSide(color: AsbColors.ochre, width: 3),
          ),
          borderRadius: widget.blockquoteBorderRadius,
          color: widget.blockquoteBackgroundColor ??
              widget.theme.cardSurface.withValues(alpha: 0.55),
        ),
        child: prose,
      );
    } else if (block.type == ReaderBlockType.editorialNote) {
      prose = Container(
        margin: const EdgeInsets.only(top: 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 1,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    Color(0xBFFFD700),
                    Color(0x00D49A00),
                  ],
                ),
              ),
            ),
            prose,
          ],
        ),
      );
    }

    final isBookmarkFlash = jf?.isBookmark ?? false;
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = screenW >= 601;
    final ribbonW = isWide ? 14.0 : 12.0;
    final ribbonGap = isWide ? 4.0 : 3.0;
    final ribbonH = ribbonW * 9.0 / 7.0;
    final hitH = math.max(ribbonH, 36.0);
    final lineBoxH = baseFontSize * (widget.baseStyle.height ?? 1.95);
    final ribbonTop = ((lineBoxH - hitH) / 2).clamp(-6.0, 24.0);
    final ribbonOpacity =
        widget.isLeavingBookmark ? 0.0 : (isDark ? 0.9 : 1.0);

    return Container(
      margin: widget.marginOverride ??
          EdgeInsets.only(
            top: block.isColophon
                ? (block.tightTop ? 2 : 34)
                : (block.afterColophon ? (screenW <= 768 ? 22 : 28) : 0),
            bottom: block.isColophon
                ? 2
                : (block.type == ReaderBlockType.paragraph ? 0 : 10),
          ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.gutterWidth),
            child: SizedBox(width: double.infinity, child: prose),
          ),
          if (widget.hasBookmark)
            PositionedDirectional(
              top: ribbonTop,
              start: 0,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTapBookmarkRibbon,
                child: SizedBox(
                  width: math.max(widget.gutterWidth, ribbonW + ribbonGap + 4.0),
                  height: hitH,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(end: ribbonGap),
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 260),
                        opacity: ribbonOpacity,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: isBookmarkFlash
                              ? const EdgeInsets.all(2)
                              : EdgeInsets.zero,
                          decoration: isBookmarkFlash
                              ? BoxDecoration(
                                  color: AsbColors.ochre.withValues(alpha: 0.24),
                                  borderRadius: BorderRadius.circular(6),
                                )
                              : null,
                          child: SvgPicture.string(
                            ReaderOverlaySvgs.bookmarkFilled,
                            width: ribbonW,
                            height: ribbonH,
                            colorFilter: const ColorFilter.mode(
                              AsbColors.ochre,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class FloatingSelectionPillDelegate extends SingleChildLayoutDelegate {
  const FloatingSelectionPillDelegate({
    required this.anchorX,
    required this.firstTop,
    required this.lastBottom,
    required this.safeTop,
    required this.screenSize,
  });

  final double anchorX;
  final double firstTop;
  final double lastBottom;
  final double safeTop;
  final Size screenSize;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.min(screenSize.width * 0.92, 352.0),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(12.0, size.width - childSize.width - 12.0);
    final x = (anchorX - childSize.width / 2).clamp(12.0, maxX);
    var y = firstTop - childSize.height - 14.0;
    if (y < safeTop + 8.0) {
      y = (lastBottom + 38.0)
          .clamp(safeTop + 8.0, size.height - childSize.height - 16.0);
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant FloatingSelectionPillDelegate oldDelegate) =>
      oldDelegate.anchorX != anchorX ||
      oldDelegate.firstTop != firstTop ||
      oldDelegate.lastBottom != lastBottom ||
      oldDelegate.safeTop != safeTop ||
      oldDelegate.screenSize != screenSize;
}

class ReaderFootnoteSuperscriptPainter extends CustomPainter {
  const ReaderFootnoteSuperscriptPainter({
    required this.richTextKey,
    required this.ranges,
    required this.baseFontSize,
    required this.textScaler,
    required this.jumpFlash,
    this.activeFootnoteId,
    this.activeColor,
  });

  final GlobalKey richTextKey;
  final List<ReaderFootnoteSpanRange> ranges;
  final double baseFontSize;
  final TextScaler textScaler;
  final ReaderJumpFlashState? jumpFlash;
  final String? activeFootnoteId;
  final Color? activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final roCtx = richTextKey.currentContext;
    final ro = (roCtx != null && roCtx.mounted) ? roCtx.findRenderObject() : null;
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) return;

    final supSize = (baseFontSize * 0.65).clamp(9.5, 13.0);
    final lift = baseFontSize * 0.22;

    for (final item in ranges) {
      final digitStart = (item.spanStart + 2).clamp(0, item.spanEnd);
      final digitEnd = (item.spanEnd - 1).clamp(digitStart, item.spanEnd);
      var boxes = ro.getBoxesForSelection(
        TextSelection(baseOffset: digitStart, extentOffset: digitEnd),
      );
      if (boxes.isEmpty) {
        boxes = ro.getBoxesForSelection(
          TextSelection(baseOffset: item.spanStart, extentOffset: item.spanEnd),
        );
      }
      if (boxes.isEmpty) continue;
      var box = boxes.first.toRect();
      for (final b in boxes.skip(1)) {
        box = box.expandToInclude(b.toRect());
      }

      final isHighlighted = jumpFlash != null &&
          ((jumpFlash!.footnoteId != null &&
                  jumpFlash!.footnoteId == item.ref.id) ||
              (jumpFlash!.footnoteNumber != null &&
                  jumpFlash!.footnoteNumber == item.ref.number));
      final isActive =
          activeFootnoteId != null && activeFootnoteId == item.ref.id;

      final tp = TextPainter(
        text: TextSpan(
          text: PersianUtils.toPersianDigits(item.ref.number),
          style: TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: supSize,
            fontWeight:
                (isHighlighted || isActive) ? FontWeight.w700 : FontWeight.w600,
            color: isActive ? (activeColor ?? AsbColors.ochre) : AsbColors.ochre,
            decoration: isActive ? TextDecoration.underline : null,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.rtl,
        textScaler: textScaler,
      )..layout();

      final dx = box.left + (box.width - tp.width) / 2;
      final dy = box.top - lift;

      if (isHighlighted) {
        final bgRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(dx - 2.5, dy - 1.5, tp.width + 5.0, tp.height + 3.0),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          bgRect,
          Paint()..color = AsbColors.ochre.withValues(alpha: 0.28),
        );
        canvas.drawRRect(
          bgRect,
          Paint()
            ..color = AsbColors.ochre
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      }

      tp.paint(canvas, Offset(dx, dy));
    }
  }

  @override
  bool shouldRepaint(covariant ReaderFootnoteSuperscriptPainter oldDelegate) =>
      ranges.isNotEmpty ||
      oldDelegate.baseFontSize != baseFontSize ||
      oldDelegate.textScaler != textScaler ||
      oldDelegate.jumpFlash != jumpFlash ||
      oldDelegate.activeFootnoteId != activeFootnoteId ||
      oldDelegate.activeColor != activeColor;
}

class ReaderNoteHighlightPainter extends CustomPainter {
  const ReaderNoteHighlightPainter({
    required this.richTextKey,
    required this.block,
    required this.notes,
    required this.isDark,
    required this.baseFontSize,
  });

  final GlobalKey richTextKey;
  final ReaderBlock block;
  final List<ReaderNoteItem> notes;
  final bool isDark;
  final double baseFontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final roCtx = richTextKey.currentContext;
    final ro = (roCtx != null && roCtx.mounted) ? roCtx.findRenderObject() : null;
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) return;

    final fillPaint = Paint()
      ..color = AsbColors.highlightPink.withValues(alpha: isDark ? 0.18 : 0.10);
    final underlinePaint = Paint()
      ..color = AsbColors.highlightPink
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;
    final lineTolerance = baseFontSize * 0.55;

    for (final n in notes) {
      if (n.startOffset == null || n.endOffset == null) continue;
      final s = plainOffsetToSpanOffset(block, n.startOffset!);
      final e = plainOffsetToSpanOffset(block, n.endOffset!);
      if (e <= s) continue;
      final rawBoxes = ro.getBoxesForSelection(
        TextSelection(baseOffset: s, extentOffset: e),
      );
      if (rawBoxes.isEmpty) continue;

      final lineGroups =
          <({double left, double top, double right, double bottom})>[];
      for (final b in rawBoxes) {
        if (b.right <= b.left || b.bottom <= b.top) continue;
        final cy = (b.top + b.bottom) / 2;
        var matched = -1;
        for (var i = 0; i < lineGroups.length; i++) {
          final g = lineGroups[i];
          final gCy = (g.top + g.bottom) / 2;
          if ((cy - gCy).abs() <= lineTolerance) {
            matched = i;
            break;
          }
        }
        if (matched < 0) {
          lineGroups.add((
            left: b.left,
            top: b.top,
            right: b.right,
            bottom: b.bottom,
          ));
        } else {
          final g = lineGroups[matched];
          lineGroups[matched] = (
            left: math.min(g.left, b.left),
            top: math.min(g.top, b.top),
            right: math.max(g.right, b.right),
            bottom: math.max(g.bottom, b.bottom),
          );
        }
      }

      for (final g in lineGroups) {
        canvas.drawRect(
          Rect.fromLTRB(g.left, g.top, g.right, g.bottom),
          fillPaint,
        );
        final y = g.bottom - 1.0;
        canvas.drawLine(
          Offset(g.left, y),
          Offset(g.right, y),
          underlinePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant ReaderNoteHighlightPainter oldDelegate) =>
      notes.isNotEmpty ||
      oldDelegate.notes.isNotEmpty ||
      oldDelegate.isDark != isDark ||
      oldDelegate.baseFontSize != baseFontSize ||
      oldDelegate.block.plainText != block.plainText;
}

/// Extracts quote-card runs preserving inline bold and italic styling while
/// stripping automatic bold on the opening word of story start or scene-change
/// paragraphs (so `.drop-cap`, `.scene-start`, and opening bold lead words do
/// not appear bold on share cards).
List<List<QuoteStyledRun>> extractQuoteStyledParagraphs(
  ReaderSelectionRange sel,
  ParsedReaderDocument doc,
) {
  final paragraphs = <List<QuoteStyledRun>>[];
  for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
    if (i < 0 || i >= doc.blocks.length) continue;
    final block = doc.blocks[i];
    if (!isSelectableReaderBlock(block)) {
      continue;
    }
    final slice = sel.sliceForBlock(i, block.plainText.length);
    if (slice == null) continue;
    final text = block.plainText;
    var sStart = slice.start.clamp(0, text.length);
    var sEnd = slice.end.clamp(0, text.length);
    while (sStart < sEnd && text[sStart].trim().isEmpty) {
      sStart++;
    }
    while (sEnd > sStart && text[sEnd - 1].trim().isEmpty) {
      sEnd--;
    }
    if (sEnd <= sStart) continue;

    final prevBlock = i > 0 ? doc.blocks[i - 1] : null;
    final isSceneChangePara = prevBlock != null &&
        (prevBlock.type == ReaderBlockType.divider ||
            prevBlock.type == ReaderBlockType.horizontalRule ||
            prevBlock.isHeading);
    final isLeadParagraph = block.isFirstProseParagraph ||
        block.isSceneStartParagraph ||
        isSceneChangePara;

    final leadRange = isLeadParagraph ? findAsbOpeningLeadRange(block) : null;

    final cuts = <int>{sStart, sEnd};
    if (leadRange != null) {
      if (leadRange.start > sStart && leadRange.start < sEnd) {
        cuts.add(leadRange.start);
      }
      if (leadRange.end > sStart && leadRange.end < sEnd) {
        cuts.add(leadRange.end);
      }
    }
    for (final s in block.inlineSpans) {
      if (s.end <= sStart || s.start >= sEnd) continue;
      cuts.add(s.start.clamp(sStart, sEnd));
      cuts.add(s.end.clamp(sStart, sEnd));
    }
    final sortedCuts = cuts.toList()..sort();
    final runs = <QuoteStyledRun>[];
    for (var c = 0; c < sortedCuts.length - 1; c++) {
      final a = sortedCuts[c];
      final b = sortedCuts[c + 1];
      if (b <= a) continue;
      final segText = text.substring(a, b);
      var hasItalic = false;
      var hasBold = false;
      var hasLeadChrome = false;
      for (final s in block.inlineSpans) {
        if (s.start <= a && s.end >= b) {
          if (s.italic) hasItalic = true;
          if (s.bold) hasBold = true;
          if (s.isSceneStart || s.isDropCap) hasLeadChrome = true;
        }
      }
      final isFirstLead =
          leadRange != null && a >= leadRange.start && b <= leadRange.end;
      final effectiveBold = hasBold && !isFirstLead && !hasLeadChrome;
      if (runs.isNotEmpty &&
          runs.last.bold == effectiveBold &&
          runs.last.italic == hasItalic) {
        runs[runs.length - 1] = QuoteStyledRun(
          text: runs.last.text + segText,
          bold: effectiveBold,
          italic: hasItalic,
        );
      } else {
        runs.add(
          QuoteStyledRun(
            text: segText,
            bold: effectiveBold,
            italic: hasItalic,
          ),
        );
      }
    }
    if (runs.isNotEmpty) {
      paragraphs.add(runs);
    }
  }
  return paragraphs;
}
