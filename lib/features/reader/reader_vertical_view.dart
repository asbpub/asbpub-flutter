import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import 'reader_models.dart';
import 'reader_paginator.dart';
import 'reader_settings_provider.dart';

/// Height of the subtle tinted divider band between stacked paginated pages in
/// vertical reading mode.
const double kVerticalPageSeparatorHeight = 8.0;

/// Unified page-number font size across horizontal & vertical modes.
double readerPageNumberFontSize({required bool isDesktop}) =>
    isDesktop ? 13.5 : 12.5;

/// Unified bottom offset for the subtle page number indicator.
double readerPageNumberBottomOffset({
  required bool isDesktop,
  required double bottomInset,
}) =>
    isDesktop ? 22.0 : math.max(bottomInset + 6.0, 16.0);

/// Exact scroll stride per page in [ReaderPaginatedVerticalView].
double verticalPageExtent(double viewportHeight) =>
    math.max(160.0, viewportHeight) + kVerticalPageSeparatorHeight;

/// Slightly deeper backdrop visible around the reading card when chrome is open.
Color readerStageBackdrop(ReaderThemeKind theme) => switch (theme) {
      ReaderThemeKind.light => const Color(0xFFE7DEC9),
      ReaderThemeKind.sepia => const Color(0xFFD5C7A6),
      ReaderThemeKind.dark => const Color(0xFF0A0A0A),
    };

/// Shared animated back-step / zoom-out card container used by mobile vertical
/// reader mode. Keeps [child] strictly mounted across chrome toggles so scroll
/// controllers never reset or reflow. Disabled on desktop where the viewport is
/// already large and pages stay full-bleed.
class ReaderBackStepStage extends StatelessWidget {
  const ReaderBackStepStage({
    super.key,
    required this.theme,
    required this.chromeVisible,
    required this.viewportHeight,
    required this.topChromeHeight,
    required this.bottomChromeHeight,
    this.enabled = true,
    required this.child,
  });

  final ReaderThemeKind theme;
  final bool chromeVisible;
  final double viewportHeight;
  final double topChromeHeight;
  final double bottomChromeHeight;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return ColoredBox(color: theme.background, child: child);
    }
    final fullH = math.max(1.0, viewportHeight);
    final availH = math.max(
      180.0,
      fullH - topChromeHeight - bottomChromeHeight - 20.0,
    );
    final targetScale = (availH / fullH).clamp(0.76, 0.88);
    final gapCenterY =
        topChromeHeight + (fullH - topChromeHeight - bottomChromeHeight) / 2.0;
    final targetDy = gapCenterY - fullH / 2.0;
    final isDark = theme == ReaderThemeKind.dark;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: chromeVisible ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: ColoredBox(color: theme.background, child: child),
      builder: (context, p, innerChild) {
        final scale = lerpDouble(1.0, targetScale, p)!;
        final dy = targetDy * p;
        final radius = 16.0 * p;
        final showFrame = p > 0.005;
        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: showFrame
                    ? Border.all(
                        color: theme.barBorder.withValues(alpha: p),
                        width: 1,
                      )
                    : null,
                boxShadow: showFrame
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: (isDark ? 0.45 : 0.16) * p,
                          ),
                          blurRadius: 24 * p,
                          offset: Offset(0, 8 * p),
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: innerChild,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Unified vertical reader that renders the exact same `ReaderPaginator` pages
/// stacked cleanly with fixed `itemExtent`, subtle inter-page separation, and a
/// centered Persian page number between pages — guaranteeing 1:1 page parity
/// with horizontal mode and zero overflow.
class ReaderPaginatedVerticalView extends StatefulWidget {
  const ReaderPaginatedVerticalView({
    super.key,
    required this.pages,
    required this.scrollController,
    required this.settings,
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
    this.onPageIndexChanged,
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
    this.scrollPhysics,
  });

  final List<ReaderPageData> pages;
  final ScrollController scrollController;
  final ReaderSettings settings;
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
  final ValueChanged<int>? onPageIndexChanged;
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
  final ScrollPhysics? scrollPhysics;

  @override
  State<ReaderPaginatedVerticalView> createState() =>
      _ReaderPaginatedVerticalViewState();
}

