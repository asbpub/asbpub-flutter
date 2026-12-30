import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../features/reader/reader_models.dart';
import 'asb_icons.dart';

final _persianScriptRe = RegExp(
  r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
);

bool isAsbRtlText(String text) => _persianScriptRe.hasMatch(text);

/// Builds a rich text span for a [ReaderFootnote] preserving `<em>`, `<strong>`,
/// and tappable `<a href="...">` links, collecting any [TapGestureRecognizer]s
/// in [recognizers] for clean disposal.
List<InlineSpan> buildAsbFootnoteSpans({
  required ReaderFootnote note,
  required TextStyle baseStyle,
  required List<TapGestureRecognizer> recognizers,
  ValueChanged<String>? onOpenHref,
}) {
  final text = note.text;
  if (note.inlineSpans.isEmpty) {
    return [TextSpan(text: text, style: baseStyle)];
  }
  final breaks = <int>{0, text.length};
  for (final s in note.inlineSpans) {
    breaks.add(s.start.clamp(0, text.length));
    breaks.add(s.end.clamp(0, text.length));
  }
  final sorted = breaks.toList()..sort();
  final spans = <InlineSpan>[];

  for (var i = 0; i < sorted.length - 1; i++) {
    final start = sorted[i];
    final end = sorted[i + 1];
    if (end <= start) continue;

    var bold = false;
    var italic = false;
    String? href;
    for (final s in note.inlineSpans) {
      if (s.start <= start && s.end >= end) {
        if (s.bold) bold = true;
        if (s.italic) italic = true;
        if (s.href != null && s.href!.isNotEmpty) href = s.href;
      }
    }

    TapGestureRecognizer? recognizer;
    if (href != null && onOpenHref != null) {
      final linkTarget = href;
      recognizer = TapGestureRecognizer()..onTap = () => onOpenHref(linkTarget);
      recognizers.add(recognizer);
    }

    spans.add(
      TextSpan(
        text: text.substring(start, end),
        recognizer: recognizer,
        mouseCursor: recognizer != null ? SystemMouseCursors.click : null,
        style: baseStyle.copyWith(
          fontWeight: bold ? FontWeight.w700 : baseStyle.fontWeight,
          fontStyle: italic ? FontStyle.italic : baseStyle.fontStyle,
          color: href != null ? AsbColors.ochre : baseStyle.color,
          decoration: href != null ? TextDecoration.underline : null,
          decorationColor:
              href != null ? AsbColors.ochre.withValues(alpha: 0.6) : null,
        ),
      ),
    );
  }
  return spans;
}

final _trailingWordRe = RegExp(r'\S+$');

/// Appends [backrefWidget] to [spans] so the footnote return arrow can never
/// orphan onto its own line below the final word. When the trailing token is a
/// `TextSpan` whose final word is at most 28 characters, that word and
/// [backrefWidget] are bound into one atomic baseline-aligned [WidgetSpan].
List<InlineSpan> appendNonOrphaningFootnoteBackref({
  required List<InlineSpan> spans,
  required TextStyle baseStyle,
  required TextDirection textDirection,
  required Widget backrefWidget,
}) {
  final out = List<InlineSpan>.from(spans);

  // Trim trailing whitespace across the final text span(s) so the arrow sits
  // snugly beside the last word instead of wrapping after a trailing space.
  while (out.isNotEmpty) {
    final last = out.last;
    if (last is! TextSpan || (last.children != null && last.children!.isNotEmpty)) {
      break;
    }
    final text = last.text ?? '';
    final trimmed = text.trimRight();
    if (trimmed.isEmpty) {
      out.removeLast();
      continue;
    }
    if (trimmed.length != text.length) {
      out[out.length - 1] = TextSpan(
        text: trimmed,
        style: last.style,
        recognizer: last.recognizer,
        mouseCursor: last.mouseCursor,
        semanticsLabel: last.semanticsLabel,
      );
    }
    break;
  }

  if (out.isNotEmpty) {
    final last = out.last;
    if (last is TextSpan && (last.children == null || last.children!.isEmpty)) {
      final text = last.text ?? '';
      final match = _trailingWordRe.firstMatch(text);
      if (match != null) {
        final word = match.group(0)!;
        if (word.length <= 28) {
          final prefix = text.substring(0, match.start);
          final wordStyle = last.style ?? baseStyle;
          if (prefix.isEmpty) {
            out.removeLast();
          } else {
            out[out.length - 1] = TextSpan(
              text: prefix,
              style: last.style,
              recognizer: last.recognizer,
              mouseCursor: last.mouseCursor,
              semanticsLabel: last.semanticsLabel,
            );
          }
          final wordWidget = last.recognizer != null
              ? Text.rich(
                  TextSpan(
                    text: word,
                    style: wordStyle,
                    recognizer: last.recognizer,
                    mouseCursor: last.mouseCursor,
                    semanticsLabel: last.semanticsLabel,
                  ),
                  textDirection: textDirection,
                )
              : Text(
                  word,
                  style: wordStyle,
                  textDirection: textDirection,
                );
          out.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: textDirection,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  wordWidget,
                  backrefWidget,
                ],
              ),
            ),
          );
          return out;
        }
      }
    }
  }

  out.add(
    WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: backrefWidget,
    ),
  );
  return out;
}

