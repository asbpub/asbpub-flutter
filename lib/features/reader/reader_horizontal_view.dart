import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import 'reader_models.dart';
import 'reader_paginator.dart';
import 'reader_settings_provider.dart';
import 'reader_vertical_view.dart';

/// Outer horizontal clearance reserved on desktop horizontal mode so prose
/// never touches or slips under the left/right edge-arrow buttons (16..56px).
const double kDesktopHorizontalArrowSafeInset = 56.0;

/// Viewport fraction used by mobile horizontal `PageController` so adjacent
/// neighbor pages stay permanently painted at rest when chrome opens.
const double kMobileHorizontalViewportFraction = 0.78;

/// Whether the last page is a standalone `endSection` (`پایان`) page.
bool hasStandaloneEndPage(List<ReaderPageData> pages) {
  if (pages.length <= 1) return false;
  final last = pages.last;
  return last.entries.length == 1 &&
      last.entries.first.kind == ReaderPageEntryKind.endSection;
}

/// Maps a 0-based page index to its 0-based spread index.
int spreadIndexForPage(
  int pageIndex, {
  required bool isDoubleSpread,
  bool hasStandaloneEnd = false,
  int? totalPages,
}) {
  if (pageIndex <= 0) return 0;
  if (!isDoubleSpread) return pageIndex;
  if (hasStandaloneEnd && totalPages != null && totalPages > 1) {
    if (pageIndex >= totalPages - 1) {
      final midCount = math.max(0, totalPages - 2);
      final midSpreads = (midCount + 1) ~/ 2;
      return 1 + midSpreads;
    }
  }
  return 1 + ((pageIndex - 1) ~/ 2);
}

/// Maps a 0-based spread index to its primary (right-hand in RTL) page index.
int primaryPageForSpread(
  int spreadIndex, {
  required bool isDoubleSpread,
  required int totalPages,
  bool hasStandaloneEnd = false,
}) {
  if (totalPages <= 0) return 0;
  if (spreadIndex <= 0) return 0;
  if (!isDoubleSpread) return spreadIndex.clamp(0, totalPages - 1);
  if (hasStandaloneEnd && totalPages > 1) {
    final midCount = math.max(0, totalPages - 2);
    final midSpreads = (midCount + 1) ~/ 2;
    if (spreadIndex >= 1 + midSpreads) return totalPages - 1;
    return (2 * spreadIndex - 1).clamp(0, math.max(0, totalPages - 2));
  }
  return (2 * spreadIndex - 1).clamp(0, totalPages - 1);
}

