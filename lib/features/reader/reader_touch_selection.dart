import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/utils/persian_utils.dart';
import 'reader_models.dart';

/// Exact placeholder text emitted inside `RichText` for an inline footnote
/// reference: U+2060 (Word Joiner, gluing the mark to the preceding word so it
/// never orphans on a new line or widens justification gaps) + U+2068 (FSI) +
/// Persian digits + U+2069 (PDI), mirroring CSS `unicode-bidi: isolate`.
String footnoteSpanText(int number) =>
    '\u2060\u2068${PersianUtils.toPersianDigits(number)}\u2069';

/// Builds a prefix-sum weight array (`length == blocks.length + 1`) proportional
/// to each block's vertical prose extent so long-novel reading progress never
/// jumps wildly when `ListView.builder` re-estimates unmeasured children.
List<double> buildCumulativeBlockWeights(List<ReaderBlock> blocks) {
  final cum = List<double>.filled(blocks.length + 1, 0.0);
  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i];
    final double w;
    if (b.isHeading) {
      w = 90.0;
    } else if (b.type == ReaderBlockType.figure) {
      w = 320.0;
    } else if (b.type == ReaderBlockType.divider ||
        b.type == ReaderBlockType.horizontalRule) {
      w = 36.0;
    } else {
      final nl = '\n'.allMatches(b.plainText).length;
      w = math.max(48.0, b.plainText.length.toDouble() + nl * 45.0);
    }
    cum[i + 1] = cum[i] + w;
  }
  return cum;
}

/// Binary-searches cumulative block weights for the block index at [percent]
/// (`0..100`).
int blockIndexForProgressPercent(List<double> cumWeights, double percent) {
  if (cumWeights.length <= 1) return 0;
  final n = cumWeights.length - 1;
  final total = cumWeights.last;
  if (total <= 0) return 0;
  final clamped = percent.clamp(0.0, 100.0);
  if (clamped >= 100.0) return n - 1;
  if (clamped <= 0.0) return 0;
  final target = (clamped / 100.0) * total;
  var lo = 0;
  var hi = n - 1;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (cumWeights[mid + 1] <= target) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo.clamp(0, n - 1);
}

/// Computes monotonic `0.0..99.9` scroll percentage from the currently visible
/// top/bottom block indices and intra-block fractions (`0.0..1.0`).
double computeWeightedReadingProgress({
  required List<double> cumWeights,
  required int topIdx,
  required double topIntra,
  required int botIdx,
  required double botIntra,
}) {
  if (cumWeights.length <= 1) return 0.0;
  final total = cumWeights.last;
  if (total <= 0) return 0.0;
  final n = cumWeights.length - 1;
  final ti = topIdx.clamp(0, n - 1);
  final bi = botIdx.clamp(ti, n - 1);
  final wTop = cumWeights[ti + 1] - cumWeights[ti];
  final wBot = cumWeights[bi + 1] - cumWeights[bi];
  final topFrac =
      ((cumWeights[ti] + topIntra.clamp(0.0, 1.0) * wTop) / total).clamp(
        0.0,
        1.0,
      );
  final botFrac =
      ((cumWeights[bi] + botIntra.clamp(0.0, 1.0) * wBot) / total).clamp(
        topFrac,
        1.0,
      );
  final viewportFrac = (botFrac - topFrac).clamp(0.0, 0.99);
  final denom = math.max(0.01, 1.0 - viewportFrac);
  return ((topFrac / denom) * 100.0).clamp(0.0, 99.9);
}

/// Character class mirroring `14-e-reader-engine.js` `WORD_CHAR`:
/// letters (including Persian), combining marks/diacritics, digits, and ZWNJ.
final RegExp _kWordCharRe = RegExp(r'[\p{L}\p{M}\p{N}\u200C]', unicode: true);

/// Finds the `[start, end)` UTF-16 code-unit range of the word around [offset]
/// in [text], falling back to the preceding word when tapping whitespace.
({int start, int end})? findPersianWordRange(String text, int offset) {
  if (text.isEmpty) return null;
  var pos = offset.clamp(0, text.length);

  var s = pos;
  var e = pos;
  while (s > 0 && _kWordCharRe.hasMatch(text[s - 1])) {
    s -= 1;
  }
  while (e < text.length && _kWordCharRe.hasMatch(text[e])) {
    e += 1;
  }

  if (s == e) {
    while (s > 0 && !_kWordCharRe.hasMatch(text[s - 1])) {
      s -= 1;
    }
    e = s;
    while (s > 0 && _kWordCharRe.hasMatch(text[s - 1])) {
      s -= 1;
    }
  }

  if (s >= e) return null;
  return (start: s, end: e);
}

/// Converts a plain-text UTF-16 offset in [block] into the rendered `RichText`
/// inline-span offset (accounting for the leading 1-char indent `WidgetSpan`
/// and inline footnote `WidgetSpan`s).
int plainOffsetToSpanOffset(ReaderBlock block, int plainOffset) {
  final clamped = plainOffset.clamp(0, block.plainText.length);
  var extra =
      (block.indentFirstLine && block.type == ReaderBlockType.paragraph) ? 1 : 0;
  for (final fn in block.footnoteRefs) {
    if (fn.offset <= clamped) {
      extra += footnoteSpanText(fn.number).length;
    }
  }
  return clamped + extra;
}

