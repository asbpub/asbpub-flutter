import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_close_button.dart';
import 'asb_icons.dart';

/// Shows a desktop-native obsidian-and-gold update prompt with optional
/// release notes and clear auto-update CTA.
Future<bool?> showAsbDesktopUpdateDialog(
  BuildContext context,
  AppUpdateInfo info,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final palette = context.asb;
  final surface = isDark ? AsbColors.charcoalMain : AsbColors.lightSurface;
  final notes = info.notes.trim();
  final ver = info.versionName.trim();

  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AsbColors.ochre.withValues(alpha: isDark ? 0.42 : 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.52 : 0.18),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AsbColors.brandCream,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: palette.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const AsbSvgIcon(
                        AsbIcons.brandHorse,
                        size: 30,
                        color: AsbColors.charcoalMain,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'نسخه‌ی جدید نشر اسب آماده است',
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          if (ver.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AsbColors.ochre.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: AsbColors.ochre.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                'نسخه‌ی ${PersianUtils.toPersianDigits(ver)}',
                                style: const TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11.4,
                                  fontWeight: FontWeight.w700,
                                  color: AsbColors.ochre,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'به‌روزرسانی به صورت خودکار در همین پنجره دریافت، اعتبارسنجی (SHA-256) و آماده‌ی نصب می‌شود.',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.4,
                    height: 1.72,
                    color: palette.textSecondary,
                  ),
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _AsbReleaseNotesBox(
                    notes: notes,
                    maxHeight: 156,
                    isDesktop: true,
                  ),
                ],
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                      ),
                      child: const Text(
                        'بعداً',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      autofocus: true,
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: const Color(0xFF1A1408),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'به‌روزرسانی خودکار',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

List<String> _parseReleaseNoteItems(String raw) {
  final out = <String>[];
  final bulletPrefix = RegExp(r'^[\-\*\•\–\—\+]+\s*');
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    final cleaned = line.trim().replaceFirst(bulletPrefix, '').trim();
    if (cleaned.isNotEmpty) {
      out.add(cleaned);
    }
  }
  return out;
}

class _AsbReleaseNotesBox extends StatefulWidget {
  const _AsbReleaseNotesBox({
    required this.notes,
    required this.maxHeight,
    required this.isDesktop,
  });

  final String notes;
  final double maxHeight;
  final bool isDesktop;

  @override
  State<_AsbReleaseNotesBox> createState() => _AsbReleaseNotesBoxState();
}

