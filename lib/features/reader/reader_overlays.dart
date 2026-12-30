import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_footnote_popover.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import 'reader_models.dart';
import 'reader_settings_provider.dart';

/// Verbatim inline SVGs extracted from `asbpub/templates/template.html`.
abstract final class ReaderOverlaySvgs {
  static const String close =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>';

  static const String settingsGear =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="3"/>'
      '<path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>'
      '</svg>';

  static const String tocList =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
      '<line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/>'
      '<line x1="3" y1="6" x2="3.01" y2="6"/><line x1="3" y1="12" x2="3.01" y2="12"/><line x1="3" y1="18" x2="3.01" y2="18"/>'
      '</svg>';

  static const String search =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
      '<circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/>'
      '</svg>';

  static const String notebook =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M2 6h4"/>'
      '<path d="M2 10h4"/>'
      '<path d="M2 14h4"/>'
      '<path d="M2 18h4"/>'
      '<rect width="16" height="20" x="4" y="2" rx="2"/>'
      '<path d="M9.5 8h5"/>'
      '<path d="M9.5 12H16"/>'
      '<path d="M9.5 16H14"/>'
      '</svg>';

  static const String offlineDownload =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<line x1="12" y1="3" x2="12" y2="15"/>'
      '<polyline points="8 11 12 15 16 11"/>'
      '<path d="M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/>'
      '</svg>';

  static const String offlineSaved =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<polyline points="8 12 11 15 16 9"/>'
      '</svg>';

  static const String bookmarkOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/>'
      '</svg>';

  static const String bookmarkFilled =
      '<svg viewBox="5 3 14 18" fill="currentColor">'
      '<path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/>'
      '</svg>';

  static const String noteIcon =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M16 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8Z"/>'
      '<path d="M15 3v4a2 2 0 0 0 2 2h4"/>'
      '<path d="M8 13h8"/>'
      '<path d="M8 17h5"/>'
      '</svg>';

  static const String shareQuote =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/>'
      '<line x1="8.59" y1="13.51" x2="15.42" y2="17.49"/>'
      '<line x1="15.41" y1="6.51" x2="8.59" y2="10.49"/>'
      '</svg>';

  static const String editPencil =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 20h9"/><path d="M16.5 3.5a2.121 2.121 0 1 1 3 3L7 19l-4 1 1-4L16.5 3.5z"/>'
      '</svg>';

  static const String trash =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<polyline points="3 6 5 6 21 6"/>'
      '<path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>'
      '</svg>';

  static const String enterFullscreen =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M8 3H5a2 2 0 0 0-2 2v3m18 0V5a2 2 0 0 0-2-2h-3m0 18h3a2 2 0 0 0 2-2v-3M3 16v3a2 2 0 0 0 2 2h3"/>'
      '</svg>';

  static const String exitFullscreen =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M8 3v3a2 2 0 0 1-2 2H3m18 0h-3a2 2 0 0 1-2-2V3m0 18v-3a2 2 0 0 1 2-2h3M3 16h3a2 2 0 0 1 2 2v3"/>'
      '</svg>';

  static String leadingPreset(double scale) {
    if (scale <= 0.92) {
      return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
          '<path d="M4 8h16"/><path d="M4 12h16"/><path d="M4 16h16"/></svg>';
    }
    if (scale <= 1.05) {
      return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
          '<path d="M4 7h16"/><path d="M4 12h16"/><path d="M4 17h16"/></svg>';
    }
    if (scale <= 1.18) {
      return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
          '<path d="M4 6h16"/><path d="M4 12h16"/><path d="M4 18h16"/></svg>';
    }
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
        '<path d="M4 5h16"/><path d="M4 12h16"/><path d="M4 19h16"/></svg>';
  }
}

/// Floating charcoal top bar mirrored 1:1 from `#ereader-top-bar`:
/// Full-width theme-shifted top bar for the Asb reader:
/// Center dot-separated tools (`× • ⚙ • [⛶ •] ≡ • 🔍 • 📓`) with NO download button.
/// On wide desktop, work title sits at start (right) and author sits at end (left).
class ReaderTopBarPill extends StatelessWidget {
  const ReaderTopBarPill({
    super.key,
    required this.theme,
    this.isOfflineSaved = false,
    required this.onClose,
    required this.onSettings,
    required this.onToc,
    required this.onSearch,
    required this.onNotebook,
    this.onToggleOffline,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.workTitle = '',
    this.workAuthor = '',
    this.topInset = 0.0,
  });

  final ReaderThemeKind theme;
  final bool isOfflineSaved;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onToc;
  final VoidCallback onSearch;
  final VoidCallback onNotebook;
  final VoidCallback? onToggleOffline;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final String workTitle;
  final String workAuthor;
  final double topInset;

  Widget _brandDot() => Container(
        width: 1,
        height: 14,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        color: AsbColors.ochre.withValues(alpha: 0.28),
      );

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final showDesktopMeta = isDesktopNative &&
        screenW >= 760 &&
        (workTitle.trim().isNotEmpty || workAuthor.trim().isNotEmpty);
    final iconColor = theme.textPrimary;
    final splash = AsbColors.ochre.withValues(alpha: 0.14);

