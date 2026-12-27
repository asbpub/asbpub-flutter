import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import 'reader_models.dart';
import 'reader_overlays.dart';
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

/// Horizontal RTL page-turning reader view matching Fidibo (mobile overview +
/// bookmark ribbon + quiet single page number) and Taaghche (desktop single /
/// double spread + subtle page counter + hover arrows + stacked header on reveal).
class ReaderHorizontalView extends StatefulWidget {
  const ReaderHorizontalView({
    super.key,
    required this.pages,
    required this.controller,
    required this.settings,
    required this.isDoubleSpread,
    required this.isMobile,
    required this.chromeVisible,
    required this.isSampleLocked,
    required this.workTitle,
    required this.workAuthor,
    required this.topInset,
    required this.bottomInset,
    required this.gutter,
    required this.contentPaddingTop,
    required this.contentPaddingBottom,
    required this.hasActiveSelection,
    required this.isPageBookmarked,
    required this.onTogglePageBookmark,
    required this.onToggleChrome,
    required this.onSpreadChanged,
    required this.buildCover,
    required this.buildBlockSlice,
    required this.buildFootnotes,
    required this.buildPaywall,
    required this.buildEndSection,
    this.onTapNoteOutside,
    this.onPointerDownForSelection,
    this.onPointerMoveForSelection,
    this.onPointerUpForSelection,
    this.onPointerCancelForSelection,
    this.onCtrlWheel,
  });

  final List<ReaderPageData> pages;
  final PageController controller;
  final ReaderSettings settings;
  final bool isDoubleSpread;
  final bool isMobile;
  final bool chromeVisible;
  final bool isSampleLocked;
  final String workTitle;
  final String workAuthor;
  final double topInset;
  final double bottomInset;
  final double gutter;
  final double contentPaddingTop;
  final double contentPaddingBottom;
  final bool hasActiveSelection;
  final bool Function(ReaderPageData page) isPageBookmarked;
  final ValueChanged<ReaderPageData> onTogglePageBookmark;
  final VoidCallback onToggleChrome;
  final ValueChanged<int> onSpreadChanged;
  final Widget Function(BuildContext context, double availableHeight) buildCover;
  final Widget Function(
    BuildContext context,
    ReaderPageEntry entry,
    double gutter,
  ) buildBlockSlice;
  final Widget Function(BuildContext context) buildFootnotes;
  final Widget Function(BuildContext context) buildPaywall;
  final Widget Function(BuildContext context) buildEndSection;
  final VoidCallback? onTapNoteOutside;
  final PointerDownEventListener? onPointerDownForSelection;
  final PointerMoveEventListener? onPointerMoveForSelection;
  final PointerUpEventListener? onPointerUpForSelection;
  final PointerCancelEventListener? onPointerCancelForSelection;
  final ValueChanged<PointerSignalEvent>? onCtrlWheel;

  @override
  State<ReaderHorizontalView> createState() => _ReaderHorizontalViewState();
}

class _ReaderHorizontalViewState extends State<ReaderHorizontalView> {
  int _currentSpread = 0;
  bool _hoverLeftEdge = false;
  bool _hoverRightEdge = false;
  DateTime _lastWheelTurnAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastPointerUpGlobalX;

  @override
  void initState() {
    super.initState();
    _currentSpread = widget.controller.initialPage;
    widget.controller.addListener(_onControllerTick);
  }

