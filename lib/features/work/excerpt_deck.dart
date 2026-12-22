import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../core/models/work_detail.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_icons.dart';

/// Stacked paper-deck excerpt viewer (`templates/template.html:261-338`,
/// `css/src/10-markdown.css:796-1400`, `js/src/29-pre-launch-countdown.js:139-404`).
///
/// Renders up to three stacked leaves with subtle rotation (`-2deg` and `+1.8deg`),
/// a two-stage wrist-turn slide-off + deck settle transition on turn/swipe, an
/// infinite wrap-around loop, a 5-line overflow fade mask, the `ادامه` pill with
/// nudging chevron, and the bottom-sheet excerpt viewer.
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

enum _DeckPhase { idle, leaving, settling }

class _DeckPose {
  const _DeckPose({
    required this.offset,
    required this.angleDeg,
    required this.opacity,
    required this.shadowAlpha,
    required this.shadowBlur,
    required this.shadowY,
  });

  final Offset offset;
  final double angleDeg;
  final double opacity;
  final double shadowAlpha;
  final double shadowBlur;
  final double shadowY;

  static const pos0 = _DeckPose(
    offset: Offset.zero,
    angleDeg: 0.0,
    opacity: 1.0,
    shadowAlpha: 0.12,
    shadowBlur: 20.0,
    shadowY: 8.0,
  );

  static const pos1 = _DeckPose(
    offset: Offset(-4.0, 5.0),
    angleDeg: -2.0,
    opacity: 0.90,
    shadowAlpha: 0.06,
    shadowBlur: 8.0,
    shadowY: 2.0,
  );

  static const pos2 = _DeckPose(
    offset: Offset(4.0, 8.0),
    angleDeg: 1.8,
    opacity: 0.75,
    shadowAlpha: 0.06,
    shadowBlur: 8.0,
    shadowY: 2.0,
  );

  static const far = _DeckPose(
    offset: Offset(4.0, 8.0),
    angleDeg: 1.8,
    opacity: 0.0,
    shadowAlpha: 0.0,
    shadowBlur: 4.0,
    shadowY: 1.0,
  );

  static _DeckPose lerp(_DeckPose a, _DeckPose b, double t) {
    return _DeckPose(
      offset: Offset.lerp(a.offset, b.offset, t) ?? b.offset,
      angleDeg: lerpDouble(a.angleDeg, b.angleDeg, t) ?? b.angleDeg,
      opacity: (lerpDouble(a.opacity, b.opacity, t) ?? b.opacity).clamp(0.0, 1.0),
      shadowAlpha: lerpDouble(a.shadowAlpha, b.shadowAlpha, t) ?? b.shadowAlpha,
      shadowBlur: lerpDouble(a.shadowBlur, b.shadowBlur, t) ?? b.shadowBlur,
      shadowY: lerpDouble(a.shadowY, b.shadowY, t) ?? b.shadowY,
    );
  }
}