    final toolsRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PillSvgIcon(
          svg: ReaderOverlaySvgs.close,
          tooltip: 'خروج از حالت مطالعه',
          size: 36,
          iconSize: 19,
          color: iconColor,
          splashColor: AsbColors.highlightRed.withValues(alpha: 0.18),
          onTap: onClose,
        ),
        _brandDot(),
        _PillSvgIcon(
          svg: ReaderOverlaySvgs.settingsGear,
          tooltip: 'تنظیمات مطالعه',
          size: 36,
          iconSize: 18,
          color: iconColor,
          splashColor: splash,
          onTap: onSettings,
        ),
        if (onToggleFullscreen != null) ...[
          _brandDot(),
          _PillSvgIcon(
            svg: isFullscreen
                ? ReaderOverlaySvgs.exitFullscreen
                : ReaderOverlaySvgs.enterFullscreen,
            tooltip: isFullscreen
                ? 'خروج از تمام‌صفحه (\u2066Esc\u2069)'
                : 'نمای تمام‌صفحه (\u2066F11\u2069)',
            size: 36,
            iconSize: 18,
            color: isFullscreen ? AsbColors.ochre : iconColor,
            splashColor: splash,
            onTap: onToggleFullscreen!,
          ),
        ],
        _brandDot(),
        _PillSvgIcon(
          svg: ReaderOverlaySvgs.tocList,
          tooltip: 'فهرست مطالب',
          size: 36,
          iconSize: 18,
          color: iconColor,
          splashColor: splash,
          onTap: onToc,
        ),
        _brandDot(),
        _PillSvgIcon(
          svg: ReaderOverlaySvgs.search,
          tooltip: 'جست‌وجو در متن',
          size: 36,
          iconSize: 18,
          color: iconColor,
          splashColor: splash,
          onTap: onSearch,
        ),
        _brandDot(),
        _PillSvgIcon(
          svg: ReaderOverlaySvgs.notebook,
          tooltip: 'دفترچه‌ی من',
          size: 36,
          iconSize: 18,
          color: iconColor,
          splashColor: splash,
          onTap: onNotebook,
        ),
      ],
    );

    final sideMaxW = math.max(80.0, (screenW - 360.0) / 2.0);
    final effectiveTop = isDesktopNative
        ? 0.0
        : (topInset > 26.0 ? topInset - 6.0 : math.max(topInset, 8.0));
    final rowHeight = isDesktopNative ? 52.0 : 46.0;

    return MediaQuery.withNoTextScaling(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          width: double.infinity,
          height: effectiveTop + rowHeight,
          padding: EdgeInsets.only(top: effectiveTop, left: 16, right: 16),
          decoration: BoxDecoration(
            color: theme.barBackground,
            border: Border(
              bottom: BorderSide(color: theme.barBorder, width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: theme == ReaderThemeKind.dark ? 0.34 : 0.08,
                ),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: showDesktopMeta
              ? Stack(
                  alignment: Alignment.center,
                  children: [
                    Center(child: toolsRow),
                    if (workTitle.trim().isNotEmpty)
                      PositionedDirectional(
                        start: 4,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: sideMaxW),
                          child: Text(
                            workTitle.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: theme.textPrimary,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                    if (workAuthor.trim().isNotEmpty)
                      PositionedDirectional(
                        end: 4,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: sideMaxW),
                          child: Text(
                            workAuthor.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: theme.textSecondary,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              : Center(child: toolsRow),
        ),
      ),
    );
  }
}

class _PillSvgIcon extends StatelessWidget {
  const _PillSvgIcon({
    required this.svg,
    required this.tooltip,
    required this.onTap,
    this.size = 36,
    this.iconSize = 18,
    this.color = Colors.white,
    this.splashColor,
  });

  final String svg;
  final String tooltip;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final Color color;
  final Color? splashColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          customBorder: const CircleBorder(),
          splashColor: splashColor ?? Colors.white12,
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: SvgPicture.string(
                svg,
                width: iconSize,
                height: iconSize,
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width theme-shifted bottom progress bar:
/// - Horizontal mode: `صفحه‌ی X از Y` on the right, percentage on the left,
///   and a crisp RTL ochre scrubber beneath.
/// - Vertical mode: full-width RTL ochre scrubber + percentage on the left.
class ReaderBottomProgressPill extends StatelessWidget {
  const ReaderBottomProgressPill({
    super.key,
    required this.theme,
    required this.progressPercent,
    required this.onSeekPercent,
    this.isSampleLocked = false,
    this.currentPage,
    this.secondPage,
    this.totalPages,
    this.bottomInset = 0.0,
  });

  final ReaderThemeKind theme;
  final double progressPercent;
  final ValueChanged<double> onSeekPercent;
  final bool isSampleLocked;
  final int? currentPage;
  final int? secondPage;
  final int? totalPages;
  final double bottomInset;

  void _handleSeek(BuildContext context, Offset localPosition, double width) {
    if (width <= 0) return;
    final fraction = (width - localPosition.dx) / width;
    onSeekPercent((fraction.clamp(0.0, 1.0)) * 100.0);
  }

  Widget _buildTrack(BuildContext context) {
    final frac = (progressPercent / 100.0).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final trackW = constraints.maxWidth;
        const thumbSize = 12.0;
        final thumbRight = ((trackW - thumbSize) * frac)
            .clamp(0.0, math.max(0.0, trackW - thumbSize))
            .toDouble();
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _handleSeek(ctx, d.localPosition, trackW),
            onHorizontalDragUpdate: (d) =>
                _handleSeek(ctx, d.localPosition, trackW),
            child: SizedBox(
              height: 24,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 3,
                    width: trackW,
                    decoration: BoxDecoration(
                      color: theme.barBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: frac,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: AsbColors.ochre,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                  if (!isSampleLocked)
                    PositionedDirectional(
                      start: thumbRight,
                      child: Container(
                        width: thumbSize,
                        height: thumbSize,
                        decoration: BoxDecoration(
                          color: AsbColors.ochre,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.8),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = progressPercent.round().clamp(0, 100);
    final hasPages =
        currentPage != null && totalPages != null && totalPages! > 0;
    final bottomPad = math.max(bottomInset + 4.0, 14.0);

    if (hasPages) {
      final pStr =
          PersianUtils.toPersianDigits(currentPage!.clamp(1, totalPages!));
      final tStr = PersianUtils.toPersianDigits(totalPages!);
      final pageLabel = isSampleLocked
          ? 'نمونه'
          : (secondPage != null
              ? 'صفحه‌ی $pStr و ${PersianUtils.toPersianDigits(secondPage!.clamp(1, totalPages!))} از $tStr'
              : 'صفحه‌ی $pStr از $tStr');

      return MediaQuery.withNoTextScaling(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, 10, 20, bottomPad),
            decoration: BoxDecoration(
              color: theme.barBackground,
              border: Border(
                top: BorderSide(color: theme.barBorder, width: 1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: theme == ReaderThemeKind.dark ? 0.34 : 0.08,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      pageLabel,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: theme.textSecondary,
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    if (!isSampleLocked)
                      Text(
                        '${PersianUtils.toPersianDigits(pct)}٪',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          color: theme.textPrimary,
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                _buildTrack(context),
              ],
            ),
          ),
        ),
      );
    }

    return MediaQuery.withNoTextScaling(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPad),
          decoration: BoxDecoration(
            color: theme.barBackground,
            border: Border(
              top: BorderSide(color: theme.barBorder, width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: theme == ReaderThemeKind.dark ? 0.34 : 0.08,
                ),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _buildTrack(context)),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 36),
                child: SizedBox(
                  height: 24,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      isSampleLocked
                          ? 'نمونه'
                          : '${PersianUtils.toPersianDigits(pct)}٪',
                      textDirection:
                          isSampleLocked ? TextDirection.rtl : TextDirection.ltr,
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: theme.textPrimary,
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hidden-chrome state bottom progress bar: 2px full-width bottom edge rule +
/// muted bottom-left percentage (`controls-hidden` 1:1 from website).
class ReaderHiddenProgressEdge extends StatelessWidget {
  const ReaderHiddenProgressEdge({
    super.key,
    required this.theme,
    required this.progressPercent,
    required this.bottomSafeInset,
    this.isSampleLocked = false,
  });

  final ReaderThemeKind theme;
  final double progressPercent;
  final double bottomSafeInset;
  final bool isSampleLocked;

  @override
  Widget build(BuildContext context) {
    final pct = progressPercent.round().clamp(0, 100);
    return MediaQuery.withNoTextScaling(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 16,
              bottom: math.max(bottomSafeInset + 8, 12),
              child: Text(
                isSampleLocked
                    ? 'نمونه'
                    : '${PersianUtils.toPersianDigits(pct)}٪',
                textDirection:
                    isSampleLocked ? TextDirection.rtl : TextDirection.ltr,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.2,
                  height: 1.0,
                  fontWeight: FontWeight.w600,
                  color: theme.textPrimary.withValues(alpha: 0.5),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (!isSampleLocked)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 2,
                  color: Colors.transparent,
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: (progressPercent / 100.0).clamp(0.0, 1.0),
                    child: Container(
                      height: 2,
                      color: AsbColors.ochre.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Floating theme-shifted selection bar replacing Android's native Copy/Share popup.
/// Matches the reader bar shade across Light (`#F1EAD8`), Sepia (`#DFD4B8`), and
/// Dark (`#1C1C1C`): 3 color dots (26x26) | 1x22 divider | Note | Bookmark | Share Quote.
class ReaderSelectionPill extends StatelessWidget {
  const ReaderSelectionPill({
    super.key,
    required this.theme,
    required this.isBookmarked,
    required this.onHighlight,
    required this.onAddNote,
    required this.onToggleBookmark,
    required this.onShareQuote,
  });

  final ReaderThemeKind theme;
  final bool isBookmarked;
  final ValueChanged<String> onHighlight;
  final VoidCallback onAddNote;
  final VoidCallback onToggleBookmark;
  final VoidCallback onShareQuote;

  @override
  Widget build(BuildContext context) {
    final isDark = theme == ReaderThemeKind.dark;
    final dotBorder = isDark
        ? Colors.white.withValues(alpha: 0.22)
        : theme.textPrimary.withValues(alpha: 0.16);
    final iconColor = theme.textPrimary;
    final splash = AsbColors.ochre.withValues(alpha: 0.14);

    return Material(
      color: Colors.transparent,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: theme.barBackground,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: theme.barBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? const Color(0x73000000)
                    : const Color(0x26000000),
                blurRadius: isDark ? 28 : 24,
                offset: Offset(0, isDark ? 10 : 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ColorDot(
                color: const Color(0xFFD49A00),
                borderColor: dotBorder,
                tooltip: 'برجسته‌سازی با رنگ اخرایی',
                onTap: () => onHighlight('ochre'),
              ),
              _ColorDot(
                color: const Color(0xFFD94848),
                borderColor: dotBorder,
                tooltip: 'برجسته‌سازی با رنگ قرمز',
                onTap: () => onHighlight('red'),
              ),
              _ColorDot(
                color: const Color(0xFF34AAE1),
                borderColor: dotBorder,
                tooltip: 'برجسته‌سازی با رنگ آبی',
                onTap: () => onHighlight('blue'),
              ),
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: theme.barBorder,
              ),
              _PillSvgIcon(
                svg: ReaderOverlaySvgs.noteIcon,
                tooltip: 'افزودن یادداشت',
                size: 36,
                iconSize: 20,
                color: iconColor,
                splashColor: splash,
                onTap: onAddNote,
              ),
              const SizedBox(width: 2),
              _PillSvgIcon(
                svg: isBookmarked
                    ? ReaderOverlaySvgs.bookmarkFilled
                    : ReaderOverlaySvgs.bookmarkOutline,
                tooltip: 'نشان کردن این بخش',
                size: 36,
                iconSize: 20,
                color: isBookmarked ? AsbColors.ochre : iconColor,
                splashColor: splash,
                onTap: onToggleBookmark,
              ),
              const SizedBox(width: 2),
              _PillSvgIcon(
                svg: ReaderOverlaySvgs.shareQuote,
                tooltip: 'اشتراک‌گذاری نقل‌قول',
                size: 36,
                iconSize: 20,
                color: iconColor,
                splashColor: splash,
                onTap: onShareQuote,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.borderColor,
    required this.tooltip,
    required this.onTap,
  });

  final Color color;
  final Color borderColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 26,
            height: 26,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: borderColor,
                width: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Non-modal floating note viewer card (`#ereader-note-card`).
class ReaderNoteFloatingCard extends StatelessWidget {
  const ReaderNoteFloatingCard({
    super.key,
    required this.note,
    required this.theme,
    required this.onEdit,
    this.onDelete,
    this.onClose,
  });

  final ReaderNoteItem note;
  final ReaderThemeKind theme;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final cardW = math.min(520.0, size.width - 32.0);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: cardW,
          decoration: BoxDecoration(
            color: theme.cardSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.sheetBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x38000000),
                blurRadius: 32,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14.4),
              decoration: const BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(color: AsbColors.ochre, width: 3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: size.height * 0.30),
                      child: AsbRoundedScrollbarScope(
                        radius: 12,
                        crossAxisMargin: 3.5,
                        child: SingleChildScrollView(
                          child: Text(
                            note.noteText,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 14.4,
                              height: 1.9,
                              color: theme.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Tooltip(
                    message: 'ویرایش یادداشت',
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: onEdit,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          border: Border.all(color: theme.sheetBorder),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: SvgPicture.string(
                            ReaderOverlaySvgs.editPencil,
                            width: 18,
                            height: 18,
                            colorFilter: ColorFilter.mode(
                              theme.textSecondary,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onDelete != null) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'حذف یادداشت',
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.sheetBorder),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: theme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.theme,
    required this.maxHeight,
    this.fixedHeight,
    this.desktopTitle,
    this.desktopTrailing,
    required this.child,
  });

  final ReaderThemeKind theme;
  final double maxHeight;
  final double? fixedHeight;
  final String? desktopTitle;
  final Widget? desktopTrailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDesktop = isDesktopNative;
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.95,
      maxScaleFactor: 1.05,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          height: fixedHeight,
          constraints: BoxConstraints(maxHeight: maxHeight),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
          color: theme.cardSurface,
          borderRadius: isDesktop
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(20)),
          border: isDesktop
              ? Border.all(color: theme.sheetBorder)
              : Border(
                  top: BorderSide(color: theme.sheetBorder),
                  left: BorderSide(color: theme.sheetBorder),
                  right: BorderSide(color: theme.sheetBorder),
                ),
          boxShadow: [
            BoxShadow(
              color: const Color(0x47000000),
              blurRadius: isDesktop ? 48 : 36,
              offset: isDesktop ? const Offset(0, 18) : const Offset(0, -12),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          bottom: !isDesktop,
          child: AsbRoundedScrollbarScope(
            radius: 20,
            child: Column(
              mainAxisSize:
                  fixedHeight != null ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (isDesktop && desktopTitle != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 18, 10),
                    child: Row(
                      children: [
                        Text(
                          desktopTitle!,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            color: theme.textPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (desktopTrailing != null) ...[
                          desktopTrailing!,
                          const SizedBox(width: 6),
                        ],
                        Tooltip(
                          message: 'بستن',
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              mouseCursor: SystemMouseCursors.click,
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(9),
                              child: SizedBox(
                                width: 36,
                                height: 36,
                                child: Center(
                                  child: SvgPicture.string(
                                    ReaderOverlaySvgs.close,
                                    width: 20,
                                    height: 20,
                                    colorFilter: ColorFilter.mode(
                                      theme.textSecondary,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: theme.border),
                ] else if (isDesktop)
                  const SizedBox(height: 10)
                else ...[
                  const SizedBox(height: 10),
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ],
                if (fixedHeight != null)
                  Expanded(child: child)
                else
                  Flexible(child: child),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Settings bottom sheet (`#ereader-settings-dropdown`):
/// Theme circles | 4 Font pills | Font size (-الف / +الف) | 4 Leading SVGs.
class ReaderSettingsSheet extends StatefulWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.settings,
    required this.onTheme,
    required this.onFont,
    required this.onDecreaseFont,
    required this.onIncreaseFont,
    required this.onLineHeight,
    this.onWidthKind,
    this.onNavigationMode,
    this.onPageTurnAnimation,
    this.onDesktopSpread,
    this.onFollowDeviceBrightness,
    this.onReaderBrightness,
  });

  final ReaderSettings settings;
  final ValueChanged<ReaderThemeKind> onTheme;
  final ValueChanged<ReaderFontKind> onFont;
  final VoidCallback onDecreaseFont;
  final VoidCallback onIncreaseFont;
  final ValueChanged<double> onLineHeight;
  final ValueChanged<ReaderWidthKind>? onWidthKind;
  final ValueChanged<ReaderNavigationMode>? onNavigationMode;
  final ValueChanged<bool>? onPageTurnAnimation;
  final ValueChanged<ReaderPageSpread>? onDesktopSpread;
  final ValueChanged<bool>? onFollowDeviceBrightness;
  final ValueChanged<double>? onReaderBrightness;

  @override
  State<ReaderSettingsSheet> createState() => _ReaderSettingsSheetState();
}

class _ReaderSettingsSheetState extends State<ReaderSettingsSheet> {
  final ScrollController _scrollController = ScrollController();
  int _activeTab = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildTabButton(String label, int index, ReaderThemeKind t) {
    final active = _activeTab == index;
    return Expanded(
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: () => setState(() => _activeTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? AsbColors.ochre : t.border,
                width: active ? 2.2 : 1.0,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AsbColors.ochre : t.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final t = settings.theme;
    final screenH = MediaQuery.sizeOf(context).height;
    final screenW = MediaQuery.sizeOf(context).width;
    final maxH = isDesktopNative
        ? math.min(screenH * 0.86, 560.0)
        : math.min(screenH * 0.56, 440.0);
    final isHorizontal =
        settings.navigationMode == ReaderNavigationMode.horizontal;
    final hasLayoutTab = widget.onNavigationMode != null ||
        widget.onFollowDeviceBrightness != null;

    return _SheetFrame(
      theme: t,
      maxHeight: maxH,
      desktopTitle: 'تنظیمات مطالعه',
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasLayoutTab)
              Row(
                children: [
                  _buildTabButton('ظاهر متن', 0, t),
                  _buildTabButton('صفحه‌آرایی', 1, t),
                ],
              ),
            Flexible(
              child: Builder(
                builder: (scrollCtx) {
                  final scrollBody = SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                    child: _activeTab == 0 || !hasLayoutTab
                        ? _buildAppearanceTab(context, settings, t, screenW)
                        : _buildLayoutTab(
                            context,
                            settings,
                            t,
                            screenW,
                            isHorizontal,
                          ),
                  );
                  if (!isDesktopNative) return scrollBody;
                  return RawScrollbar(
                    controller: _scrollController,
                    scrollbarOrientation: ScrollbarOrientation.right,
                    thumbVisibility: false,
                    interactive: true,
                    radius: const Radius.circular(999),
                    thickness: 4.5,
                    crossAxisMargin: 5,
                    mainAxisMargin: 20,
                    thumbColor: AsbColors.ochre.withValues(alpha: 0.45),
                    child: scrollBody,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppearanceTab(
    BuildContext context,
    ReaderSettings settings,
    ReaderThemeKind t,
    double screenW,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingLabel(label: 'رنگ زمینه', theme: t),
        const SizedBox(height: 6),
        Row(
          children: [
            _ThemeSwatchTile(
              label: 'روشن',
              fill: AsbColors.lightSurface,
              textColor: AsbColors.lightTextPrimary,
              active: settings.theme == ReaderThemeKind.light,
              theme: t,
              onTap: () => widget.onTheme(ReaderThemeKind.light),
            ),
            const SizedBox(width: 10),
            _ThemeSwatchTile(
              label: 'کاغذ',
              fill: AsbColors.sepiaBody,
              textColor: AsbColors.sepiaTextPrimary,
              active: settings.theme == ReaderThemeKind.sepia,
              theme: t,
              onTap: () => widget.onTheme(ReaderThemeKind.sepia),
            ),
            const SizedBox(width: 10),
            _ThemeSwatchTile(
              label: 'شب',
              fill: AsbColors.readerDarkBody,
              textColor: AsbColors.darkTextPrimary,
              active: settings.theme == ReaderThemeKind.dark,
              theme: t,
              onTap: () => widget.onTheme(ReaderThemeKind.dark),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _SettingLabel(label: 'نوع قلم', theme: t),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < ReaderFontKind.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _FontChoiceChip(
                  font: ReaderFontKind.values[i],
                  active: settings.font == ReaderFontKind.values[i],
                  theme: t,
                  onTap: () => widget.onFont(ReaderFontKind.values[i]),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        _SettingLabel(label: 'اندازه‌ی قلم', theme: t),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _SizeStepButton(
                label: '−الف',
                theme: t,
                onTap: widget.onDecreaseFont,
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                PersianUtils.toPersianDigits(settings.fontSize.round()),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: t.textPrimary,
                  fontSize: 15,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              child: _SizeStepButton(
                label: '+الف',
                theme: t,
                onTap: widget.onIncreaseFont,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _SettingLabel(label: 'فاصله‌ی سطرها', theme: t),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < readerLineHeightPresets.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _LeadingPresetButton(
                  preset: readerLineHeightPresets[i],
                  active:
                      (settings.lineHeight - readerLineHeightPresets[i]).abs() <
                          0.04,
                  theme: t,
                  onTap: () => widget.onLineHeight(readerLineHeightPresets[i]),
                ),
              ),
            ],
          ],
        ),
        if (widget.onWidthKind != null && screenW >= 820) ...[
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final isDoubleDesktop = isDesktopNative &&
                  settings.navigationMode == ReaderNavigationMode.horizontal &&
                  settings.desktopSpread == ReaderPageSpread.double;
              return IgnorePointer(
                ignoring: isDoubleDesktop,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: isDoubleDesktop ? 0.38 : 1.0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SettingLabel(label: 'عرض متن', theme: t),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0;
                              i < ReaderWidthKind.values.length;
                              i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _SegmentedOptionButton(
                                label: ReaderWidthKind.values[i].label,
                                active: settings.widthKind ==
                                    ReaderWidthKind.values[i],
                                theme: t,
                                onTap: () => widget
                                    .onWidthKind!(ReaderWidthKind.values[i]),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildLayoutTab(
    BuildContext context,
    ReaderSettings settings,
    ReaderThemeKind t,
    double screenW,
    bool isHorizontal,
  ) {
    final dimSlider = settings.followDeviceBrightness;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onNavigationMode != null) ...[
          _SettingLabel(label: 'شیوه‌ی مطالعه', theme: t),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < ReaderNavigationMode.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _SegmentedOptionButton(
                    label: ReaderNavigationMode.values[i].label,
                    active: settings.navigationMode ==
                        ReaderNavigationMode.values[i],
                    theme: t,
                    onTap: () => widget.onNavigationMode!(
                      ReaderNavigationMode.values[i],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (isHorizontal && widget.onPageTurnAnimation != null) ...[
          const SizedBox(height: 16),
          _SwitchSettingRow(
            label: 'انیمیشن ورق زدن',
            value: settings.pageTurnAnimation,
            theme: t,
            onChanged: widget.onPageTurnAnimation!,
          ),
        ],
        if (isHorizontal &&
            isDesktopNative &&
            screenW >= 980 &&
            widget.onDesktopSpread != null) ...[
          const SizedBox(height: 16),
          _SettingLabel(label: 'نمایش صفحه', theme: t),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < ReaderPageSpread.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _SegmentedOptionButton(
                    label: ReaderPageSpread.values[i].label,
                    active:
                        settings.desktopSpread == ReaderPageSpread.values[i],
                    theme: t,
                    onTap: () => widget.onDesktopSpread!(
                      ReaderPageSpread.values[i],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (widget.onFollowDeviceBrightness != null &&
            widget.onReaderBrightness != null) ...[
          const SizedBox(height: 16),
          _SettingLabel(label: 'روشنایی صفحه', theme: t),
          const SizedBox(height: 8),
          _SwitchSettingRow(
            label: 'پیروی از نور دستگاه',
            value: settings.followDeviceBrightness,
            theme: t,
            onChanged: widget.onFollowDeviceBrightness!,
          ),
          const SizedBox(height: 6),
          Opacity(
            opacity: dimSlider ? 0.45 : 1.0,
            child: Row(
              children: [
                Icon(
                  Icons.brightness_low_rounded,
                  size: 18,
                  color: t.textSecondary,
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AsbColors.ochre,
                      inactiveTrackColor: t.barBorder,
                      thumbColor: AsbColors.ochre,
                      overlayColor: AsbColors.ochre.withValues(alpha: 0.16),
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                    ),
                    child: Slider(
                      value: settings.readerBrightness.clamp(0.0, 1.0),
                      min: 0.0,
                      max: 1.0,
                      onChanged: (v) => widget.onReaderBrightness!(v),
                    ),
                  ),
                ),
                Icon(
                  Icons.brightness_high_rounded,
                  size: 18,
                  color: t.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel({required this.label, required this.theme});

  final String label;
  final ReaderThemeKind theme;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontFamily: AsbFonts.ui,
        color: theme.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _SegmentedOptionButton extends StatelessWidget {
  const _SegmentedOptionButton({
    required this.label,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool active;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? AsbColors.ochre.withValues(alpha: 0.14)
                : theme.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AsbColors.ochre : theme.border,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13,
              height: 1.15,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AsbColors.ochre : theme.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard Persian RTL toggle switch:
/// - OFF (`false`): knob on the RIGHT (`AlignmentDirectional.centerStart`), muted theme track.
/// - ON (`true`): knob on the LEFT (`AlignmentDirectional.centerEnd`), Asb ochre `#D49A00` track.
class AsbReaderSwitch extends StatelessWidget {
  const AsbReaderSwitch({
    super.key,
    required this.value,
    required this.theme,
    required this.onChanged,
  });

  final bool value;
  final ReaderThemeKind theme;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final offTrack = switch (theme) {
      ReaderThemeKind.light => const Color(0xFFD8D1C0),
      ReaderThemeKind.sepia => const Color(0xFFCBBFA0),
      ReaderThemeKind.dark => const Color(0xFF303030),
    };
    final offBorder = switch (theme) {
      ReaderThemeKind.light => const Color(0xFFC7BEA8),
      ReaderThemeKind.sepia => const Color(0xFFB9AB87),
      ReaderThemeKind.dark => const Color(0xFF424242),
    };
    final offKnob = switch (theme) {
      ReaderThemeKind.light => Colors.white,
      ReaderThemeKind.sepia => const Color(0xFFFAF5E8),
      ReaderThemeKind.dark => const Color(0xFFC8C8C8),
    };

    return Directionality(
      textDirection: TextDirection.rtl,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(!value),
          child: Semantics(
            toggled: value,
            button: true,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 48,
              height: 28,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: value ? AsbColors.ochre : offTrack,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: value ? AsbColors.ochre : offBorder,
                  width: 1.2,
                ),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                alignment: value
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: value ? Colors.white : offKnob,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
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
}

class _SwitchSettingRow extends StatelessWidget {
  const _SwitchSettingRow({
    required this.label,
    required this.value,
    required this.theme,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ReaderThemeKind theme;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: theme.textPrimary,
            ),
          ),
        ),
        AsbReaderSwitch(
          value: value,
          theme: theme,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ThemeSwatchTile extends StatelessWidget {
  const _ThemeSwatchTile({
    required this.label,
    required this.fill,
    required this.textColor,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final Color fill;
  final Color textColor;
  final bool active;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? AsbColors.ochre : theme.border,
              width: active ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              color: textColor,
              fontSize: 13,
              height: 1.1,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _FontChoiceChip extends StatelessWidget {
  const _FontChoiceChip({
    required this.font,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final ReaderFontKind font;
  final bool active;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : theme.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AsbColors.ochre : theme.border,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Text(
          font.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: font.fontFamily,
            color: active ? AsbColors.ochre : theme.textPrimary,
            fontSize: 13.5,
            height: 1.1,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SizeStepButton extends StatelessWidget {
  const _SizeStepButton({
    required this.label,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            color: theme.textPrimary,
            fontSize: 15,
            height: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _LeadingPresetButton extends StatelessWidget {
  const _LeadingPresetButton({
    required this.preset,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final double preset;
  final bool active;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : theme.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AsbColors.ochre : theme.border,
            width: active ? 1.5 : 1,
          ),
        ),
        child: SvgPicture.string(
          ReaderOverlaySvgs.leadingPreset(preset),
          width: 20,
          height: 20,
          colorFilter: ColorFilter.mode(
            active ? AsbColors.ochre : theme.textPrimary,
            BlendMode.srcIn,
          ),
        ),
      ),
    );
  }
}

/// TOC bottom sheet (`#ereader-toc-dropdown`):
/// Height `min(62vh, 540px)`, chapter levels + locked chapters + current ochre bar
/// (`14b-reader-toc-current.js` & `26-home-hero.css:426-505` 1:1).
class ReaderTocSheet extends StatefulWidget {
  const ReaderTocSheet({
    super.key,
    required this.theme,
    required this.toc,
    required this.activeTocId,
    required this.onJumpToBlock,
    required this.onLockedTap,
    this.footnotesCount = 0,
    this.onOpenFootnotes,
  });

  final ReaderThemeKind theme;
  final List<ReaderTocEntry> toc;
  final String activeTocId;
  final int footnotesCount;
  final ValueChanged<int> onJumpToBlock;
  final VoidCallback onLockedTap;
  final VoidCallback? onOpenFootnotes;

  @override
  State<ReaderTocSheet> createState() => _ReaderTocSheetState();
}

class _ReaderTocSheetState extends State<ReaderTocSheet> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _activeItemKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollActiveIntoView();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollActiveIntoView() {
    if (!mounted || widget.activeTocId.isEmpty || !_scrollController.hasClients) {
      return;
    }
    final activeIdx = widget.toc
        .indexWhere((e) => !e.isLocked && e.id == widget.activeTocId);
    if (activeIdx < 0) return;
    final ctx = _activeItemKey.currentContext;
    if (ctx != null && ctx.mounted) {
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.45,
          duration: Duration.zero,
        ),
      );
      return;
    }
    const approxRowExtent = 46.0;
    final max = _scrollController.position.maxScrollExtent;
    final vp = _scrollController.position.viewportDimension;
    final est = (activeIdx * approxRowExtent - (vp - approxRowExtent) / 2)
        .clamp(0.0, max);
    _scrollController.jumpTo(est);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final retryCtx = _activeItemKey.currentContext;
      if (retryCtx != null && retryCtx.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            retryCtx,
            alignment: 0.45,
            duration: Duration.zero,
          ),
        );
      }
    });
  }

  Set<String> _computeParentIds() {
    final parents = <String>{};
    if (widget.activeTocId.isEmpty) return parents;
    final activeIdx =
        widget.toc.indexWhere((e) => !e.isLocked && e.id == widget.activeTocId);
    if (activeIdx <= 0) return parents;
    var level = widget.toc[activeIdx].level;
    var idx = activeIdx;
    while (level > 2) {
      var found = -1;
      for (var i = idx - 1; i >= 0; i--) {
        if (!widget.toc[i].isLocked &&
            widget.toc[i].level > 0 &&
            widget.toc[i].level < level) {
          found = i;
          break;
        }
      }
      if (found < 0) break;
      parents.add(widget.toc[found].id);
      level = widget.toc[found].level;
      idx = found;
    }
    return parents;
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final toc = widget.toc;
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = math.min(screenH * 0.62, 540.0);
    final parentIds = _computeParentIds();

    return _SheetFrame(
      theme: theme,
      maxHeight: sheetH,
      fixedHeight: sheetH,
      desktopTitle: 'فهرست مطالب',
      child: toc.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'این اثر فهرست ندارد.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    color: theme.textSecondary,
                    fontSize: 15.2,
                    height: 1.8,
                  ),
                ),
              ),
            )
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              itemCount: toc.length,
              itemBuilder: (_, index) {
                final entry = toc[index];
                final isActive = !entry.isLocked && entry.id == widget.activeTocId;
                final isParent = !isActive && parentIds.contains(entry.id);
                final startPad = switch (entry.level) {
                  3 => 28.0,
                  4 => 44.0,
                  _ => 12.0,
                };
                final fontSize = switch (entry.level) {
                  3 => 14.4,
                  4 => 13.6,
                  _ => 15.2,
                };
                final rowColor = isActive
                    ? AsbColors.ochre.withValues(alpha: 0.10)
                    : isParent
                        ? AsbColors.ochre.withValues(alpha: 0.045)
                        : Colors.transparent;
                final textColor = entry.isLocked
                    ? theme.textSecondary.withValues(alpha: 0.55)
                    : isActive
                        ? AsbColors.ochre
                        : (entry.level >= 3
                            ? theme.textSecondary
                            : theme.textPrimary);

                return InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  key: isActive ? _activeItemKey : null,
                  onTap: entry.isLocked
                      ? widget.onLockedTap
                      : entry.id == '__footnotes__' &&
                              widget.onOpenFootnotes != null
                          ? () {
                              Navigator.of(context).pop();
                              widget.onOpenFootnotes!.call();
                            }
                          : () => widget.onJumpToBlock(entry.blockIndex),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: rowColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Stack(
                      children: [
                        if (isActive)
                          PositionedDirectional(
                            top: 9,
                            bottom: 9,
                            start: 3,
                            width: 3,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AsbColors.ochre,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            startPad,
                            10,
                            12,
                            10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.title,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.primary,
                                    fontSize: fontSize,
                                    color: textColor,
                                    height: 1.6,
                                  ),
                                ),
                              ),
                              if (entry.isLocked) ...[
                                const SizedBox(width: 8),
                                AsbSvgIcon(
                                  AsbIcons.lock,
                                  size: 14,
                                  color: theme.textSecondary.withValues(
                                    alpha: 0.55,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Extracts a clean whole-word / sentence-bounded search excerpt around
/// `[origStart, origEnd)` with no mid-word slicing or `...` truncation markers.
({String snippet, int matchStart, int matchEnd}) buildReaderSearchSnippet(
  String text,
  int origStart,
  int origEnd,
) {
  final len = text.length;
  final mStart = origStart.clamp(0, len);
  final mEnd = origEnd.clamp(mStart, len);

  bool isSpace(String ch) =>
      ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t';
  bool isSentenceEnd(String ch) =>
      ch == '.' || ch == '!' || ch == '؟' || ch == '؛' || ch == '\n';

  var sStart = -1;
  final sentFloor = math.max(0, mStart - 68);
  for (var k = mStart - 1; k >= sentFloor; k--) {
    if (isSentenceEnd(text[k])) {
      var cand = k + 1;
      while (cand < mStart && (isSpace(text[cand]) || text[cand] == '»')) {
        cand += 1;
      }
      if (mStart - cand <= 62) {
        sStart = cand;
        break;
      }
    }
  }
  if (sStart < 0) {
    var cand = math.max(0, mStart - 38);
    if (cand > 0 && !isSpace(text[cand - 1])) {
      while (cand < mStart && !isSpace(text[cand])) {
        cand += 1;
      }
    }
    while (cand < mStart && isSpace(text[cand])) {
      cand += 1;
    }
    sStart = cand;
  }

  var sEnd = -1;
  final sentCeil = math.min(len, mEnd + 85);
  for (var k = mEnd; k < sentCeil; k++) {
    if (isSentenceEnd(text[k])) {
      sEnd = k + 1;
      if (sEnd < len && text[sEnd] == '»') sEnd += 1;
      break;
    }
  }
  if (sEnd < 0) {
    var wordFloor = mEnd;
    while (wordFloor < len && !isSpace(text[wordFloor])) {
      wordFloor += 1;
    }
    var cand = math.min(len, math.max(wordFloor, mEnd + 55));
    if (cand < len && !isSpace(text[cand])) {
      while (cand > wordFloor && !isSpace(text[cand - 1])) {
        cand -= 1;
      }
    }
    while (cand > wordFloor &&
        (isSpace(text[cand - 1]) ||
            text[cand - 1] == '،' ||
            text[cand - 1] == ':' ||
            text[cand - 1] == '؛')) {
      cand -= 1;
    }
    sEnd = math.max(wordFloor, cand);
  }

  final snippet = text.substring(sStart, sEnd);
  return (
    snippet: snippet,
    matchStart: (mStart - sStart).clamp(0, snippet.length),
    matchEnd: (mEnd - sStart).clamp(0, snippet.length),
  );
}

/// In-book search bottom sheet (`#ereader-search-dropdown`).
class ReaderSearchSheet extends StatefulWidget {
  const ReaderSearchSheet({
    super.key,
    required this.theme,
    required this.blocks,
    required this.onJumpToMatch,
  });

  final ReaderThemeKind theme;
  final List<ReaderBlock> blocks;
  final void Function(int blockIndex, int startOffset, int endOffset)
      onJumpToMatch;

  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _SearchMatch {
  const _SearchMatch({
    required this.blockIndex,
    required this.plainStart,
    required this.plainEnd,
    required this.snippet,
    required this.matchStart,
    required this.matchEnd,
  });

  final int blockIndex;
  final int plainStart;
  final int plainEnd;
  final String snippet;
  final int matchStart;
  final int matchEnd;
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  static final _diacriticRe = RegExp(r'[\u064B-\u065F\u0670]');

  final _controller = TextEditingController();
  Timer? _debounce;
  List<_SearchMatch> _matches = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleSearch(String raw) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _runSearch(raw);
    });
  }

  String _normalizeQuery(String s) => s
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[آأإ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('\u200c', ' ')
      .replaceAll(_diacriticRe, '')
      .toLowerCase();

  /// Normalizes [text] while keeping a parallel list mapping each normalized
  /// code-unit index back to its original UTF-16 index in [text].
  ({String norm, List<int> indexMap}) _normalizeWithMap(String text) {
    final buf = StringBuffer();
    final map = <int>[];
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (_diacriticRe.hasMatch(ch)) continue;
      final mapped = switch (ch) {
        'ي' => 'ی',
        'ك' => 'ک',
        'آ' || 'أ' || 'إ' => 'ا',
        'ة' => 'ه',
        '\u200c' => ' ',
        _ => ch.toLowerCase(),
      };
      for (var k = 0; k < mapped.length; k++) {
        buf.write(mapped[k]);
        map.add(i);
      }
    }
    return (norm: buf.toString(), indexMap: map);
  }

  void _runSearch(String raw) {
    final query = _normalizeQuery(raw.trim());
    if (query.length < 2) {
      setState(() => _matches = const []);
      return;
    }

    final found = <_SearchMatch>[];
    for (var i = 0; i < widget.blocks.length; i++) {
      final text = widget.blocks[i].plainText;
      if (text.isEmpty) continue;
      final indexed = _normalizeWithMap(text);
      final norm = indexed.norm;
      final indexMap = indexed.indexMap;
      var offset = 0;
      while (true) {
        final idx = norm.indexOf(query, offset);
        if (idx == -1) break;
        final origStart = indexMap[idx];
        final endNormIdx = idx + query.length - 1;
        var origEnd = endNormIdx < indexMap.length
            ? indexMap[endNormIdx] + 1
            : text.length;
        // Include any trailing diacritic right after the matched last letter
        while (origEnd < text.length && _diacriticRe.hasMatch(text[origEnd])) {
          origEnd += 1;
        }
        origEnd = origEnd.clamp(origStart, text.length);

        final snippetRes = buildReaderSearchSnippet(text, origStart, origEnd);
        found.add(
          _SearchMatch(
            blockIndex: i,
            plainStart: origStart,
            plainEnd: origEnd,
            snippet: snippetRes.snippet,
            matchStart: snippetRes.matchStart,
            matchEnd: snippetRes.matchEnd,
          ),
        );
        if (found.length >= 60) break;
        offset = idx + query.length;
      }
      if (found.length >= 60) break;
    }
    setState(() => _matches = found);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = math.min(screenH * 0.62, 540.0);
    final rawQuery = _controller.text.trim();

    return _SheetFrame(
      theme: t,
      maxHeight: sheetH,
      fixedHeight: sheetH,
      desktopTitle: 'جست‌وجو در متن',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              textDirection: TextDirection.rtl,
              contextMenuBuilder: (ctx, state) =>
                  buildAsbTextContextMenu(ctx, state, readerTheme: t),
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                color: t.textPrimary,
                fontSize: 14.4,
              ),
              decoration: InputDecoration(
                hintText: 'واژه یا عبارتی را بنویسید…',
                hintStyle: TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: t.textSecondary.withValues(alpha: 0.72),
                  fontSize: 14.4,
                ),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: SvgPicture.string(
                          ReaderOverlaySvgs.close,
                          width: 20,
                          height: 20,
                          colorFilter:
                              ColorFilter.mode(t.textSecondary, BlendMode.srcIn),
                        ),
                        onPressed: () {
                          _controller.clear();
                          _runSearch('');
                        },
                      ),
                filled: true,
                fillColor: t.background,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: t.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: t.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: AsbColors.ochre, width: 1.5),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _scheduleSearch,
              onSubmitted: (value) {
                _debounce?.cancel();
                _runSearch(value);
                FocusScope.of(context).unfocus();
              },
            ),
            const SizedBox(height: 12),
            if (rawQuery.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    'هنوز جست‌وجویی نکرده‌اید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: t.textSecondary,
                      fontSize: 15.2,
                      height: 1.8,
                    ),
                  ),
                ),
              )
            else if (rawQuery.length < 2)
              Expanded(
                child: Center(
                  child: Text(
                    'دست‌کم دو حرف بنویسید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: t.textSecondary,
                      fontSize: 15.2,
                      height: 1.8,
                    ),
                  ),
                ),
              )
            else if (_matches.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    'موردی یافت نشد.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: t.textSecondary,
                      fontSize: 15.2,
                      height: 1.8,
                    ),
                  ),
                ),
              )
            else ...[
              Text(
                '${PersianUtils.toPersianDigits(_matches.length)} مورد پیدا شد',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: t.textSecondary,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
                  ),
                  itemCount: _matches.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final m = _matches[index];
                    return InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => widget.onJumpToMatch(
                        m.blockIndex,
                        m.plainStart,
                        m.plainEnd,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: t.border),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Container(
                          padding: const EdgeInsetsDirectional.only(start: 12),
                          decoration: const BoxDecoration(
                            border: BorderDirectional(
                              start: BorderSide(
                                color: AsbColors.ochre,
                                width: 3,
                              ),
                            ),
                          ),
                          child: _HighlightedSnippet(
                            snippet: m.snippet,
                            start: m.matchStart,
                            end: m.matchEnd,
                            textColor: t.textPrimary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HighlightedSnippet extends StatelessWidget {
  const _HighlightedSnippet({
    required this.snippet,
    required this.start,
    required this.end,
    required this.textColor,
  });

  final String snippet;
  final int start;
  final int end;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final safeStart = start.clamp(0, snippet.length);
    final safeEnd = end.clamp(safeStart, snippet.length);
    return RichText(
      textDirection: TextDirection.rtl,
      text: TextSpan(
        style: TextStyle(
          fontFamily: AsbFonts.primary,
          color: textColor,
          fontSize: 15.2,
          height: 1.8,
        ),
        children: [
          TextSpan(text: snippet.substring(0, safeStart)),
          TextSpan(
            text: snippet.substring(safeStart, safeEnd),
            style: TextStyle(
              backgroundColor: AsbColors.ochre.withValues(alpha: 0.35),
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: snippet.substring(safeEnd)),
        ],
      ),
    );
  }
}

/// 3-tab My Notebook sheet (`#ereader-notes-dropdown` / «دفترچه‌ی من»):
/// برجسته‌ها | یادداشت‌ها | نشان‌ها — mirrored 1:1 from website.
class ReaderNotebookSheet extends StatefulWidget {
  const ReaderNotebookSheet({
    super.key,
    required this.theme,
    required this.highlights,
    required this.notes,
    required this.bookmarks,
    required this.footnotesCount,
    this.initialTab = 0,
    required this.onJumpToHighlight,
    required this.onJumpToNote,
    required this.onJumpToBookmark,
    required this.onDeleteHighlight,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onDeleteBookmark,
    required this.onOpenFootnotes,
  });

  final ReaderThemeKind theme;
  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final List<ReaderBookmarkItem> bookmarks;
  final int footnotesCount;
  final int initialTab;
  final ValueChanged<ReaderHighlightItem> onJumpToHighlight;
  final ValueChanged<ReaderNoteItem> onJumpToNote;
  final ValueChanged<ReaderBookmarkItem> onJumpToBookmark;
  final ValueChanged<ReaderHighlightItem> onDeleteHighlight;
  final ValueChanged<ReaderNoteItem> onEditNote;
  final ValueChanged<ReaderNoteItem> onDeleteNote;
  final ValueChanged<ReaderBookmarkItem> onDeleteBookmark;
  final VoidCallback onOpenFootnotes;

  @override
  State<ReaderNotebookSheet> createState() => _ReaderNotebookSheetState();
}

class _ReaderNotebookSheetState extends State<ReaderNotebookSheet> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = math.min(screenH * 0.62, 540.0);

    return _SheetFrame(
      theme: t,
      maxHeight: sheetH,
      fixedHeight: sheetH,
      desktopTitle: 'دفترچه‌ی من',
      child: Column(
        children: [
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              padding: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  _NotebookTabButton(
                    label: 'برجسته‌ها',
                    active: _tabIndex == 0,
                    theme: t,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                  const SizedBox(width: 6),
                  _NotebookTabButton(
                    label: 'یادداشت‌ها',
                    active: _tabIndex == 1,
                    theme: t,
                    onTap: () => setState(() => _tabIndex = 1),
                  ),
                  const SizedBox(width: 6),
                  _NotebookTabButton(
                    label: 'نشان‌ها',
                    active: _tabIndex == 2,
                    theme: t,
                    onTap: () => setState(() => _tabIndex = 2),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_tabIndex) {
              0 => _buildHighlightsTab(t),
              1 => _buildNotesTab(t),
              _ => _buildBookmarksTab(t),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightsTab(ReaderThemeKind t) {
    if (widget.highlights.isEmpty) {
      return _emptyMessage(t, 'هنوز چیزی برجسته نکرده‌اید.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      itemCount: widget.highlights.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final h = widget.highlights[index];
        return _NotebookItemCard(
          theme: t,
          accentColor: h.swatchColor,
          onTap: () => widget.onJumpToHighlight(h),
          onDelete: () => widget.onDeleteHighlight(h),
          deleteTooltip: 'حذف برجسته‌سازی',
          child: Text(
            h.selectedText.isNotEmpty ? h.selectedText : 'عبارت برجسته',
            textAlign: TextAlign.justify,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: t.textPrimary,
              fontSize: 15.2,
              height: 1.8,
            ),
          ),
        );
      },
    );
  }

  Widget _buildNotesTab(ReaderThemeKind t) {
    if (widget.notes.isEmpty) {
      return _emptyMessage(t, 'هنوز یادداشتی نگذاشته‌اید.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      itemCount: widget.notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final n = widget.notes[index];
        return _NotebookItemCard(
          theme: t,
          accentColor: AsbColors.highlightPink,
          onTap: () => widget.onJumpToNote(n),
          onDelete: () => widget.onDeleteNote(n),
          deleteTooltip: 'حذف یادداشت',
          footer: Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: t.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              n.noteText,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                color: t.textSecondary,
                fontSize: 14.4,
                height: 1.7,
              ),
            ),
          ),
          child: Text(
            n.selectedText.isNotEmpty ? n.selectedText : 'عبارت یادداشت',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.justify,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: t.textPrimary,
              fontSize: 15.2,
              height: 1.8,
            ),
          ),
        );
      },
    );
  }

  Widget _buildBookmarksTab(ReaderThemeKind t) {
    if (widget.bookmarks.isEmpty) {
      return _emptyMessage(t, 'هنوز نشانی نگذاشته‌اید.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      itemCount: widget.bookmarks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final b = widget.bookmarks[index];
        return _NotebookItemCard(
          theme: t,
          accentColor: AsbColors.ochre,
          onTap: () => widget.onJumpToBookmark(b),
          onDelete: () => widget.onDeleteBookmark(b),
          deleteTooltip: 'حذف نشانک',
          child: Text(
            b.snippet.isNotEmpty ? '${b.snippet}…' : 'نشانک…',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.justify,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: t.textPrimary,
              fontSize: 15.2,
              fontStyle: FontStyle.italic,
              height: 1.8,
            ),
          ),
        );
      },
    );
  }

  Widget _emptyMessage(ReaderThemeKind t, String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            color: t.textSecondary,
            fontSize: 15.2,
            height: 1.8,
          ),
        ),
      ),
    );
  }
}

class _NotebookItemCard extends StatelessWidget {
  const _NotebookItemCard({
    required this.theme,
    required this.accentColor,
    required this.onTap,
    required this.onDelete,
    required this.deleteTooltip,
    required this.child,
    this.footer,
  });

  final ReaderThemeKind theme;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final String deleteTooltip;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: theme.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 42, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(color: accentColor, width: 3),
                      ),
                    ),
                    child: child,
                  ),
                  ?footer,
                ],
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: Tooltip(
                message: deleteTooltip,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: onDelete,
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Center(
                      child: SvgPicture.string(
                        ReaderOverlaySvgs.close,
                        width: 20,
                        height: 20,
                        colorFilter: ColorFilter.mode(
                          theme.textSecondary,
                          BlendMode.srcIn,
                        ),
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
  }
}

class _NotebookTabButton extends StatelessWidget {
  const _NotebookTabButton({
    required this.label,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool active;
  final ReaderThemeKind theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: active ? AsbColors.ochre : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.6,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : theme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Full Footnotes index sheet (`فهرست پانویس‌ها`), opened from `.fn-card` or TOC/Notebook.
class ReaderFootnotesSheet extends StatefulWidget {
  const ReaderFootnotesSheet({
    super.key,
    required this.theme,
    required this.footnotes,
    required this.onJumpToFootnote,
    this.onOpenHref,
  });

  final ReaderThemeKind theme;
  final List<ReaderFootnote> footnotes;
  final ValueChanged<ReaderFootnote> onJumpToFootnote;
  final ValueChanged<String>? onOpenHref;

  @override
  State<ReaderFootnotesSheet> createState() => _ReaderFootnotesSheetState();
}

class _ReaderFootnotesSheetState extends State<ReaderFootnotesSheet> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final t = widget.theme;
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = math.min(screenH * 0.62, 540.0);

    return _SheetFrame(
      theme: t,
      maxHeight: sheetH,
      fixedHeight: sheetH,
      desktopTitle: 'فهرست پانویس‌ها',
      desktopTrailing: Text(
        '${PersianUtils.toPersianDigits(widget.footnotes.length)} پانویس',
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          color: t.textSecondary,
          fontSize: 12.5,
        ),
      ),
      child: Column(
        children: [
          if (!isDesktopNative) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  Text(
                    'فهرست پانویس‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: t.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${PersianUtils.toPersianDigits(widget.footnotes.length)} پانویس',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: t.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.border),
          ],
          Expanded(
            child: widget.footnotes.isEmpty
                ? Center(
                    child: Text(
                      'پانویسی در این اثر وجود ندارد.',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: t.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                    itemCount: widget.footnotes.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: t.border),
                    itemBuilder: (_, index) {
                      final note = widget.footnotes[index];
                      final isRtl = isAsbRtlText(note.text);
                      final spans = buildAsbFootnoteSpans(
                        note: note,
                        baseStyle: TextStyle(
                          fontFamily: AsbFonts.primary,
                          color: t.textPrimary,
                          fontSize: 14,
                          height: 1.75,
                        ),
                        recognizers: _recognizers,
                        onOpenHref: widget.onOpenHref,
                      );
                      return InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => widget.onJumpToFootnote(note),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                constraints: const BoxConstraints(minWidth: 24),
                                height: 24,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  color: AsbColors.ochre.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  note.isTitleNote
                                      ? '*'
                                      : PersianUtils.toPersianDigits(
                                          note.number,
                                        ),
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    color: AsbColors.ochre,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: RichText(
                                  textDirection: isRtl
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                  text: TextSpan(children: spans),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Modal dialog for adding or editing a personal margin note (`#reader-note-modal`).
///
/// Owns its [TextEditingController] lifecycle inside [State.dispose] so the
/// closing dialog transition never touches a disposed controller.
class ReaderNoteEditorDialog extends StatefulWidget {
  const ReaderNoteEditorDialog({
    super.key,
    required this.theme,
    required this.isEditing,
    this.initialText = '',
    this.selectedText = '',
  });

  final ReaderThemeKind theme;
  final bool isEditing;
  final String initialText;
  final String selectedText;

  @override
  State<ReaderNoteEditorDialog> createState() => _ReaderNoteEditorDialogState();
}

class _ReaderNoteEditorDialogState extends State<ReaderNoteEditorDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: t.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.sheetBorder),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Spacer(),
                  Tooltip(
                    message: 'بستن',
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: SvgPicture.string(
                            ReaderOverlaySvgs.close,
                            width: 20,
                            height: 20,
                            colorFilter: ColorFilter.mode(
                              t.textSecondary,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                widget.isEditing
                    ? 'ویرایش یادداشت'
                    : 'افزودن حاشیه‌نویسی و یادداشت',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  color: t.textPrimary,
                  fontSize: 17.6,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                minLines: 4,
                maxLines: 5,
                maxLength: 1000,
                autofocus: true,
                textDirection: TextDirection.rtl,
                contextMenuBuilder: (ctx, state) =>
                    buildAsbTextContextMenu(ctx, state, readerTheme: t),
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  color: t.textPrimary,
                  fontSize: 14.4,
                  height: 1.75,
                ),
                decoration: InputDecoration(
                  hintText: 'یادداشت خود را درباره‌ی این بخش بنویسید…',
                  hintStyle: TextStyle(
                    fontFamily: AsbFonts.primary,
                    color: t.textSecondary.withValues(alpha: 0.7),
                  ),
                  counterText: '',
                  filled: true,
                  fillColor: t.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: t.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: t.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AsbColors.ochre),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              FilledButton(
                onPressed: () {
                  final clean = _controller.text.trim();
                  if (clean.isEmpty) return;
                  Navigator.of(context).pop(clean);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13.6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'ثبت یادداشت',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

enum CrossDeviceSyncChoice { useCloud, useLocal, dismiss }

/// Matches website `#cross-device-sync-modal` 1:1.
class ReaderCrossDeviceSyncDialog extends StatelessWidget {
  const ReaderCrossDeviceSyncDialog({super.key, required this.theme});

  final ReaderThemeKind theme;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: t.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.sheetBorder),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Spacer(),
                  Tooltip(
                    message: 'بستن',
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () => Navigator.of(
                        context,
                      ).pop(CrossDeviceSyncChoice.dismiss),
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: SvgPicture.string(
                            ReaderOverlaySvgs.close,
                            width: 20,
                            height: 20,
                            colorFilter: ColorFilter.mode(
                              t.textSecondary,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'موقعیت مطالعه‌ی شما در دستگاه دیگری به‌روز شده‌است. از کجا ادامه می‌دهید؟',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  color: t.textPrimary,
                  fontSize: 15.2,
                  height: 1.75,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pop(CrossDeviceSyncChoice.useCloud),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'ادامه از آخرین موقعیت',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () =>
                    Navigator.of(context).pop(CrossDeviceSyncChoice.useLocal),
                style: OutlinedButton.styleFrom(
                  foregroundColor: t.textPrimary,
                  side: BorderSide(color: t.border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'ادامه از همین دستگاه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