/// Manages one non-modal anchored floating `.fn-card` footnote popover mirrored
/// 1:1 from `asbpub/js/src/11-footnote-card.js` & `25-footnotes.css:329-475`.
class AsbFootnotePopoverController {
  OverlayEntry? _entry;
  String? _activeId;
  BuildContext? _activeAnchorContext;
  Rect? _activeAnchorRect;
  VoidCallback? _onDismissed;

  bool get isOpen => _entry != null;

  void dismiss() {
    final cb = _onDismissed;
    _onDismissed = null;
    _entry?.remove();
    _entry = null;
    _activeId = null;
    _activeAnchorContext = null;
    _activeAnchorRect = null;
    cb?.call();
  }

  void toggle({
    required BuildContext context,
    BuildContext? anchorContext,
    Rect? anchorRect,
    required ReaderFootnote note,
    required int totalCount,
    int? numberedCount,
    ReaderThemeKind? readerTheme,
    VoidCallback? onOpenIndex,
    ValueChanged<String>? onOpenHref,
    VoidCallback? onDismissed,
  }) {
    assert(anchorContext != null || anchorRect != null);
    final sameAnchor = anchorRect != null
        ? _activeAnchorRect == anchorRect
        : _activeAnchorContext == anchorContext;
    if (_entry != null && _activeId == note.id && sameAnchor) {
      dismiss();
      return;
    }

    dismiss();

    Rect? resolvedRect = anchorRect;
    if (resolvedRect == null && anchorContext != null) {
      final renderObj = anchorContext.findRenderObject();
      if (renderObj is RenderBox && renderObj.attached) {
        resolvedRect = renderObj.localToGlobal(Offset.zero) & renderObj.size;
      }
    }
    if (resolvedRect == null) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _activeId = note.id;
    _activeAnchorContext = anchorContext;
    _activeAnchorRect = anchorRect;
    _onDismissed = onDismissed;
    _entry = OverlayEntry(
      builder: (overlayCtx) => _AsbFootnoteOverlay(
        anchorRect: resolvedRect!,
        note: note,
        totalCount: totalCount,
        numberedCount: numberedCount,
        readerTheme: readerTheme,
        onDismiss: dismiss,
        onOpenIndex: onOpenIndex == null
            ? null
            : () {
                dismiss();
                onOpenIndex();
              },
        onOpenHref: onOpenHref,
      ),
    );
    overlay.insert(_entry!);
  }
}

class _AsbFootnoteOverlay extends StatefulWidget {
  const _AsbFootnoteOverlay({
    required this.anchorRect,
    required this.note,
    required this.totalCount,
    this.numberedCount,
    this.readerTheme,
    required this.onDismiss,
    this.onOpenIndex,
    this.onOpenHref,
  });

  final Rect anchorRect;
  final ReaderFootnote note;
  final int totalCount;
  final int? numberedCount;
  final ReaderThemeKind? readerTheme;
  final VoidCallback onDismiss;
  final VoidCallback? onOpenIndex;
  final ValueChanged<String>? onOpenHref;

  @override
  State<_AsbFootnoteOverlay> createState() => _AsbFootnoteOverlayState();
}