class _AsbExcerptDeckState extends State<AsbExcerptDeck>
    with TickerProviderStateMixin {
  static const double _kLeafHeight = 280.0;
  static const Curve _kDeckCurve = Cubic(0.22, 0.8, 0.24, 1.0);

  late final AnimationController _leaveCtrl;
  late final AnimationController _settleCtrl;

  int _front = 0;
  int _lastStep = 1;
  _DeckPhase _phase = _DeckPhase.idle;

  @override
  void initState() {
    super.initState();
    _leaveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          final count = widget.items.length;
          if (count < 2) {
            setState(() => _phase = _DeckPhase.idle);
            return;
          }
          setState(() {
            _front = (_front + _lastStep % count + count) % count;
            _phase = _DeckPhase.settling;
          });
          _settleCtrl.forward(from: 0.0);
        }
      });

    _settleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _phase = _DeckPhase.idle);
        }
      });
  }

  @override
  void didUpdateWidget(covariant AsbExcerptDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.isNotEmpty && _front >= widget.items.length) {
      _front = 0;
      _phase = _DeckPhase.idle;
      _leaveCtrl.stop();
      _settleCtrl.stop();
    }
  }

  @override
  void dispose() {
    _leaveCtrl.dispose();
    _settleCtrl.dispose();
    super.dispose();
  }

  void _turn(int step) {
    final count = widget.items.length;
    if (count < 2 || _phase != _DeckPhase.idle) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() {
        _lastStep = step;
        _front = (_front + step % count + count) % count;
      });
      return;
    }
    setState(() {
      _lastStep = step;
      _phase = _DeckPhase.leaving;
    });
    _leaveCtrl.forward(from: 0.0);
  }

  _DeckPose _poseForTargetSlot(int pos, double settleT) {
    if (_phase != _DeckPhase.settling) {
      return switch (pos) {
        0 => _DeckPose.pos0,
        1 => _DeckPose.pos1,
        2 => _DeckPose.pos2,
        _ => _DeckPose.far,
      };
    }

    final t = _kDeckCurve.transform(settleT);
    final count = widget.items.length;
    if (_lastStep > 0) {
      // Forward turn: pos1 -> pos0, pos2 -> pos1, far -> pos2.
      final fromPose = switch (pos) {
        0 => _DeckPose.pos1,
        1 => count >= 3 ? _DeckPose.pos2 : _DeckPose.pos1,
        2 => _DeckPose.far,
        _ => _DeckPose.far,
      };
      final toPose = switch (pos) {
        0 => _DeckPose.pos0,
        1 => _DeckPose.pos1,
        2 => _DeckPose.pos2,
        _ => _DeckPose.far,
      };
      return _DeckPose.lerp(fromPose, toPose, t);
    } else {
      // Backward turn: far (or pos1 when 2 items) -> pos0, pos0 -> pos1, pos1 -> pos2.
      final fromPose = switch (pos) {
        0 => count >= 3 ? _DeckPose.far : _DeckPose.pos1,
        1 => _DeckPose.pos0,
        2 => _DeckPose.pos1,
        _ => _DeckPose.far,
      };
      final toPose = switch (pos) {
        0 => _DeckPose.pos0,
        1 => _DeckPose.pos1,
        2 => _DeckPose.pos2,
        _ => _DeckPose.far,
      };
      return _DeckPose.lerp(fromPose, toPose, t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();

    final palette = context.asb;
    final count = items.length;
    final frontItem = items[_front.clamp(0, count - 1)];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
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
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12.8,
              fontWeight: FontWeight.w600,
              height: 1.8,
              letterSpacing: 0.3,
              color: palette.accentHover,
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = constraints.maxWidth;
                return RepaintBoundary(
                  child: GestureDetector(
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
                      child: AnimatedBuilder(
                        animation: Listenable.merge([_leaveCtrl, _settleCtrl]),
                        builder: (context, _) {
                          final settleT = _settleCtrl.value;
                          final leaveT = _kDeckCurve.transform(_leaveCtrl.value);
                          final dirSign = _lastStep > 0 ? -1.0 : 1.0;

                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              if (count >= 3)
                                Positioned.fill(
                                  child: _DeckAnimatedLeaf(
                                    pose: _poseForTargetSlot(2, settleT),
                                    surface: palette.surface,
                                    border: palette.border,
                                  ),
                                ),
                              if (count >= 2)
                                Positioned.fill(
                                  child: _DeckAnimatedLeaf(
                                    pose: _poseForTargetSlot(1, settleT),
                                    surface: palette.surface,
                                    border: palette.border,
                                  ),
                                ),
                              if (_phase == _DeckPhase.leaving)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: Opacity(
                                      opacity:
                                          (1.0 - leaveT).clamp(0.0, 1.0),
                                      child: Transform.translate(
                                        offset: Offset(
                                          dirSign * 1.1 * cardWidth * leaveT,
                                          0,
                                        ),
                                        child: Transform.rotate(
                                          angle: dirSign *
                                              (8.0 * math.pi / 180.0) *
                                              leaveT,
                                          alignment: const Alignment(0, 0.8),
                                          child: _ExcerptFrontCard(
                                            workTitle: widget.workTitle,
                                            item: frontItem,
                                            pose: _DeckPose.pos0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Positioned.fill(
                                  child: _ExcerptFrontCard(
                                    workTitle: widget.workTitle,
                                    item: frontItem,
                                    pose: _poseForTargetSlot(0, settleT),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (count > 1) ...[
            const SizedBox(height: 14),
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
                      fontSize: 12.8,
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

class _DeckAnimatedLeaf extends StatelessWidget {
  const _DeckAnimatedLeaf({
    required this.pose,
    required this.surface,
    required this.border,
  });

  final _DeckPose pose;
  final Color surface;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: pose.opacity,
        child: Transform.translate(
          offset: pose.offset,
          child: Transform.rotate(
            angle: pose.angleDeg * math.pi / 180.0,
            alignment: const Alignment(0, 0.8),
            child: Container(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: pose.shadowAlpha),
                    blurRadius: pose.shadowBlur,
                    offset: Offset(0, pose.shadowY),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExcerptFrontCard extends StatelessWidget {
  const _ExcerptFrontCard({
    required this.workTitle,
    required this.item,
    required this.pose,
  });

  final String workTitle;
  final WorkExcerpt item;
  final _DeckPose pose;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isMobile = MediaQuery.sizeOf(context).width <= 768;
    final bodyFontSize = isMobile ? 15.2 : 16.32;
    final bodyHeight = isMobile ? 2.05 : 2.15;
    final markFontSize = isMobile ? 35.2 : 41.6;
    final textStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: bodyFontSize,
      height: bodyHeight,
      color: palette.textPrimary,
    );

    return Opacity(
      opacity: pose.opacity,
      child: Transform.translate(
        offset: pose.offset,
        child: Transform.rotate(
          angle: pose.angleDeg * math.pi / 180.0,
          alignment: const Alignment(0, 0.8),
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: pose.shadowAlpha),
                  blurRadius: pose.shadowBlur,
                  offset: Offset(0, pose.shadowY),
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
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 5,
                )..layout(maxWidth: innerWidth);
                final hasMore = tp.didExceedMaxLines || tp.height > 160.0;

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
                                fontSize: markFontSize,
                                height: 0.6,
                                color: AsbColors.ochre.withValues(alpha: 0.50),
                              ),
                            ),
                          ),
                          const SizedBox(height: 9),
                          Flexible(
                            child: hasMore
                                ? ShaderMask(
                                    blendMode: BlendMode.dstIn,
                                    shaderCallback: (bounds) =>
                                        const LinearGradient(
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
                                  fontSize: 12.8,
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
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => showAsbExcerptSheet(
                              context,
                              workTitle: workTitle,
                              excerpt: item,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              height: 32,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color:
                                      AsbColors.ochre.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'ادامه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12.8,
                                      fontWeight: FontWeight.w500,
                                      color: palette.foldForeground,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  _NudgingChevron(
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
          ),
        ),
      ),
    );
  }
}

class _NudgingChevron extends StatefulWidget {
  const _NudgingChevron({required this.color});

  final Color color;

  @override
  State<_NudgingChevron> createState() => _NudgingChevronState();
}

class _NudgingChevronState extends State<_NudgingChevron>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      _started = false;
    } else if (!_started) {
      _started = true;
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = AsbSvgIcon(
      AsbIcons.chevronDown,
      size: 15,
      color: widget.color,
    );
    if (MediaQuery.disableAnimationsOf(context)) return icon;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final dy = 4.0 * Curves.easeInOut.transform(_ctrl.value);
          return Transform.translate(
            offset: Offset(0, dy),
            child: child,
          );
        },
        child: icon,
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
          mouseCursor: SystemMouseCursors.click,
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
  return showAsbAdaptiveSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    desktopMaxWidth: 640.0,
    desktopMaxHeightFactor: 0.80,
    barrierColor: const Color(0x9E18140E),
    builder: (sheetCtx) {
      final palette = sheetCtx.asb;
      final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final sheetBg =
          isDark ? const Color(0xFF2A2A2A) : const Color(0xFFFFFDF4);
      final screenH = MediaQuery.sizeOf(sheetCtx).height;
      final bottomInset = isDesktopNative ? 0.0 : MediaQuery.paddingOf(sheetCtx).bottom;
      final fixedHeight = (screenH * 0.76).clamp(320.0, 640.0);

      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          height: isDesktopNative ? null : fixedHeight,
          constraints: isDesktopNative
              ? BoxConstraints(maxHeight: (screenH * 0.80).clamp(320.0, 640.0))
              : null,
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: isDesktopNative
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(24)),
            border: isDesktopNative
                ? Border(
                    top: const BorderSide(color: AsbColors.ochre, width: 3),
                    left: BorderSide(color: palette.border),
                    right: BorderSide(color: palette.border),
                    bottom: BorderSide(color: palette.border),
                  )
                : Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1F1A10).withValues(alpha: 0.24),
                blurRadius: 40,
                offset: isDesktopNative
                    ? const Offset(0, 18)
                    : const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize:
                isDesktopNative ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (!isDesktopNative) ...[
                const SizedBox(height: 8),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AsbColors.ochre.withValues(alpha: 0.60),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
              Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: palette.border),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Semantics(
                      button: true,
                      label: 'بستن پیش‌نمایش متن',
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        key: const ValueKey<String>('excerpt_sheet_close_btn'),
                        onTap: () => Navigator.of(sheetCtx).pop(),
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Center(
                            child: AsbSvgIcon(
                              AsbIcons.close,
                              size: 20,
                              color: palette.textSecondary,
                            ),
                          ),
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
                            fontSize: 35.2,
                            height: 0.6,
                            color: AsbColors.ochre.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),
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
                              fontSize: 13.12,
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