/// Returns the rendered `[start, end)` `RichText` span range for [target] inside
/// [block], accounting for leading indent and preceding footnotes.
({int start, int end}) footnoteSpanRange(
  ReaderBlock block,
  ReaderFootnoteRef target,
) {
  final baseOffset = target.offset.clamp(0, block.plainText.length);
  var cursor =
      (block.indentFirstLine && block.type == ReaderBlockType.paragraph) ? 1 : 0;
  final sorted = block.footnoteRefs.toList()
    ..sort((a, b) => a.offset.compareTo(b.offset));
  var prevOffset = 0;
  for (final fn in sorted) {
    final fnOff = fn.offset.clamp(0, block.plainText.length);
    cursor += fnOff - prevOffset;
    prevOffset = fnOff;
    final len = footnoteSpanText(fn.number).length;
    if (fn.id == target.id || fn.number == target.number) {
      return (start: cursor, end: cursor + len);
    }
    cursor += len;
  }
  final fallback = plainOffsetToSpanOffset(block, baseOffset);
  final len = footnoteSpanText(target.number).length;
  return (start: (fallback - len).clamp(0, fallback), end: fallback);
}

/// Converts a `TextPosition.offset` reported by `RenderParagraph` back to a
/// plain-text UTF-16 offset inside `block.plainText`.
int spanOffsetToPlainOffset(ReaderBlock block, int spanOffset) {
  final indentShift =
      (block.indentFirstLine && block.type == ReaderBlockType.paragraph) ? 1 : 0;
  if (spanOffset <= indentShift) return 0;

  final footnotes = block.footnoteRefs.toList()
    ..sort((a, b) => a.offset.compareTo(b.offset));

  var remaining = spanOffset - indentShift;
  var consumedPlain = 0;
  for (final fn in footnotes) {
    final targetPlain = fn.offset.clamp(0, block.plainText.length);
    final gap = targetPlain - consumedPlain;
    if (remaining <= gap) {
      return (consumedPlain + remaining).clamp(0, block.plainText.length);
    }
    remaining -= gap;
    consumedPlain = targetPlain;
    final fnLen = footnoteSpanText(fn.number).length;
    if (remaining > fnLen) {
      remaining -= fnLen; // skip inline footnote placeholder run
    } else {
      return consumedPlain.clamp(0, block.plainText.length);
    }
  }
  return (consumedPlain + remaining).clamp(0, block.plainText.length);
}

/// Ordered cross-paragraph selection range in `ReaderBlock` plainText offsets.
@immutable
class ReaderSelectionRange {
  factory ReaderSelectionRange({
    required int startBlockIndex,
    required int startOffset,
    required int endBlockIndex,
    required int endOffset,
  }) {
    if (startBlockIndex > endBlockIndex ||
        (startBlockIndex == endBlockIndex && startOffset > endOffset)) {
      return ReaderSelectionRange._(
        startBlockIndex: endBlockIndex,
        startOffset: endOffset,
        endBlockIndex: startBlockIndex,
        endOffset: startOffset,
      );
    }
    return ReaderSelectionRange._(
      startBlockIndex: startBlockIndex,
      startOffset: startOffset,
      endBlockIndex: endBlockIndex,
      endOffset: endOffset,
    );
  }

  const ReaderSelectionRange._({
    required this.startBlockIndex,
    required this.startOffset,
    required this.endBlockIndex,
    required this.endOffset,
  });

  final int startBlockIndex;
  final int startOffset;
  final int endBlockIndex;
  final int endOffset;

  bool get isEmpty =>
      startBlockIndex == endBlockIndex && startOffset >= endOffset;

  ({int start, int end})? sliceForBlock(int blockIndex, int plainLength) {
    if (blockIndex < startBlockIndex || blockIndex > endBlockIndex) {
      return null;
    }
    final s = blockIndex == startBlockIndex ? startOffset.clamp(0, plainLength) : 0;
    final e = blockIndex == endBlockIndex ? endOffset.clamp(0, plainLength) : plainLength;
    if (e <= s) return null;
    return (start: s, end: e);
  }
}

/// Paints rounded ochre selection rectangles behind a block's `RichText` using
/// `RenderParagraph.getBoxesForSelection` (`21-reader-annotations.css:741-750`).
class ReaderSelectionHighlightPainter extends CustomPainter {
  const ReaderSelectionHighlightPainter({
    required this.boxes,
    required this.color,
  });

  final List<TextBox> boxes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (boxes.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final box in boxes) {
      final rect = box.toRect();
      if (rect.width <= 0.5 || rect.height <= 0.5) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ReaderSelectionHighlightPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.boxes != boxes;
}

/// Vertical ochre bar + circular bead handle matching `.asb-sel-handle`
/// in `asbpub/css/src/21-reader-annotations.css:768-830`.
class AsbSelectionHandle extends StatelessWidget {
  const AsbSelectionHandle({
    super.key,
    required this.lineHeight,
    required this.liftBead,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final double lineHeight;
  final bool liftBead;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  static const double touchWidth = 44.0;
  static const Color handleAccent = Color(0xFFD49A00);

  @override
  Widget build(BuildContext context) {
    final safeLineH = lineHeight.clamp(16.0, 52.0);
    final totalH = safeLineH + 26.0;
    final beadTop = liftBead ? -6.0 : (6.0 + safeLineH - 3.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => onDragStart(details.globalPosition),
      onPanUpdate: (details) => onDragUpdate(details.globalPosition),
      onPanEnd: (_) => onDragEnd(),
      onPanCancel: onDragEnd,
      child: SizedBox(
        width: touchWidth,
        height: totalH,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: touchWidth / 2 - 1.0,
              top: 6.0,
              width: 2.0,
              height: safeLineH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFD49A00),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
            Positioned(
              left: touchWidth / 2 - 7.5,
              top: beadTop,
              width: 15.0,
              height: 15.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFD49A00),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 2.0,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