  @override
  void didUpdateWidget(covariant ReaderHorizontalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerTick);
      widget.controller.addListener(_onControllerTick);
      _currentSpread = widget.controller.hasClients
          ? (widget.controller.page?.round() ?? widget.controller.initialPage)
          : widget.controller.initialPage;
    }
    final maxSpread = math.max(
      0,
      spreadCountForPages(
            widget.pages.length,
            isDoubleSpread: widget.isDoubleSpread,
          ) -
          1,
    );
    if (_currentSpread > maxSpread) {
      _currentSpread = maxSpread;
    }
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

    final primaryIdx = primaryPageForSpread(
      _currentSpread,
      isDoubleSpread: widget.isDoubleSpread,
      totalPages: totalPages,
    );
    final currentPage = widget.pages[primaryIdx];
    final isCoverSpread = _currentSpread == 0;
    final secondIdx = (widget.isDoubleSpread &&
            !isCoverSpread &&
            primaryIdx + 1 < totalPages)
        ? primaryIdx + 1
        : null;

    final overviewActive = widget.chromeVisible && !widget.isDoubleSpread;
    final showCleanBottom = !widget.chromeVisible && !isCoverSpread;

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;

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
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Adjacent page peeks in Fidibo overview mode (mobile/single only).
              if (overviewActive && _currentSpread > 0)
                _buildOverviewPeek(
                  page: widget.pages[primaryPageForSpread(
                    _currentSpread - 1,
                    isDoubleSpread: false,
                    totalPages: totalPages,
                  )],
                  side: _PeekSide.right,
                  fullW: fullW,
                  fullH: fullH,
                ),
              if (overviewActive && _currentSpread + 1 < totalSpreads)
                _buildOverviewPeek(
                  page: widget.pages[primaryPageForSpread(
                    _currentSpread + 1,
                    isDoubleSpread: false,
                    totalPages: totalPages,
                  )],
                  side: _PeekSide.left,
                  fullW: fullW,
                  fullH: fullH,
                ),

              // Main RTL PageView (single page or desktop 2-page spread).
              Directionality(
                textDirection: TextDirection.rtl,
                child: PageView.builder(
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
                      overviewActive: overviewActive,
                      isActiveSpread: spreadIdx == _currentSpread,
                      onTapProse: () => _handleProseTapWithZone(fullW),
                    );
                    if (!overviewActive) return pageViewChild;
                    return Center(
                      child: AnimatedScale(
                        scale: 0.86,
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        child: Container(
                          width: fullW,
                          height: fullH,
                          decoration: BoxDecoration(
                            color: t.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: t.border.withValues(alpha: 0.9),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: t == ReaderThemeKind.dark ? 0.45 : 0.14,
                                ),
                                blurRadius: 28,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                pageViewChild,
                                // Fidibo-style tappable bookmark ribbon on overview card.
                                if (spreadIdx > 0)
                                  Positioned(
                                    left: 16,
                                    top: 0,
                                    child: _OverviewBookmarkRibbon(
                                      isBookmarked: widget.isPageBookmarked(
                                        widget.pages[primaryPageForSpread(
                                          spreadIdx,
                                          isDoubleSpread: false,
                                          totalPages: totalPages,
                                        )],
                                      ),
                                      theme: t,
                                      onTap: () => widget.onTogglePageBookmark(
                                        widget.pages[primaryPageForSpread(
                                          spreadIdx,
                                          isDoubleSpread: false,
                                          totalPages: totalPages,
                                        )],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Realistic paper-curl shading overlay synced 1:1 with PageController.
              if (widget.settings.pageTurnAnimation &&
                  !overviewActive &&
                  widget.controller.hasClients)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _PageCurlOverlayPainter(
                      pageOffset:
                          widget.controller.page ?? _currentSpread.toDouble(),
                      isDark: t == ReaderThemeKind.dark,
                      isDoubleSpread: widget.isDoubleSpread,
                    ),
                  ),
                ),

              // Quiet bookmark indicator at top-left during clean reading.
              if (!widget.chromeVisible &&
                  !isCoverSpread &&
                  !widget.isDoubleSpread &&
                  widget.isPageBookmarked(currentPage))
                Positioned(
                  left: 20,
                  top: 0,
                  child: IgnorePointer(
                    child: _StaticBookmarkRibbon(
                      height: widget.topInset + 22,
                    ),
                  ),
                ),

              // Desktop quiet 2-line stacked title (only when chrome revealed!).
              if (isDesktopNative && widget.chromeVisible && !isCoverSpread)
                Positioned(
                  top: widget.topInset + 64,
                  left: 24,
                  right: 24,
                  child: IgnorePointer(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.workTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: t.textPrimary.withValues(alpha: 0.72),
                            height: 1.35,
                          ),
                        ),
                        if (widget.workAuthor.trim().isNotEmpty)
                          Text(
                            widget.workAuthor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              color: t.textSecondary.withValues(alpha: 0.72),
                              height: 1.3,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

              // Desktop hover < / > edge arrows.
              if (isDesktopNative && !widget.hasActiveSelection) ...[
                // Right edge -> previous page (RTL)
                Positioned(
                  right: 0,
                  top: 84,
                  bottom: 84,
                  width: 56,
                  child: MouseRegion(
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
                              (_hoverRightEdge && _currentSpread > 0) ? 1.0 : 0.0,
                          child: _EdgeArrowButton(
                            theme: t,
                            isRight: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Left edge -> next page (RTL)
                Positioned(
                  left: 0,
                  top: 84,
                  bottom: 84,
                  width: 56,
                  child: MouseRegion(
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
                  ),
                ),
              ],

              // Clean reading bottom indicator:
              // Mobile: quiet centered single Persian page number ONLY (no line, no %).
              // Desktop: centered "۱۶۷ از ۳۱۸" (or spread range) + 2px ochre hairline.
              if (showCleanBottom)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: math.max(widget.bottomInset, 10.0),
                  child: IgnorePointer(
                    child: _CleanBottomPageIndicator(
                      theme: t,
                      isDesktop: isDesktopNative,
                      isSampleLocked: widget.isSampleLocked,
                      primaryPageNumber: primaryIdx + 1,
                      secondPageNumber: secondIdx != null ? secondIdx + 1 : null,
                      totalPages: totalPages,
                      progressPercent: currentPage.percent,
                    ),
                  ),
                ),
            ],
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
  }) {
    final t = widget.settings.theme;
    final shiftX = side == _PeekSide.left ? -fullW * 0.905 : fullW * 0.905;
    return IgnorePointer(
      child: Center(
        child: Transform.translate(
          offset: Offset(shiftX, 0),
          child: Transform.scale(
            scale: 0.86,
            child: Container(
              width: fullW,
              height: fullH,
              decoration: BoxDecoration(
                color: t.cardSurface.withValues(
                  alpha: t == ReaderThemeKind.dark ? 0.85 : 0.95,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: t.border.withValues(alpha: 0.7),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Opacity(
                  opacity: 0.42,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      widget.gutter,
                      widget.contentPaddingTop,
                      widget.gutter,
                      widget.contentPaddingBottom,
                    ),
                    child: page.isCover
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
      ),
    );
  }

  Widget _buildSpread(
    BuildContext context, {
    required int spreadIdx,
    required double fullW,
    required double fullH,
    required bool overviewActive,
    required bool isActiveSpread,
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
        // Right page in RTL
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
        // Quiet book spine divider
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
                t.border.withValues(alpha: 0.0),
                t.border.withValues(alpha: 0.85),
                t.border.withValues(alpha: 0.85),
                t.border.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.12, 0.88, 1.0],
            ),
          ),
        ),
        // Left page in RTL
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
    final safeTop = widget.contentPaddingTop;
    final safeBottom = widget.contentPaddingBottom;
    final maxColW = widget.isMobile
        ? 700.0
        : (isDoubleHalf ? 640.0 : widget.settings.widthKind.maxWidth);
    final sidePad = math.max(0.0, (fullW - maxColW) / 2.0);
    final innerH = math.max(160.0, fullH - safeTop - safeBottom);

    if (page.isCover) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            safeTop,
            sidePad + widget.gutter,
            safeBottom,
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

    if (page.isEndOrPaywall) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTapProse,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            safeTop,
            sidePad + widget.gutter,
            safeBottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              for (final e in page.entries)
                if (e.kind == ReaderPageEntryKind.paywall)
                  widget.buildPaywall(context)
                else if (e.kind == ReaderPageEntryKind.footnotes)
                  widget.buildFootnotes(context)
                else if (e.kind == ReaderPageEntryKind.endSection)
                  widget.buildEndSection(context),
            ],
          ),
        ),
      );
    }

    // Standard prose page: STRICTLY top-aligned (never vertically centered).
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
                    widget.buildBlockSlice(context, e, widget.gutter),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _PeekSide { left, right }

class _CleanBottomPageIndicator extends StatelessWidget {
  const _CleanBottomPageIndicator({
    required this.theme,
    required this.isDesktop,
    required this.isSampleLocked,
    required this.primaryPageNumber,
    required this.secondPageNumber,
    required this.totalPages,
    required this.progressPercent,
  });

  final ReaderThemeKind theme;
  final bool isDesktop;
  final bool isSampleLocked;
  final int primaryPageNumber;
  final int? secondPageNumber;
  final int totalPages;
  final double progressPercent;

  @override
  Widget build(BuildContext context) {
    final p1 = PersianUtils.toPersianDigits(primaryPageNumber);
    final total = PersianUtils.toPersianDigits(totalPages);

    if (!isDesktop) {
      // Mobile clean state: quiet centered single Persian page number ONLY.
      return MediaQuery.withNoTextScaling(
        child: Text(
          isSampleLocked ? 'نمونه' : p1,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
            height: 1.0,
            color: theme.textSecondary.withValues(alpha: 0.65),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    // Desktop clean state: "۱۶۷ از ۳۱۸" + thin 2px ochre hairline underneath.
    final label = isSampleLocked
        ? 'نمونه'
        : (secondPageNumber != null
            ? '$p1 و ${PersianUtils.toPersianDigits(secondPageNumber!)} از $total'
            : '$p1 از $total');

    return MediaQuery.withNoTextScaling(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12.0,
              fontWeight: FontWeight.w500,
              height: 1.2,
              color: theme.textSecondary.withValues(alpha: 0.72),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (!isSampleLocked) ...[
            const SizedBox(height: 6),
            Container(
              width: 260,
              height: 2,
              alignment: AlignmentDirectional.centerStart,
              decoration: BoxDecoration(
                color: theme.border.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(2),
              ),
              child: FractionallySizedBox(
                widthFactor: (progressPercent / 100.0).clamp(0.0, 1.0),
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    color: AsbColors.ochre.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OverviewBookmarkRibbon extends StatelessWidget {
  const _OverviewBookmarkRibbon({
    required this.isBookmarked,
    required this.theme,
    required this.onTap,
  });

  final bool isBookmarked;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isBookmarked ? 'برداشتن نشان صفحه' : 'نشان کردن صفحه',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 44,
            child: Align(
              alignment: Alignment.topCenter,
              child: SvgPicture.string(
                isBookmarked
                    ? ReaderOverlaySvgs.bookmarkFilled
                    : ReaderOverlaySvgs.bookmarkOutline,
                width: 22,
                height: 26,
                colorFilter: ColorFilter.mode(
                  isBookmarked
                      ? AsbColors.ochre
                      : theme.textSecondary.withValues(alpha: 0.55),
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

class _StaticBookmarkRibbon extends StatelessWidget {
  const _StaticBookmarkRibbon({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      ReaderOverlaySvgs.bookmarkFilled,
      width: 14,
      height: math.max(18.0, math.min(26.0, height * 0.55)),
      colorFilter: ColorFilter.mode(
        AsbColors.ochre.withValues(alpha: 0.85),
        BlendMode.srcIn,
      ),
    );
  }
}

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
        color: theme.cardSurface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.border),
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
      child: Icon(
        isRight ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
        color: theme.textSecondary,
        size: 22,
      ),
    );
  }
}

/// Subtle, 60fps paper-curl fold shading painted along the active page turn.
class _PageCurlOverlayPainter extends CustomPainter {
  const _PageCurlOverlayPainter({
    required this.pageOffset,
    required this.isDark,
    required this.isDoubleSpread,
  });

  final double pageOffset;
  final bool isDark;
  final bool isDoubleSpread;

  @override
  void paint(Canvas canvas, Size size) {
    final frac = pageOffset - pageOffset.floorToDouble();
    if (frac <= 0.004 || frac >= 0.996) return;

    // In RTL PageView, advancing moves content rightward; fold edge tracks frac.
    final foldX = size.width * frac;
    final curlStrength = math.sin(frac * math.pi);
    final shadowWidth = (isDoubleSpread ? 68.0 : 54.0) * (0.45 + 0.55 * curlStrength);

    final shadowRect = Rect.fromLTWH(
      (foldX - shadowWidth).clamp(0.0, size.width),
      0,
      shadowWidth,
      size.height,
    );
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.black.withValues(alpha: 0.0),
          Colors.black.withValues(
            alpha: (isDark ? 0.38 : 0.18) * curlStrength,
          ),
        ],
      ).createShader(shadowRect);
    canvas.drawRect(shadowRect, shadowPaint);

    // Warm paper highlight rim along the turning spine.
    final rimWidth = 10.0 * curlStrength;
    final rimRect = Rect.fromLTWH(
      foldX.clamp(0.0, math.max(0.0, size.width - rimWidth)),
      0,
      rimWidth,
      size.height,
    );
    final rimPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.white.withValues(
            alpha: (isDark ? 0.08 : 0.32) * curlStrength,
          ),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(rimRect);
    canvas.drawRect(rimRect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _PageCurlOverlayPainter oldDelegate) {
    return (oldDelegate.pageOffset - pageOffset).abs() > 0.001 ||
        oldDelegate.isDark != isDark ||
        oldDelegate.isDoubleSpread != isDoubleSpread;
  }
}
