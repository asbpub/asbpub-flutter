import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import 'reader_models.dart';
import 'reader_paginator.dart';
import 'reader_settings_provider.dart';

/// Maps a 0-based page index to its 0-based spread index.
int spreadIndexForPage(int pageIndex, {required bool isDoubleSpread}) {
  if (pageIndex <= 0) return 0;
  if (!isDoubleSpread) return pageIndex;
  return 1 + ((pageIndex - 1) ~/ 2);
}

/// Maps a 0-based spread index to its primary (right-hand in RTL) page index.
int primaryPageForSpread(
  int spreadIndex, {
  required bool isDoubleSpread,
  required int totalPages,
}) {
  if (totalPages <= 0) return 0;
  if (spreadIndex <= 0) return 0;
  if (!isDoubleSpread) return spreadIndex.clamp(0, totalPages - 1);
  return (2 * spreadIndex - 1).clamp(0, totalPages - 1);
}

/// Total number of spreads for [totalPages] pages.
int spreadCountForPages(int totalPages, {required bool isDoubleSpread}) {
  if (totalPages <= 0) return 0;
  if (!isDoubleSpread || totalPages == 1) return totalPages;
  return 1 + ((totalPages - 1 + 1) ~/ 2);
}

/// Horizontal RTL page-turning reader view with:
/// - Stable keyed `PageView.builder` (never remounts when chrome toggles!)
/// - Pages framed strictly between full-width top & bottom bars in mobile overview
/// - ZERO bookmark ribbon on page cards
/// - Uniform top & bottom baseline-grid margins across every full prose page
/// - Standalone centered illustration pages (`figurePage`)
/// - Calm lithographic Asb page-turn shadow/depth animation
/// - Clean single Persian page number at bottom when bars are hidden
class ReaderHorizontalView extends StatefulWidget {
  const ReaderHorizontalView({
    super.key,
    required this.pages,
    required this.controller,
    required this.currentSpread,
    required this.settings,
    required this.isDoubleSpread,
    required this.isMobile,
    required this.chromeVisible,
    required this.isSampleLocked,
    required this.topInset,
    required this.bottomInset,
    required this.topChromeHeight,
    required this.bottomChromeHeight,
    required this.gutter,
    required this.contentPaddingTop,
    required this.contentPaddingBottom,
    required this.hasActiveSelection,
    required this.onToggleChrome,
    required this.onSpreadChanged,
    required this.buildCover,
    required this.buildBlockSlice,
    required this.buildFigurePage,
    required this.buildFootnotes,
    required this.buildPaywall,
    required this.buildEndSection,
    this.onPointerDownForSelection,
    this.onPointerMoveForSelection,
    this.onPointerUpForSelection,
    this.onPointerCancelForSelection,
    this.onCtrlWheel,
  });

  final List<ReaderPageData> pages;
  final PageController controller;
  final int currentSpread;
  final ReaderSettings settings;
  final bool isDoubleSpread;
  final bool isMobile;
  final bool chromeVisible;
  final bool isSampleLocked;
  final double topInset;
  final double bottomInset;
  final double topChromeHeight;
  final double bottomChromeHeight;
  final double gutter;
  final double contentPaddingTop;
  final double contentPaddingBottom;
  final bool hasActiveSelection;
  final VoidCallback onToggleChrome;
  final ValueChanged<int> onSpreadChanged;
  final Widget Function(BuildContext context, double availableHeight) buildCover;
  final Widget Function(
    BuildContext context,
    ReaderPageEntry entry,
    double gutter,
    double lineHeightPx,
  ) buildBlockSlice;
  final Widget Function(BuildContext context, ReaderPageEntry entry)
      buildFigurePage;
  final Widget Function(BuildContext context, ReaderPageEntry entry)
      buildFootnotes;
  final Widget Function(BuildContext context) buildPaywall;
  final Widget Function(BuildContext context) buildEndSection;
  final PointerDownEventListener? onPointerDownForSelection;
  final PointerMoveEventListener? onPointerMoveForSelection;
  final PointerUpEventListener? onPointerUpForSelection;
  final PointerCancelEventListener? onPointerCancelForSelection;
  final ValueChanged<PointerSignalEvent>? onCtrlWheel;