/// Total number of spreads for [totalPages] pages.
int spreadCountForPages(
  int totalPages, {
  required bool isDoubleSpread,
  bool hasStandaloneEnd = false,
}) {
  if (totalPages <= 0) return 0;
  if (!isDoubleSpread || totalPages == 1) return totalPages;
  if (hasStandaloneEnd) {
    final midCount = math.max(0, totalPages - 2);
    final midSpreads = (midCount + 1) ~/ 2;
    return 1 + midSpreads + 1;
  }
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
            hasStandaloneEnd: hasStandaloneEndPage(widget.pages),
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
    if ((widget.settings.pageTurnAnimation ||
            (!isDesktopNative && widget.chromeVisible)) &&
        widget.controller.hasClients) {
      setState(() {});
    }
  }

  int get _totalSpreads => spreadCountForPages(
        widget.pages.length,
        isDoubleSpread: widget.isDoubleSpread,
        hasStandaloneEnd: hasStandaloneEndPage(widget.pages),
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
    final showCleanBottom = !widget.chromeVisible && !isCoverSpread;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;

        final isDark = t == ReaderThemeKind.dark;
        final desktop = isDesktopNative;
        final vf =
            desktop ? 1.0 : widget.controller.viewportFraction.clamp(0.5, 1.0);
        final pageViewW = fullW / vf;
        final availH = math.max(
          180.0,
          fullH - widget.topChromeHeight - widget.bottomChromeHeight - 20.0,
        );
        final targetScale =
            desktop ? 1.0 : (availH / math.max(1.0, fullH)).clamp(0.76, 0.86);
        final gapCenterY = widget.topChromeHeight +
            (fullH - widget.topChromeHeight - widget.bottomChromeHeight) / 2.0;
        final targetDy = desktop ? 0.0 : (gapCenterY - fullH / 2.0);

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
          child: ColoredBox(
            color: desktop ? t.background : readerStageBackdrop(t),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                // Slot 0: Constant-depth card stage wrapping RTL PageView & edge shadow.
                // On desktop, scale stays 1.0 and dy stays 0.0 (no back-step).
                // On mobile, pages step back with Clip.none so neighbors peek left/right.
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      end: (!desktop && widget.chromeVisible) ? 1.0 : 0.0,
                    ),
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    builder: (context, p, _) {
                      final stageScale = lerpDouble(1.0, targetScale, p)!;
                      final stageDy = targetDy * p;
                      final radius = 16.0 * p;
                      final showFrame = p > 0.005;
                      final showShadow = p <= 0.01 &&
                          widget.settings.pageTurnAnimation &&
                          widget.controller.hasClients &&
                          widget.controller.positions.length == 1 &&
                          widget.controller.position.haveDimensions;

                      return Transform.translate(
                        offset: Offset(0, stageDy),
                        child: Transform.scale(
                          scale: stageScale,
                          child: Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: OverflowBox(
                                  alignment: Alignment.center,
                                  minWidth: pageViewW,
                                  maxWidth: pageViewW,
                                  minHeight: fullH,
                                  maxHeight: fullH,
                                  child: SizedBox(
                                    width: pageViewW,
                                    height: fullH,
                                    child: Directionality(
                                      textDirection: TextDirection.rtl,
                                      child: PageView.builder(
                                        key: _kPageViewKey,
                                        controller: widget.controller,
                                        padEnds: true,
                                        clipBehavior: desktop
                                            ? Clip.hardEdge
                                            : Clip.none,
                                        allowImplicitScrolling: !desktop,
                                        physics: widget.hasActiveSelection
                                            ? const NeverScrollableScrollPhysics()
                                            : const PageScrollPhysics(),
                                        itemCount: totalSpreads,
                                        onPageChanged: (spread) {
                                          setState(
                                              () => _currentSpread = spread);
                                          widget.onSpreadChanged(spread);
                                        },
                                        itemBuilder: (ctx, spreadIdx) {
                                          final pageViewChild = _buildSpread(
                                            ctx,
                                            spreadIdx: spreadIdx,
                                            fullW: fullW,
                                            fullH: fullH,
                                            onTapProse: () =>
                                                _handleProseTapWithZone(fullW),
                                          );

                                          final hasPage = widget
                                                  .controller.hasClients &&
                                              widget.controller.positions
                                                      .length ==
                                                  1 &&
                                              widget.controller.position
                                                  .haveDimensions;
                                          final rawPage = hasPage
                                              ? (widget.controller.page ??
                                                  _currentSpread.toDouble())
                                              : _currentSpread.toDouble();
                                          final distance =
                                              (spreadIdx - rawPage)
                                                  .abs()
                                                  .clamp(0.0, 1.0);

                                          // When chrome is open on mobile, keep
                                          // real adjacent pages permanently
                                          // painted at rest, gently scaled and
                                          // faded, brightening smoothly as they
                                          // swipe to center. When closed, apply
                                          // subtle paper glide.
                                          double depth = 0.0;
                                          double offsetX = 0.0;
                                          double turnScale = 1.0;
                                          double cardOpacity = 1.0;
                                          double dimAlpha = 0.0;
                                          if (showFrame) {
                                            final neighborFade = p * distance;
                                            turnScale =
                                                1.0 - (0.08 * neighborFade);
                                            cardOpacity =
                                                (1.0 - 0.26 * neighborFade)
                                                    .clamp(0.65, 1.0);
                                          } else if (widget
                                                  .settings.pageTurnAnimation &&
                                              hasPage) {
                                            final signedDelta =
                                                spreadIdx - rawPage;
                                            if (signedDelta > 0.001 &&
                                                signedDelta < 1.0) {
                                              depth =
                                                  signedDelta.clamp(0.0, 1.0);
                                              offsetX = -fullW * 0.10 * depth;
                                            }
                                            turnScale = 1.0 - (0.018 * depth);
                                            dimAlpha =
                                                (isDark ? 0.22 : 0.07) * depth;
                                          }

                                          return Transform.translate(
                                            offset: Offset(offsetX, 0),
                                            child: Transform.scale(
                                              scale: turnScale,
                                              child: Opacity(
                                                opacity: cardOpacity,
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            radius),
                                                    border: showFrame
                                                        ? Border.all(
                                                            color: t.barBorder
                                                                .withValues(
                                                                    alpha: p),
                                                            width: 1,
                                                          )
                                                        : null,
                                                    boxShadow: showFrame
                                                        ? [
                                                            BoxShadow(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                alpha: (isDark
                                                                        ? 0.45
                                                                        : 0.16) *
                                                                    p,
                                                              ),
                                                              blurRadius:
                                                                  24 * p,
                                                              offset: Offset(
                                                                  0, 8 * p),
                                                            ),
                                                          ]
                                                        : null,
                                                  ),
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            radius),
                                                    child: Container(
                                                      width: fullW,
                                                      height: fullH,
                                                      color: t.background,
                                                      foregroundDecoration:
                                                          dimAlpha > 0.002
                                                              ? BoxDecoration(
                                                                  color: Colors
                                                                      .black
                                                                      .withValues(
                                                                    alpha:
                                                                        dimAlpha,
                                                                  ),
                                                                )
                                                              : null,
                                                      child: pageViewChild,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: showShadow
                                      ? CustomPaint(
                                          painter: _AsbPageTurnShadowPainter(
                                            pageOffset:
                                                widget.controller.page ??
                                                    _currentSpread.toDouble(),
                                            isDark: isDark,
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Slot 3: Desktop right edge arrow (previous page in RTL, Home-style faint -> ochre hover).
                Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: (isDesktopNative &&
                          !widget.hasActiveSelection &&
                          _currentSpread > 0)
                      ? Center(
                          child: _EdgeArrowButton(
                            theme: t,
                            isRight: true,
                            tooltip: 'صفحه‌ی قبل',
                            onTap: () => _goToSpread(_currentSpread - 1),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 4: Desktop left edge arrow (next page in RTL, Home-style faint -> ochre hover).
                Positioned(
                  left: 16,
                  top: 0,
                  bottom: 0,
                  child: (isDesktopNative &&
                          !widget.hasActiveSelection &&
                          _currentSpread + 1 < totalSpreads)
                      ? Center(
                          child: _EdgeArrowButton(
                            theme: t,
                            isRight: false,
                            tooltip: 'صفحه‌ی بعد',
                            onTap: () => _goToSpread(_currentSpread + 1),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                // Slot 5: Clean reading bottom indicator — single Persian page number ONLY!
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: readerPageNumberBottomOffset(
                    isDesktop: desktop,
                    bottomInset: widget.bottomInset,
                  ),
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
                            fontSize: readerPageNumberFontSize(
                              isDesktop: desktop,
                            ),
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
    final standaloneEnd = hasStandaloneEndPage(widget.pages);
    final rightIdx = primaryPageForSpread(
      spreadIdx,
      isDoubleSpread: widget.isDoubleSpread,
      totalPages: totalPages,
      hasStandaloneEnd: standaloneEnd,
    );

    final outerSafe = isDesktopNative ? kDesktopHorizontalArrowSafeInset : 0.0;
    final usableW = math.max(160.0, fullW - outerSafe * 2.0);

    Widget wrapSafe(Widget child) => outerSafe > 0
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: outerSafe),
            child: child,
          )
        : child;

    if (!widget.isDoubleSpread ||
        isCover ||
        (standaloneEnd && rightIdx == totalPages - 1)) {
      final page = widget.pages[rightIdx];
      return wrapSafe(
        _buildSinglePageContent(
          context,
          page: page,
          fullW: usableW,
          fullH: fullH,
          onTapProse: onTapProse,
          isDoubleHalf: false,
        ),
      );
    }

    final maxPairedIdx = standaloneEnd ? totalPages - 2 : totalPages - 1;
    final leftIdx = rightIdx + 1 <= maxPairedIdx ? rightIdx + 1 : null;
    final halfW = (usableW - 1.0) / 2.0;

    return wrapSafe(
      Row(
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
      ),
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

class _EdgeArrowButton extends StatefulWidget {
  const _EdgeArrowButton({
    required this.theme,
    required this.isRight,
    required this.tooltip,
    required this.onTap,
  });

  final ReaderThemeKind theme;
  final bool isRight;
  final String tooltip;
  final VoidCallback onTap;

  static const String _prevChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 4 L17 12 L9 20"/>'
      '</svg>';

  static const String _nextChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M15 4 L7 12 L15 20"/>'
      '</svg>';

  @override
  State<_EdgeArrowButton> createState() => _EdgeArrowButtonState();
}

class _EdgeArrowButtonState extends State<_EdgeArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: _hovered ? 1.0 : 0.24,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _hovered
                    ? AsbColors.ochre
                    : t.barBackground.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                border: Border.all(
                  color: _hovered ? AsbColors.ochre : t.barBorder,
                ),
              ),
              alignment: Alignment.center,
              child: SvgPicture.string(
                widget.isRight
                    ? _EdgeArrowButton._prevChevronSvg
                    : _EdgeArrowButton._nextChevronSvg,
                width: 19,
                height: 19,
                colorFilter: ColorFilter.mode(
                  _hovered ? const Color(0xFF1A1408) : t.textPrimary,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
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
    final shadowW = 38.0 * (0.4 + 0.6 * strength);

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