class _ReaderPaginatedVerticalViewState
    extends State<ReaderPaginatedVerticalView> {
  static const ValueKey<String> _kListKey =
      ValueKey<String>('asb-vertical-paginated-list');

  int _lastReportedPage = -1;
  double _lastExtent = 0.0;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScrollTick);
  }

  @override
  void didUpdateWidget(covariant ReaderPaginatedVerticalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScrollTick);
      widget.scrollController.addListener(_onScrollTick);
    }
    if (!oldWidget.chromeVisible &&
        widget.chromeVisible &&
        !isDesktopNative &&
        widget.scrollController.hasClients &&
        _lastExtent > 0 &&
        widget.pages.isNotEmpty) {
      final offset = widget.scrollController.offset;
      final snapPage = ((offset + _lastExtent * 0.5) / _lastExtent)
          .floor()
          .clamp(0, widget.pages.length - 1)
          .toInt();
      final targetOffset = snapPage * _lastExtent;
      if ((offset - targetOffset).abs() > 1.0) {
        unawaited(
          widget.scrollController.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScrollTick);
    super.dispose();
  }

  void _onScrollTick() {
    if (!mounted || widget.pages.isEmpty || _lastExtent <= 0) return;
    if (!widget.scrollController.hasClients) return;
    final raw =
        ((widget.scrollController.offset + _lastExtent * 0.35) / _lastExtent)
            .floor();
    final idx = raw.clamp(0, widget.pages.length - 1).toInt();
    if (idx != _lastReportedPage) {
      _lastReportedPage = idx;
      widget.onPageIndexChanged?.call(idx);
    }
  }

  void _handleWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrl) {
      widget.onCtrlWheel?.call(event);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.settings.theme;
    final totalPages = widget.pages.length;
    if (totalPages == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth;
        final fullH = constraints.maxHeight;
        final pageExtent = verticalPageExtent(fullH);
        _lastExtent = pageExtent;

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: _handleWheel,
          onPointerDown: widget.onPointerDownForSelection,
          onPointerMove: widget.onPointerMoveForSelection,
          onPointerUp: widget.onPointerUpForSelection,
          onPointerCancel: widget.onPointerCancelForSelection,
          child: ColoredBox(
            color: isDesktopNative ? t.background : readerStageBackdrop(t),
            child: ReaderBackStepStage(
              theme: t,
              chromeVisible: widget.chromeVisible,
              viewportHeight: fullH,
              topChromeHeight: widget.topChromeHeight,
              bottomChromeHeight: widget.bottomChromeHeight,
              enabled: !isDesktopNative,
              child: ListView.builder(
                key: _kListKey,
                controller: widget.scrollController,
                itemExtent: pageExtent,
                cacheExtent: pageExtent * 1.5,
                padding: EdgeInsets.zero,
                physics: widget.hasActiveSelection
                    ? const NeverScrollableScrollPhysics()
                    : (widget.scrollPhysics ??
                        const AlwaysScrollableScrollPhysics()),
                itemCount: totalPages,
                itemBuilder: (ctx, pageIdx) {
                  final page = widget.pages[pageIdx];
                  final isLast = pageIdx >= totalPages - 1;
                  return SizedBox(
                    width: fullW,
                    height: pageExtent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: fullH,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _buildVerticalPageContent(
                                ctx,
                                page: page,
                                fullW: fullW,
                                fullH: fullH,
                              ),
                              if (!page.isCover && !widget.isSampleLocked)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: readerPageNumberBottomOffset(
                                    isDesktop: isDesktopNative,
                                    bottomInset: widget.bottomInset,
                                  ),
                                  child: IgnorePointer(
                                    child: MediaQuery.withNoTextScaling(
                                      child: Text(
                                        PersianUtils.toPersianDigits(
                                          pageIdx + 1,
                                        ),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: readerPageNumberFontSize(
                                            isDesktop: isDesktopNative,
                                          ),
                                          fontWeight: FontWeight.w500,
                                          height: 1.0,
                                          color: t.textSecondary.withValues(
                                            alpha: 0.72,
                                          ),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          height: kVerticalPageSeparatorHeight,
                          child: isLast
                              ? const SizedBox.shrink()
                              : ColoredBox(
                                  color: readerStageBackdrop(t).withValues(
                                    alpha: t == ReaderThemeKind.dark
                                        ? 0.95
                                        : 0.75,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVerticalPageContent(
    BuildContext context, {
    required ReaderPageData page,
    required double fullW,
    required double fullH,
  }) {
    final halfSlack = page.verticalSlack / 2.0;
    final safeTop = widget.contentPaddingTop + halfSlack;
    final safeBottom = widget.contentPaddingBottom + halfSlack;
    final maxColW = widget.isMobile
        ? 700.0
        : widget.settings.widthKind.maxWidth;
    final sidePad = math.max(0.0, (fullW - maxColW) / 2.0);
    final innerH = math.max(
      160.0,
      fullH - widget.contentPaddingTop - widget.contentPaddingBottom,
    );

    if (page.isCover) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onToggleChrome,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: Center(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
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
        onTap: widget.onToggleChrome,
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
        onTap: widget.onToggleChrome,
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
        onTap: widget.onToggleChrome,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            sidePad + widget.gutter,
            widget.contentPaddingTop,
            sidePad + widget.gutter,
            widget.contentPaddingBottom,
          ),
          child: Center(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: widget.buildEndSection(context),
            ),
          ),
        ),
      );
    }

    if (page.isEndOrPaywall) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onToggleChrome,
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
          ),
        ),
      );
    }

    // Standard prose page: strictly top-aligned on the baseline grid.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.onToggleChrome,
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