  @override
  State<ReaderHorizontalView> createState() => _ReaderHorizontalViewState();
}

class _ReaderHorizontalViewState extends State<ReaderHorizontalView> {
  static const ValueKey<String> _kPageViewKey =
      ValueKey<String>('asb-horizontal-pageview');

  late int _currentSpread;
  bool _hoverLeftEdge = false;
  bool _hoverRightEdge = false;
  DateTime _lastWheelTurnAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastPointerUpGlobalX;

  @override
  void initState() {
    super.initState();
    _currentSpread = widget.currentSpread;
    widget.controller.addListener(_onControllerTick);
  }

  @override
  void didUpdateWidget(covariant ReaderHorizontalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerTick);
      widget.controller.addListener(_onControllerTick);
    }
    final maxSpread = math.max(
      0,
      spreadCountForPages(
            widget.pages.length,
            isDoubleSpread: widget.isDoubleSpread,
          ) -
          1,
    );
    _currentSpread = widget.currentSpread.clamp(0, maxSpread).toInt();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerTick);
    super.dispose();
  }

  void _onControllerTick() {
    if (!mounted) return;
    if (widget.settings.pageTurnAnimation && widget.controller.hasClients) {
      setState(() {});
    }
  }

  int get _totalSpreads => spreadCountForPages(
        widget.pages.length,
        isDoubleSpread: widget.isDoubleSpread,
      );

  void _goToSpread(int target) {
    if (!widget.controller.hasClients) return;
    final clamped = target.clamp(0, math.max(0, _totalSpreads - 1)).toInt();
    if (clamped == _currentSpread) return;
    if (widget.settings.pageTurnAnimation) {
      unawaited(
        widget.controller.animateToPage(
          clamped,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    } else {
      widget.controller.jumpToPage(clamped);
    }
  }

  void _handleProseTapWithZone(double containerWidth) {
    if (widget.hasActiveSelection || widget.chromeVisible) {
      widget.onToggleChrome();
      return;
    }
    final x = _lastPointerUpGlobalX;
    _lastPointerUpGlobalX = null;
    if (x == null || containerWidth <= 0) {
      widget.onToggleChrome();
      return;
    }
    final ratio = (x / containerWidth).clamp(0.0, 1.0);
    // RTL reading: left 24% -> next page, right 24% -> prev page, center 52% -> chrome.
    if (ratio <= 0.24) {
      _goToSpread(_currentSpread + 1);
    } else if (ratio >= 0.76) {
      _goToSpread(_currentSpread - 1);
    } else {
      widget.onToggleChrome();
    }
  }

  void _handleWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrl) {
      widget.onCtrlWheel?.call(event);
      return;
    }
    if (!isDesktopNative || widget.hasActiveSelection) return;
    final dy = event.scrollDelta.dy;
    if (dy.abs() < 4.0) return;
    final now = DateTime.now();
    if (now.difference(_lastWheelTurnAt) < const Duration(milliseconds: 240)) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _lastWheelTurnAt = DateTime.now();
      if (dy > 0) {
        _goToSpread(_currentSpread + 1);
      } else {
        _goToSpread(_currentSpread - 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.settings.theme;
    final totalSpreads = _totalSpreads;
    final totalPages = widget.pages.length;
    if (totalPages == 0) return const SizedBox.shrink();

    final isCoverSpread = _currentSpread == 0;
    final overviewActive =
        widget.chromeVisible && !widget.isDoubleSpread && !isDesktopNative;
    final showCleanBottom = !widget.chromeVisible && !isCoverSpread;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;

        // Calculate exact corridor strictly between top & bottom full-width bars.
        final availOverviewH = math.max(
          140.0,
          fullH - widget.topChromeHeight - widget.bottomChromeHeight - 24.0,
        );
        final targetScale = overviewActive
            ? math.min(0.84, availOverviewH / math.max(1.0, fullH)).clamp(0.54, 0.84)
            : 1.0;
        final targetCenterY =
            widget.topChromeHeight + 12.0 + availOverviewH / 2.0;
        final targetShiftY =
            overviewActive ? (targetCenterY - fullH / 2.0) : 0.0;

        // Keep Stack children order 100% FIXED so PageView NEVER remounts!
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: _handleWheel,
          onPointerUp: (e) {
            _lastPointerUpGlobalX = e.position.dx;
            widget.onPointerUpForSelection?.call(e);
          },
          onPointerDown: widget.onPointerDownForSelection,
          onPointerMove: widget.onPointerMoveForSelection,
          onPointerCancel: widget.onPointerCancelForSelection,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            color: overviewActive ? t.barBackground : t.background,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Slot 0: Adjacent right peek (previous page in RTL overview).
                Positioned.fill(
                  child: (overviewActive && _currentSpread > 0)
                      ? _buildOverviewPeek(
                          page: widget.pages[primaryPageForSpread(
                            _currentSpread - 1,
                            isDoubleSpread: false,
                            totalPages: totalPages,
                          )],
                          side: _PeekSide.right,
                          fullW: fullW,
                          fullH: fullH,
                          scale: targetScale,
                          shiftY: targetShiftY,
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 1: Adjacent left peek (next page in RTL overview).
                Positioned.fill(
                  child: (overviewActive && _currentSpread + 1 < totalSpreads)
                      ? _buildOverviewPeek(
                          page: widget.pages[primaryPageForSpread(
                            _currentSpread + 1,
                            isDoubleSpread: false,
                            totalPages: totalPages,
                          )],
                          side: _PeekSide.left,
                          fullW: fullW,
                          fullH: fullH,
                          scale: targetScale,
                          shiftY: targetShiftY,
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 2: Main RTL PageView with fixed key (never unmounts on chrome toggle!).
                Positioned.fill(
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: PageView.builder(
                      key: _kPageViewKey,
                      controller: widget.controller,
                      physics: widget.hasActiveSelection
                          ? const NeverScrollableScrollPhysics()
                          : const PageScrollPhysics(),
                      itemCount: totalSpreads,
                      onPageChanged: (spread) {
                        setState(() => _currentSpread = spread);
                        widget.onSpreadChanged(spread);
                      },
                      itemBuilder: (ctx, spreadIdx) {
                        final pageViewChild = _buildSpread(
                          ctx,
                          spreadIdx: spreadIdx,
                          fullW: fullW,
                          fullH: fullH,
                          onTapProse: () => _handleProseTapWithZone(fullW),
                        );

                        // Calm Asb lithographic depth for active turn when animated.
                        double turnDepth = 0.0;
                        if (widget.settings.pageTurnAnimation &&
                            !overviewActive &&
                            widget.controller.hasClients &&
                            widget.controller.position.haveDimensions) {
                          final rawPage = widget.controller.page ??
                              _currentSpread.toDouble();
                          final delta = (spreadIdx - rawPage).abs();
                          turnDepth = delta.clamp(0.0, 1.0);
                        }
                        final turnScale = 1.0 - (0.014 * turnDepth);

                        return TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: overviewActive ? 1.0 : 0.0),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (context, tAnim, child) {
                            final curScale = overviewActive
                                ? (1.0 - (1.0 - targetScale) * tAnim)
                                : turnScale;
                            final curShiftY = targetShiftY * tAnim;
                            final borderOpacity = tAnim;
                            final radius = 14.0 * tAnim;
                            return Transform.translate(
                              offset: Offset(0, curShiftY),
                              child: Transform.scale(
                                scale: curScale,
                                child: Container(
                                  width: fullW,
                                  height: fullH,
                                  decoration: BoxDecoration(
                                    color: t.background,
                                    borderRadius: BorderRadius.circular(radius),
                                    boxShadow: borderOpacity > 0.02
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: (t == ReaderThemeKind.dark
                                                        ? 0.48
                                                        : 0.14) *
                                                    borderOpacity,
                                              ),
                                              blurRadius: 24,
                                              offset: const Offset(0, 10),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  foregroundDecoration: borderOpacity > 0.02
                                      ? BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(radius),
                                          border: Border.all(
                                            color: t.barBorder.withValues(
                                              alpha: borderOpacity,
                                            ),
                                            width: 1.2,
                                          ),
                                        )
                                      : null,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      math.max(0.0, radius - 1.0),
                                    ),
                                    child: child,
                                  ),
                                ),
                              ),
                            );
                          },
                          child: pageViewChild,
                        );
                      },
                    ),
                  ),
                ),
                // Slot 3: Calm warm edge shadow during page turn.
                Positioned.fill(
                  child: IgnorePointer(
                    child: (widget.settings.pageTurnAnimation &&
                            !overviewActive &&
                            widget.controller.hasClients &&
                            widget.controller.position.haveDimensions)
                        ? CustomPaint(
                            painter: _AsbPageTurnShadowPainter(
                              pageOffset: widget.controller.page ??
                                  _currentSpread.toDouble(),
                              isDark: t == ReaderThemeKind.dark,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                // Slot 4: Desktop right hover edge arrow (previous page in RTL).
                Positioned(
                  right: 0,
                  top: 84,
                  bottom: 84,
                  width: 56,
                  child: (isDesktopNative && !widget.hasActiveSelection)
                      ? MouseRegion(
                          onEnter: (_) => setState(() => _hoverRightEdge = true),
                          onExit: (_) => setState(() => _hoverRightEdge = false),
                          cursor: _currentSpread > 0
                              ? SystemMouseCursors.click
                              : SystemMouseCursors.basic,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: _currentSpread > 0
                                ? () => _goToSpread(_currentSpread - 1)
                                : null,
                            child: Center(
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 160),
                                opacity:
                                    (_hoverRightEdge && _currentSpread > 0)
                                        ? 1.0
                                        : 0.0,
                                child: _EdgeArrowButton(
                                  theme: t,
                                  isRight: true,
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 5: Desktop left hover edge arrow (next page in RTL).
                Positioned(
                  left: 0,
                  top: 84,
                  bottom: 84,
                  width: 56,
                  child: (isDesktopNative && !widget.hasActiveSelection)
                      ? MouseRegion(
                          onEnter: (_) => setState(() => _hoverLeftEdge = true),
                          onExit: (_) => setState(() => _hoverLeftEdge = false),
                          cursor: _currentSpread + 1 < totalSpreads
                              ? SystemMouseCursors.click
                              : SystemMouseCursors.basic,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: _currentSpread + 1 < totalSpreads
                                ? () => _goToSpread(_currentSpread + 1)
                                : null,
                            child: Center(
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 160),
                                opacity: (_hoverLeftEdge &&
                                        _currentSpread + 1 < totalSpreads)
                                    ? 1.0
                                    : 0.0,
                                child: _EdgeArrowButton(
                                  theme: t,
                                  isRight: false,
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 6: Clean reading bottom indicator — single Persian page number ONLY!
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: math.max(widget.bottomInset, 12.0),
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: showCleanBottom ? 1.0 : 0.0,
                      child: MediaQuery.withNoTextScaling(
                        child: Text(
                          widget.isSampleLocked
                              ? 'نمونه'
                              : PersianUtils.toPersianDigits(_currentSpread + 1),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w500,
                            height: 1.0,
                            color: t.textSecondary.withValues(alpha: 0.72),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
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

  Widget _buildOverviewPeek({
    required ReaderPageData page,
    required _PeekSide side,
    required double fullW,
    required double fullH,
    required double scale,
    required double shiftY,
  }) {
    final t = widget.settings.theme;
    final shiftX = side == _PeekSide.left
        ? -fullW * (scale + 0.045)
        : fullW * (scale + 0.045);
    return IgnorePointer(
      child: Transform.translate(
        offset: Offset(shiftX, shiftY),
        child: Transform.scale(
          scale: scale,
          child: Container(
            width: fullW,
            height: fullH,
            decoration: BoxDecoration(
              color: t.background.withValues(
                alpha: t == ReaderThemeKind.dark ? 0.78 : 0.88,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: t.barBorder.withValues(alpha: 0.85),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Opacity(
                opacity: 0.36,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    widget.gutter,
                    widget.contentPaddingTop + page.verticalSlack / 2.0,
                    widget.gutter,
                    widget.contentPaddingBottom + page.verticalSlack / 2.0,
                  ),
                  child: (page.isCover || page.isFigurePage)
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            for (final e in page.entries.take(4))
                              if (e.block != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    e.block!.plainText,
                                    maxLines: 3,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      fontFamily:
                                          widget.settings.font.fontFamily,
                                      fontSize: widget.settings.font
                                          .effectiveFontSize(
                                        widget.settings.fontSize,
                                        isMobile: widget.isMobile,
                                      ),
                                      height: 1.7,
                                      color: t.textSecondary,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpread(
    BuildContext context, {
    required int spreadIdx,
    required double fullW,
    required double fullH,
    required VoidCallback onTapProse,
  }) {
    final t = widget.settings.theme;
    final totalPages = widget.pages.length;
    final isCover = spreadIdx == 0;
    final rightIdx = primaryPageForSpread(
      spreadIdx,
      isDoubleSpread: widget.isDoubleSpread,
      totalPages: totalPages,
    );

    if (!widget.isDoubleSpread || isCover) {
      final page = widget.pages[rightIdx];
      return _buildSinglePageContent(
        context,
        page: page,
        fullW: fullW,
        fullH: fullH,
        onTapProse: onTapProse,
        isDoubleHalf: false,
      );
    }

    final leftIdx = rightIdx + 1 < totalPages ? rightIdx + 1 : null;
    final halfW = (fullW - 1.0) / 2.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _buildSinglePageContent(
            context,
            page: widget.pages[rightIdx],
            fullW: halfW,
            fullH: fullH,
            onTapProse: onTapProse,
            isDoubleHalf: true,
          ),
        ),
        Container(
          width: 1,
          margin: EdgeInsets.symmetric(
            vertical: math.max(widget.contentPaddingTop, 28.0),
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                t.barBorder.withValues(alpha: 0.0),
                t.barBorder.withValues(alpha: 0.85),
                t.barBorder.withValues(alpha: 0.85),
                t.barBorder.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.12, 0.88, 1.0],
            ),
          ),
        ),
        Expanded(
          child: leftIdx != null
              ? _buildSinglePageContent(
                  context,
                  page: widget.pages[leftIdx],
                  fullW: halfW,
                  fullH: fullH,
                  onTapProse: onTapProse,
                  isDoubleHalf: true,
                )
              : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: onTapProse,
                  child: const SizedBox.expand(),
                ),
        ),
      ],
    );
  }

  Widget _buildSinglePageContent(
    BuildContext context, {
    required ReaderPageData page,
    required double fullW,
    required double fullH,
    required VoidCallback onTapProse,
    required bool isDoubleHalf,
  }) {
    final halfSlack = page.verticalSlack / 2.0;
    final safeTop = widget.contentPaddingTop + halfSlack;
    final safeBottom = widget.contentPaddingBottom + halfSlack;
    final maxColW = widget.isMobile
        ? 700.0
        : (isDoubleHalf ? 640.0 : widget.settings.widthKind.maxWidth);
    final sidePad = math.max(0.0, (fullW - maxColW) / 2.0);
    final innerH = math.max(160.0, fullH - widget.contentPaddingTop - widget.contentPaddingBottom);

    if (page.isCover) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: innerH),
            child: Center(
              child: widget.buildCover(context, innerH),
            ),
          ),
        ),
      );
    }

    if (page.isFigurePage) {
      final entry = page.entries.first;
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: Center(
            child: widget.buildFigurePage(context, entry),
          ),
        ),
      );
    }

    if (page.entries.length == 1 &&
        page.entries.first.kind == ReaderPageEntryKind.footnotes) {
      final entry = page.entries.first;
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: ClipRect(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              sidePad + widget.gutter,
              widget.contentPaddingTop,
              sidePad + widget.gutter,
              widget.contentPaddingBottom,
            ),
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: widget.buildFootnotes(context, entry),
            ),
          ),
        ),
      );
    }

    if (page.entries.length == 1 &&
        page.entries.first.kind == ReaderPageEntryKind.endSection) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: innerH),
            child: Center(
              child: widget.buildEndSection(context),
            ),
          ),
        ),
      );
    }

    if (page.isEndOrPaywall) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              for (final e in page.entries)
                if (e.kind == ReaderPageEntryKind.paywall)
                  widget.buildPaywall(context)
                else if (e.kind == ReaderPageEntryKind.footnotes)
                  widget.buildFootnotes(context, e)
                else if (e.kind == ReaderPageEntryKind.endSection)
                  widget.buildEndSection(context),
            ],
          ),
        ),
      );
    }

    // Standard prose page: STRICTLY top-aligned on the baseline grid.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTapProse,
      child: ClipRect(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            sidePad,
            safeTop,
            sidePad,
            safeBottom,
          ),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                for (final e in page.entries)
                  if (e.kind == ReaderPageEntryKind.blockSlice &&
                      e.block != null)
                    widget.buildBlockSlice(
                      context,
                      e,
                      widget.gutter,
                      page.lineHeightPx,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _PeekSide { left, right }

class _EdgeArrowButton extends StatelessWidget {
  const _EdgeArrowButton({
    required this.theme,
    required this.isRight,
  });

  final ReaderThemeKind theme;
  final bool isRight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 52,
      decoration: BoxDecoration(
        color: theme.barBackground.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.barBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: theme == ReaderThemeKind.dark ? 0.35 : 0.08,
            ),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Icon(
          isRight ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
          color: theme.textSecondary,
          size: 22,
        ),
      ),
    );
  }
}

/// Calm warm lithographic shadow painted along the active turning edge.
class _AsbPageTurnShadowPainter extends CustomPainter {
  const _AsbPageTurnShadowPainter({
    required this.pageOffset,
    required this.isDark,
  });

  final double pageOffset;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final frac = pageOffset - pageOffset.floorToDouble();
    if (frac <= 0.004 || frac >= 0.996) return;

    final foldX = size.width * frac;
    final strength = math.sin(frac * math.pi);
    final shadowW = 42.0 * (0.4 + 0.6 * strength);

    final shadowRect = Rect.fromLTWH(
      (foldX - shadowW).clamp(0.0, size.width),
      0,
      shadowW,
      size.height,
    );
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.black.withValues(alpha: 0.0),
          Colors.black.withValues(alpha: (isDark ? 0.34 : 0.14) * strength),
        ],
      ).createShader(shadowRect);
    canvas.drawRect(shadowRect, shadowPaint);
  }

  @override
  bool shouldRepaint(covariant _AsbPageTurnShadowPainter oldDelegate) {
    return (oldDelegate.pageOffset - pageOffset).abs() > 0.001 ||
        oldDelegate.isDark != isDark;
  }
}
