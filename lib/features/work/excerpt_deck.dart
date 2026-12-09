import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/work_detail.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';

/// Stacked paper-deck excerpt viewer (`templates/template.html:261-338`,
/// `css/src/10-markdown.css:796-1400`, `js/src/29-pre-launch-countdown.js:139-404`).
///
/// Renders up to three stacked leaves with subtle rotation (`-2deg` and `+1.8deg`),
/// a wrist-turn slide-off animation on turn/swipe, an infinite wrap-around loop,
/// an overflow fade mask on clamped prose, and the bottom-end `ادامه` pill opening
/// a fixed-height preview bottom sheet.
class AsbExcerptDeck extends StatefulWidget {
  const AsbExcerptDeck({
    super.key,
    required this.workTitle,
    required this.items,
  });

  final String workTitle;
  final List<WorkExcerpt> items;

  @override
  State<AsbExcerptDeck> createState() => _AsbExcerptDeckState();
}

class _AsbExcerptDeckState extends State<AsbExcerptDeck>
    with SingleTickerProviderStateMixin {
  static const double _kLeafHeight = 280.0;

  late final AnimationController _leaveCtrl;
  int _front = 0;
  int? _leavingIdx;
  int _leavingStep = 1;

  @override
  void initState() {
    super.initState();
    _leaveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _leavingIdx = null);
        }
      });
  }

  @override
  void didUpdateWidget(covariant AsbExcerptDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.isNotEmpty && _front >= widget.items.length) {
      _front = 0;
      _leavingIdx = null;
    }
  }

  @override
  void dispose() {
    _leaveCtrl.dispose();
    super.dispose();
  }

  void _turn(int step) {
    final count = widget.items.length;
    if (count < 2 || _leaveCtrl.isAnimating) return;
    final prevFront = _front;
    setState(() {
      _leavingIdx = prevFront;
      _leavingStep = step;
      _front = (_front + step % count + count) % count;
    });
    _leaveCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();

    final palette = context.asb;
    final count = items.length;
    final activeItem = items[_front.clamp(0, count - 1)];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            count > 1
                ? 'برش‌هایی از «${widget.workTitle}»'
                : 'برشی از «${widget.workTitle}»',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: count < 2
                      ? null
                      : (details) {
                          final v = details.primaryVelocity ?? 0;
                          if (v.abs() < 80) return;
                          // In RTL Persian, swiping left advances next; right goes prev.
                          _turn(v < 0 ? 1 : -1);
                        },
                  child: SizedBox(
                    height: _kLeafHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (count >= 3)
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0.75,
                              child: Transform.translate(
                                offset: const Offset(4, 8),
                                child: Transform.rotate(
                                  angle: 1.8 * math.pi / 180,
                                  alignment: const Alignment(0, 0.8),
                                  child: _DeckBackPaperCard(
                                    surface: palette.surface,
                                    border: palette.border,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (count >= 2)
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0.90,
                              child: Transform.translate(
                                offset: const Offset(-4, 5),
                                child: Transform.rotate(
                                  angle: -2.0 * math.pi / 180,
                                  alignment: const Alignment(0, 0.8),
                                  child: _DeckBackPaperCard(
                                    surface: palette.surface,
                                    border: palette.border,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned.fill(
                          child: _ExcerptFrontCard(
                            workTitle: widget.workTitle,
                            item: activeItem,
                          ),
                        ),
                        if (_leavingIdx != null &&
                            _leavingIdx! >= 0 &&
                            _leavingIdx! < count)
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: _leaveCtrl,
                              builder: (context, child) {
                                final t = const Cubic(0.22, 0.8, 0.24, 1)
                                    .transform(_leaveCtrl.value);
                                final dirSign = _leavingStep > 0 ? -1.0 : 1.0;
                                return IgnorePointer(
                                  child: Opacity(
                                    opacity: (1.0 - t).clamp(0.0, 1.0),
                                    child: Transform.translate(
                                      offset: Offset(
                                        dirSign * 1.1 * cardWidth * t,
                                        0,
                                      ),
                                      child: Transform.rotate(
                                        angle: dirSign * (8 * math.pi / 180) * t,
                                        alignment: const Alignment(0, 0.8),
                                        child: child,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: _ExcerptFrontCard(
                                workTitle: widget.workTitle,
                                item: items[_leavingIdx!],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (count > 1) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _DeckNavButton(
                  key: const ValueKey<String>('excerpt_prev_btn'),
                  svgIcon: AsbIcons.chevronRight,
                  tooltip: 'برش قبلی',
                  onTap: () => _turn(-1),
                ),
                const SizedBox(width: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48),
                  child: Text(
                    '${PersianUtils.toPersianDigits(_front + 1)} از ${PersianUtils.toPersianDigits(count)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                _DeckNavButton(
                  key: const ValueKey<String>('excerpt_next_btn'),
                  svgIcon: AsbIcons.chevronLeft,
                  tooltip: 'برش بعدی',
                  onTap: () => _turn(1),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DeckBackPaperCard extends StatelessWidget {
  const _DeckBackPaperCard({
    required this.surface,
    required this.border,
  });

  final Color surface;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
    );
  }
}

class _ExcerptFrontCard extends StatelessWidget {
  const _ExcerptFrontCard({
    required this.workTitle,
    required this.item,
  });

  final String workTitle;
  final WorkExcerpt item;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final textStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 15,
      height: 2.05,
      color: palette.textPrimary,
    );

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerWidth = math.max(40.0, constraints.maxWidth - 48.0);
          final tp = TextPainter(
            text: TextSpan(text: item.text, style: textStyle),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            maxLines: 5,
          )..layout(maxWidth: innerWidth);
          final hasMore = tp.didExceedMaxLines || tp.height > 158.0;

          final bodyText = Text(
            item.text,
            textAlign: TextAlign.justify,
            maxLines: 5,
            overflow: TextOverflow.clip,
            style: textStyle,
          );

          return Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  22,
                  24,
                  hasMore ? 52 : 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Text(
                        '،،',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 34,
                          height: 0.65,
                          color: AsbColors.ochre.withValues(alpha: 0.50),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: hasMore
                          ? ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: (bounds) => const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: [0.0, 0.72, 1.0],
                                colors: [
                                  Colors.white,
                                  Colors.white,
                                  Colors.transparent,
                                ],
                              ).createShader(bounds),
                              child: bodyText,
                            )
                          : bodyText,
                    ),
                    if (!hasMore && item.source.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.only(top: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: palette.border),
                          ),
                        ),
                        child: Text(
                          item.source,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasMore)
                PositionedDirectional(
                  end: 16,
                  bottom: 12,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => showAsbExcerptSheet(
                        context,
                        workTitle: workTitle,
                        excerpt: item,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AsbColors.ochre.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'ادامه',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: palette.foldForeground,
                              ),
                            ),
                            const SizedBox(width: 4),
                            AsbSvgIcon(
                              AsbIcons.chevronDown,
                              size: 15,
                              color: palette.foldForeground,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DeckNavButton extends StatelessWidget {
  const _DeckNavButton({
    super.key,
    required this.svgIcon,
    required this.tooltip,
    required this.onTap,
  });

  final String svgIcon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AsbColors.ochre.withValues(alpha: 0.45),
              ),
            ),
            alignment: Alignment.center,
            child: AsbSvgIcon(
              svgIcon,
              size: 18,
              color: palette.accentHover,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fixed-height bottom sheet excerpt viewer (`10-markdown.css:889-1116`).
Future<void> showAsbExcerptSheet(
  BuildContext context, {
  required String workTitle,
  required WorkExcerpt excerpt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x9E18140E),
    builder: (sheetCtx) {
      final palette = sheetCtx.asb;
      final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final sheetBg =
          isDark ? const Color(0xFF2A2A2A) : const Color(0xFFFFFDF4);
      final screenH = MediaQuery.sizeOf(sheetCtx).height;
      final bottomInset = MediaQuery.paddingOf(sheetCtx).bottom;
      final fixedHeight = (screenH * 0.76).clamp(320.0, 640.0);

      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          height: fixedHeight,
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1F1A10).withValues(alpha: 0.24),
                blurRadius: 40,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.60),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: palette.border),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        workTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      onTap: () => Navigator.of(sheetCtx).pop(),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: palette.border),
                        ),
                        alignment: Alignment.center,
                        child: AsbSvgIcon(
                          AsbIcons.close,
                          size: 15,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 22 + bottomInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.topStart,
                        child: Text(
                          '،،',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 34,
                            height: 0.65,
                            color: AsbColors.ochre.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        excerpt.text,
                        textAlign: TextAlign.justify,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 16,
                          height: 2.05,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (excerpt.source.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.only(top: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: palette.border),
                            ),
                          ),
                          child: Text(
                            excerpt.source,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