class _AsbReleaseNotesBoxState extends State<_AsbReleaseNotesBox> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _parseReleaseNoteItems(widget.notes);
    if (items.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.asb;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: isDark ? AsbColors.darkSurface : AsbColors.lightBody,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: RawScrollbar(
            controller: _scrollController,
            scrollbarOrientation: ScrollbarOrientation.right,
            thumbVisibility: false,
            interactive: true,
            radius: const Radius.circular(999),
            thickness: 4.5,
            crossAxisMargin: 4,
            mainAxisMargin: 12,
            thumbColor: AsbColors.ochre.withValues(alpha: 0.45),
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: EdgeInsetsDirectional.fromSTEB(
                widget.isDesktop ? 14 : 12,
                11,
                widget.isDesktop ? 14 : 12,
                11,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تغییرات این نسخه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.6,
                      fontWeight: FontWeight.w700,
                      color: AsbColors.ochre,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (items.length == 1)
                    Text(
                      items.first,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: widget.isDesktop ? 12.8 : 12.2,
                        height: 1.72,
                        color: palette.textPrimary,
                      ),
                    )
                  else
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              top: widget.isDesktop ? 8.5 : 7.8,
                            ),
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: AsbColors.ochre,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              items[i],
                              style: TextStyle(
                                fontFamily: AsbFonts.primary,
                                fontSize: widget.isDesktop ? 12.8 : 12.2,
                                height: 1.72,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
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

/// Non-blocking, calm floating update mini-modal used on both phone and desktop.
/// Shows optional release notes («تغییرات این نسخه») without covering or dimming
/// the screen, appearing smoothly outside the reader and requiring no restart.
class AsbGentleUpdateBanner extends StatelessWidget {
  const AsbGentleUpdateBanner({
    super.key,
    required this.info,
    required this.visible,
    required this.isDesktop,
    required this.onAccept,
    required this.onDismiss,
  });

  final AppUpdateInfo? info;
  final bool visible;
  final bool isDesktop;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.asb;
    final surface = isDark ? AsbColors.charcoalMain : AsbColors.lightSurface;
    final activeInfo = info;
    final show = visible && activeInfo != null;
    final noteItems = activeInfo == null
        ? const <String>[]
        : _parseReleaseNoteItems(activeInfo.notes);
    final ver = activeInfo?.versionName.trim() ?? '';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.25),
          end: Offset.zero,
        ).animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: !show
          ? const SizedBox.shrink(key: ValueKey('gentle-update-hidden'))
          : ConstrainedBox(
              key: ValueKey('gentle-update-${activeInfo.versionCode}'),
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 408 : double.infinity,
              ),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    isDesktop ? 16 : 14,
                    isDesktop ? 15 : 13,
                    isDesktop ? 16 : 14,
                    isDesktop ? 14 : 12,
                  ),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(isDesktop ? 16 : 14),
                    border: Border.all(
                      color: AsbColors.ochre.withValues(
                        alpha: isDark ? 0.42 : 0.35,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.50 : 0.16,
                        ),
                        blurRadius: 26,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: isDesktop ? 38 : 34,
                            height: isDesktop ? 38 : 34,
                            decoration: BoxDecoration(
                              color: AsbColors.brandCream,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            alignment: Alignment.center,
                            child: AsbSvgIcon(
                              AsbIcons.brandHorse,
                              size: isDesktop ? 27 : 24,
                              color: AsbColors.charcoalMain,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'نسخه‌ی جدید نشر اسب آماده است',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.display,
                                          fontSize: isDesktop ? 14.2 : 13.4,
                                          fontWeight: FontWeight.w700,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (ver.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AsbColors.ochre.withValues(
                                            alpha: 0.16,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: AsbColors.ochre.withValues(
                                              alpha: 0.4,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          'نسخه‌ی ${PersianUtils.toPersianDigits(ver)}',
                                          style: const TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 10.6,
                                            fontWeight: FontWeight.w700,
                                            color: AsbColors.ochre,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (noteItems.isEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'بدون بستن صفحه، همین حالا به‌روز کنید',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: isDesktop ? 11.8 : 11.3,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          AsbCloseButton(
                            size: 32,
                            iconSize: 18,
                            borderRadius: 8,
                            color: palette.textSecondary,
                            onPressed: onDismiss,
                          ),
                        ],
                      ),
                      if (noteItems.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _AsbReleaseNotesBox(
                          notes: activeInfo.notes,
                          maxHeight: isDesktop ? 168 : 136,
                          isDesktop: isDesktop,
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: TextButton(
                              onPressed: onDismiss,
                              style: TextButton.styleFrom(
                                foregroundColor: palette.textSecondary,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              child: const Text(
                                'بعداً',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12.4,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: FilledButton(
                              onPressed: onAccept,
                              style: FilledButton.styleFrom(
                                backgroundColor: AsbColors.ochre,
                                foregroundColor: const Color(0xFF1A1408),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: EdgeInsets.symmetric(
                                  horizontal: isDesktop ? 16 : 14,
                                  vertical: isDesktop ? 9 : 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                'به‌روزرسانی',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: isDesktop ? 12.6 : 12.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Bespoke obsidian-and-gold desktop floating updater card (396px wide).
class AsbDesktopUpdateCard extends ConsumerWidget {
  const AsbDesktopUpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(asbUpdateDownloadProvider);
    final notifier = ref.read(asbUpdateDownloadProvider.notifier);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.22),
          end: Offset.zero,
        ).animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: !state.isVisible
          ? const SizedBox.shrink(key: ValueKey('desktop-update-hidden'))
          : AsbDesktopUpdateCardContent(
              key: const ValueKey('desktop-update-visible'),
              state: state,
              onCancel: notifier.cancelUpdate,
              onRetry: state.info == null
                  ? null
                  : () => notifier.startUpdate(state.info!),
              onOpenBrowser: notifier.openInBrowser,
              onReopen: state.downloadedFilePath == null
                  ? null
                  : notifier.reopenDownloadedInstaller,
              onDismiss: notifier.dismiss,
            ),
    );
  }
}

class AsbDesktopUpdateCardContent extends StatefulWidget {
  const AsbDesktopUpdateCardContent({
    super.key,
    required this.state,
    required this.onCancel,
    required this.onRetry,
    required this.onOpenBrowser,
    required this.onReopen,
    required this.onDismiss,
  });

  final AsbUpdateDownloadState state;
  final VoidCallback onCancel;
  final VoidCallback? onRetry;
  final VoidCallback onOpenBrowser;
  final VoidCallback? onReopen;
  final VoidCallback onDismiss;

  static String formatMegabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    final fixed = mb >= 10 ? mb.toStringAsFixed(0) : mb.toStringAsFixed(1);
    return PersianUtils.toPersianDigits(fixed.replaceAll('.', '٫'));
  }

  @override
  State<AsbDesktopUpdateCardContent> createState() =>
      _AsbDesktopUpdateCardContentState();
}

class _AsbDesktopUpdateCardContentState
    extends State<AsbDesktopUpdateCardContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  int _activeStepIndex(AsbUpdatePhase phase) {
    switch (phase) {
      case AsbUpdatePhase.downloading:
        return 0;
      case AsbUpdatePhase.verifying:
        return 1;
      case AsbUpdatePhase.installing:
        return 2;
      case AsbUpdatePhase.idle:
      case AsbUpdatePhase.error:
        return -1;
    }
  }

  String _telemetryText(AsbUpdateDownloadState s) {
    if (s.phase == AsbUpdatePhase.verifying) {
      return 'در حال بررسی یکپارچگی فایل…';
    }
    if (s.phase == AsbUpdatePhase.installing) {
      return 'بسته تأیید شد و آماده‌ی نصب است';
    }
    final parts = <String>[];
    if (s.totalBytes > 0) {
      parts.add(
        '${AsbDesktopUpdateCardContent.formatMegabytes(s.receivedBytes)} از ${AsbDesktopUpdateCardContent.formatMegabytes(s.totalBytes)} مگابایت',
      );
    } else if (s.receivedBytes > 0) {
      parts.add(
        '${AsbDesktopUpdateCardContent.formatMegabytes(s.receivedBytes)} مگابایت دریافت شد',
      );
    } else {
      parts.add('در حال اتصال به سرور…');
    }
    if (s.speedBytesPerSec > 0) {
      final spd = AsbDesktopUpdateCardContent.formatMegabytes(
        s.speedBytesPerSec,
      );
      parts.add('$spd مگابایت/ثانیه');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isError = s.phase == AsbUpdatePhase.error;
    final isBusyBar = s.phase == AsbUpdatePhase.downloading ||
        s.phase == AsbUpdatePhase.verifying;
    final accent = isError ? AsbColors.highlightRed : AsbColors.ochre;
    final surface = isDark ? AsbColors.charcoalMain : AsbColors.lightSurface;
    final pct = s.progress != null
        ? (s.progress! * 100).round().clamp(0, 100)
        : null;
    final activeStep = _activeStepIndex(s.phase);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 412,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.42)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.16),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isError
                        ? AsbColors.highlightRed.withValues(alpha: 0.14)
                        : AsbColors.brandCream,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isError
                          ? AsbColors.highlightRed.withValues(alpha: 0.55)
                          : AsbColors.ochre.withValues(alpha: 0.72),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: isError
                      ? const Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: AsbColors.highlightRed,
                        )
                      : const AsbSvgIcon(
                          AsbIcons.brandHorse,
                          size: 24,
                          color: AsbColors.charcoalMain,
                        ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Wrap(
                    spacing: 7,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'به‌روزرسانی نشر اسب',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (s.versionName.trim().isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AsbColors.ochre.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AsbColors.ochre.withValues(alpha: 0.36),
                            ),
                          ),
                          child: Text(
                            'نسخه‌ی ${PersianUtils.toPersianDigits(s.versionName.trim())}',
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 10.6,
                              fontWeight: FontWeight.w700,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ),
                      if (s.usingFallback && !isError)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.border),
                          ),
                          child: Text(
                            'مسیر پشتیبان',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 10.4,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                AsbCloseButton(
                  size: 32,
                  iconSize: 18,
                  borderRadius: 8,
                  color: palette.textSecondary,
                  onPressed: s.phase == AsbUpdatePhase.downloading
                      ? widget.onCancel
                      : widget.onDismiss,
                ),
              ],
            ),

            if (!isError) ...[
              const SizedBox(height: 14),
              // 3-step horizontal stage indicator
              Row(
                children: [
                  _StageChip(
                    label: '۱. دریافت',
                    done: activeStep > 0,
                    active: activeStep == 0,
                  ),
                  _StageConnector(filled: activeStep > 0),
                  _StageChip(
                    label: '۲. بررسی',
                    done: activeStep > 1,
                    active: activeStep == 1,
                  ),
                  _StageConnector(filled: activeStep > 1),
                  _StageChip(
                    label: '۳. نصب',
                    done: activeStep == 2,
                    active: activeStep == 2,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Liquid-gold progress bar (8px tall) with smooth shimmer
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 8,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: AsbColors.ochre.withValues(alpha: 0.14),
                      ),
                      if (s.progress == null)
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final barW = constraints.maxWidth;
                            final pillW = barW * 0.36;
                            return AnimatedBuilder(
                              animation: _shimmerController,
                              builder: (context, _) {
                                final start = -pillW +
                                    _shimmerController.value * (barW + pillW);
                                return Stack(
                                  children: [
                                    PositionedDirectional(
                                      start: start,
                                      top: 0,
                                      bottom: 0,
                                      width: pillW,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          gradient: const LinearGradient(
                                            colors: [
                                              AsbColors.ochreHover,
                                              AsbColors.ochre,
                                              AsbColors.ochreHover,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        )
                      else
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                            begin: 0.0,
                            end: s.progress!.clamp(0.0, 1.0),
                          ),
                          duration: const Duration(milliseconds: 140),
                          curve: Curves.linear,
                          builder: (context, val, _) {
                            return FractionallySizedBox(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: val,
                              child: LayoutBuilder(
                                builder: (context, fillConstraints) {
                                  final fillW = fillConstraints.maxWidth;
                                  final gleamW =
                                      (fillW * 0.32).clamp(24.0, 96.0);
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          gradient: const LinearGradient(
                                            colors: [
                                              AsbColors.ochreHover,
                                              AsbColors.ochre,
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (isBusyBar && val > 0.08 && fillW > 0)
                                        AnimatedBuilder(
                                          animation: _shimmerController,
                                          builder: (context, _) {
                                            final start = -gleamW +
                                                _shimmerController.value *
                                                    (fillW + gleamW);
                                            return Stack(
                                              children: [
                                                PositionedDirectional(
                                                  start: start,
                                                  top: 0,
                                                  bottom: 0,
                                                  width: gleamW,
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        colors: [
                                                          Colors.white
                                                              .withValues(
                                                            alpha: 0.0,
                                                          ),
                                                          Colors.white
                                                              .withValues(
                                                            alpha: 0.36,
                                                          ),
                                                          Colors.white
                                                              .withValues(
                                                            alpha: 0.0,
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                    ],
                                  );
                                },
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 9),
              // Telemetry row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _telemetryText(s),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.4,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (s.phase == AsbUpdatePhase.downloading && pct != null)
                    Text(
                      '${PersianUtils.toPersianDigits(pct)}٪',
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    )
                  else if (s.phase == AsbUpdatePhase.verifying)
                    const Text(
                      'اعتبارسنجی…',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.6,
                        fontWeight: FontWeight.w600,
                        color: AsbColors.ochre,
                      ),
                    )
                  else if (s.phase == AsbUpdatePhase.installing)
                    const Text(
                      '۱۰۰٪',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              // Footer row
              if (s.phase == AsbUpdatePhase.downloading)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: OutlinedButton(
                    onPressed: widget.onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textSecondary,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'لغو دریافت',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else if (s.phase == AsbUpdatePhase.verifying)
                Text(
                  'در حال تطبیق امضای SHA-256…',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.6,
                    color: palette.textMuted,
                  ),
                )
              else if (s.phase == AsbUpdatePhase.installing)
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: AsbColors.ochre,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'نصب‌کننده باز شد',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    if (widget.onReopen != null)
                      TextButton(
                        onPressed: widget.onReopen,
                        style: TextButton.styleFrom(
                          foregroundColor: AsbColors.ochre,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'باز کردن مجدد',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: widget.onDismiss,
                      style: TextButton.styleFrom(
                        foregroundColor: palette.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'بستن',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.8,
                        ),
                      ),
                    ),
                  ],
                ),
            ] else ...[
              const SizedBox(height: 12),
              Text(
                (s.errorMessage != null && s.errorMessage!.isNotEmpty)
                    ? s.errorMessage!
                    : 'خطا در دریافت فایل به‌روزرسانی.',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.6,
                  height: 1.65,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: widget.onDismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: palette.textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'بستن',
                      style: TextStyle(fontFamily: AsbFonts.ui, fontSize: 12),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: widget.onOpenBrowser,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      side: BorderSide(color: palette.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'دریافت از مرورگر',
                      style: TextStyle(fontFamily: AsbFonts.ui, fontSize: 12),
                    ),
                  ),
                  if (widget.onRetry != null)
                    FilledButton(
                      onPressed: widget.onRetry,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: const Color(0xFF1A1408),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'تلاش دوباره',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({
    required this.label,
    required this.done,
    required this.active,
  });

  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = (active || done) ? AsbColors.ochre : palette.textMuted;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done
                ? AsbColors.ochre
                : (active
                    ? AsbColors.ochre.withValues(alpha: 0.18)
                    : Colors.transparent),
            border: Border.all(
              color: (done || active) ? AsbColors.ochre : palette.border,
              width: active ? 2 : 1.2,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AsbColors.ochre.withValues(alpha: 0.42),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(
                  Icons.check_rounded,
                  size: 9.5,
                  color: Color(0xFF1A1408),
                )
              : null,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 11.0,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: fg,
          ),
        ),
      ],
    );
  }
}

class _StageConnector extends StatelessWidget {
  const _StageConnector({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Expanded(
      child: Container(
        height: 1.5,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        color: filled
            ? AsbColors.ochre.withValues(alpha: 0.72)
            : palette.border.withValues(alpha: 0.75),
      ),
    );
  }
}