class _AsbFootnoteOverlayState extends State<_AsbFootnoteOverlay>
    with SingleTickerProviderStateMixin {
  static const double _edge = 8.0;
  static const double _gap = 12.0;

  late final AnimationController _animCtrl;
  final List<TapGestureRecognizer> _recognizers = [];

  bool _placeBelow = false;
  double? _cardLeft;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _handleLayoutResolved(Offset pos, Size childSize, double viewportWidth, double safeTop) {
    final nextBelow = (widget.anchorRect.top - childSize.height - _gap) < safeTop;
    final clampedLeft = (widget.anchorRect.center.dx - childSize.width / 2)
        .clamp(_edge, math.max(_edge, viewportWidth - childSize.width - _edge))
        .toDouble();
    if (_placeBelow != nextBelow || _cardLeft != clampedLeft) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _placeBelow = nextBelow;
          _cardLeft = clampedLeft;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final palette = context.asb;
    final readerTheme = widget.readerTheme;
    final cardSurface = readerTheme?.cardSurface ?? palette.surface;
    final cardBorder = readerTheme?.border ?? palette.border;
    final cardTextPrimary = readerTheme?.textPrimary ?? palette.textPrimary;
    final cardTextSecondary = readerTheme?.textSecondary ?? palette.textSecondary;
    final isDark = readerTheme != null
        ? readerTheme == ReaderThemeKind.dark
        : Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final safeTop = mq.padding.top + _edge;
    final safeBottom = mq.padding.bottom + _edge;
    final cardWidth = math.min(288.0, screenWidth - 24.0);

    final showIndexFooter = widget.totalCount >= 2;
    final effectiveNumberedCount = widget.numberedCount ?? widget.totalCount;
    final showNumberedTitle = !widget.note.isTitleNote &&
        widget.totalCount >= 2 &&
        effectiveNumberedCount >= 2 &&
        widget.note.number > 0;
    final title = showNumberedTitle
        ? 'پانویس ${PersianUtils.toPersianDigits(widget.note.number)} از ${PersianUtils.toPersianDigits(effectiveNumberedCount)}'
        : 'پانویس';
    final isRtl = isAsbRtlText(widget.note.text);

    final initialLeft = _cardLeft ??
        (widget.anchorRect.center.dx - cardWidth / 2)
            .clamp(_edge, math.max(_edge, screenWidth - cardWidth - _edge))
            .toDouble();
    final caretLeft =
        (widget.anchorRect.center.dx - initialLeft).clamp(18.0, cardWidth - 18.0).toDouble() -
            6.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: widget.onDismiss,
              child: const SizedBox.expand(),
            ),
          ),
          CustomSingleChildLayout(
            delegate: _FnCardLayoutDelegate(
              anchorRect: widget.anchorRect,
              edge: _edge,
              gap: _gap,
              safeTop: safeTop,
              safeBottom: safeBottom,
              onLayout: (pos, childSize, totalSize) =>
                  _handleLayoutResolved(pos, childSize, totalSize.width, safeTop),
            ),
            child: AnimatedBuilder(
              animation: _animCtrl,
              builder: (context, child) {
                final curved = Curves.easeOut.transform(_animCtrl.value);
                return Opacity(
                  opacity: curved,
                  child: Transform.translate(
                    offset: Offset(0, 6.0 * (1.0 - curved)),
                    child: child,
                  ),
                );
              },
              child: Material(
                type: MaterialType.transparency,
                child: SizedBox(
                  width: cardWidth,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: cardWidth,
                        decoration: BoxDecoration(
                          color: cardSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cardBorder),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0x8C000000)
                                  : const Color(0x382D200C),
                              blurRadius: 34,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header (`.fn-card-head`)
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.fromLTRB(
                                    40,
                                    10,
                                    40,
                                    9,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: cardBorder),
                                    ),
                                  ),
                                  child: Text(
                                    title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12.8,
                                      fontWeight: FontWeight.w700,
                                      color: AsbColors.ochre,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: 5,
                                  child: InkWell(
                                    mouseCursor: SystemMouseCursors.click,
                                    onTap: widget.onDismiss,
                                    borderRadius: BorderRadius.circular(9),
                                    child: SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: Center(
                                        child: AsbSvgIcon(
                                          AsbIcons.close,
                                          size: 20,
                                          color: cardTextSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Body (`.fn-card-body`)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 132),
                              child: AsbRoundedScrollbarScope(
                                radius: 14,
                                crossAxisMargin: 3.5,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14.4,
                                    vertical: 12.8,
                                  ),
                                  child: Directionality(
                                    textDirection: isRtl
                                        ? TextDirection.rtl
                                        : TextDirection.ltr,
                                    child: Text.rich(
                                      TextSpan(
                                        children: buildAsbFootnoteSpans(
                                          note: widget.note,
                                          baseStyle: TextStyle(
                                            fontFamily: AsbFonts.primary,
                                            fontSize: 13.92,
                                            height: 2.05,
                                            color: cardTextPrimary,
                                          ),
                                          recognizers: _recognizers,
                                          onOpenHref: widget.onOpenHref,
                                        ),
                                      ),
                                      textAlign: isRtl
                                          ? TextAlign.justify
                                          : TextAlign.left,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Footer (`.fn-card-foot`)
                            if (showIndexFooter && widget.onOpenIndex != null)
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  6.7,
                                  10,
                                  9.3,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: cardBorder),
                                  ),
                                ),
                                child: Center(
                                  child: InkWell(
                                    mouseCursor: SystemMouseCursors.click,
                                    onTap: widget.onOpenIndex,
                                    borderRadius: BorderRadius.circular(8),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.4,
                                      ),
                                      child: Text(
                                        'فهرست پانویس‌ها',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 12.16,
                                          fontWeight: FontWeight.w500,
                                          color: AsbColors.ochre,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Diamond caret pointing directly at the superscript number
                      Positioned(
                        left: caretLeft,
                        top: _placeBelow ? -6 : null,
                        bottom: _placeBelow ? null : -6,
                        child: Transform.rotate(
                          angle: _placeBelow ? (5 * math.pi / 4) : (math.pi / 4),
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: cardSurface,
                              border: Border(
                                right: BorderSide(color: cardBorder),
                                bottom: BorderSide(color: cardBorder),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _FnCardLayoutDelegate extends SingleChildLayoutDelegate {
  const _FnCardLayoutDelegate({
    required this.anchorRect,
    required this.edge,
    required this.gap,
    required this.safeTop,
    required this.safeBottom,
    required this.onLayout,
  });

  final Rect anchorRect;
  final double edge;
  final double gap;
  final double safeTop;
  final double safeBottom;
  final void Function(Offset pos, Size childSize, Size totalSize) onLayout;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.min(288.0, constraints.maxWidth - 24.0),
      maxHeight: constraints.maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var top = anchorRect.top - childSize.height - gap;
    if (top < safeTop) {
      top = anchorRect.bottom + gap;
    }
    top = top
        .clamp(
          safeTop,
          math.max(safeTop, size.height - safeBottom - childSize.height),
        )
        .toDouble();
    final left = (anchorRect.center.dx - childSize.width / 2)
        .clamp(edge, math.max(edge, size.width - childSize.width - edge))
        .toDouble();
    final offset = Offset(left, top);
    onLayout(offset, childSize, size);
    return offset;
  }

  @override
  bool shouldRelayout(covariant _FnCardLayoutDelegate oldDelegate) {
    return oldDelegate.anchorRect != anchorRect ||
        oldDelegate.safeTop != safeTop ||
        oldDelegate.safeBottom != safeBottom;
  }
}

/// Renders a work title with an optional golden superscript asterisk (`*`)
/// mirroring `.content-info h1 .title-note-ref` / `.ereader-title .title-note-ref`.
class AsbTitleWithNote extends StatelessWidget {
  const AsbTitleWithNote({
    super.key,
    required this.title,
    required this.titleNote,
    required this.style,
    this.textAlign = TextAlign.start,
    this.isActive = false,
    this.activeColor,
    this.onTapNote,
  });

  final String title;
  final String titleNote;
  final TextStyle style;
  final TextAlign textAlign;
  final bool isActive;
  final Color? activeColor;
  final ValueChanged<BuildContext>? onTapNote;

  @override
  Widget build(BuildContext context) {
    if (titleNote.trim().isEmpty) {
      return Text(title, textAlign: textAlign, style: style);
    }
    final baseFontSize = style.fontSize ?? 22.0;
    final starSize = (baseFontSize * 0.52).clamp(11.0, 18.0);
    return Text.rich(
      TextSpan(
        text: '$title\u2060',
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.top,
            child: Builder(
              builder: (starCtx) => MouseRegion(
                cursor: onTapNote != null
                    ? SystemMouseCursors.click
                    : MouseCursor.defer,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapNote == null ? null : () => onTapNote!(starCtx),
                  child: Transform.translate(
                    offset: Offset(0, -(baseFontSize * 0.08)),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 3,
                        end: 4,
                        top: 0,
                        bottom: 4,
                      ),
                      child: Text(
                        '*',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: starSize,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          color: isActive
                              ? (activeColor ?? style.color ?? AsbColors.ochre)
                              : AsbColors.ochre,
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
      textAlign: textAlign,
      style: style,
    );
  }
}
