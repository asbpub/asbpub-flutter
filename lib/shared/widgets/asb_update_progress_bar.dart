import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';

/// Sleek Telegram-style floating progress bar shown during in-app APK updates.
class AsbUpdateProgressBar extends ConsumerWidget {
  const AsbUpdateProgressBar({super.key});

  static String formatMegabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    final fixed = mb >= 10 ? mb.toStringAsFixed(0) : mb.toStringAsFixed(1);
    return PersianUtils.toPersianDigits(fixed.replaceAll('.', '٫'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(asbUpdateDownloadProvider);
    final notifier = ref.read(asbUpdateDownloadProvider.notifier);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.28),
          end: Offset.zero,
        ).animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: !state.isVisible
          ? const SizedBox.shrink(key: ValueKey('update-bar-hidden'))
          : AsbUpdateProgressBarContent(
              key: ValueKey('update-bar-${state.phase.name}'),
              state: state,
              onCancel: notifier.cancelUpdate,
              onRetry: state.info == null
                  ? null
                  : () => notifier.startUpdate(state.info!),
              onDismiss: notifier.dismiss,
            ),
    );
  }
}

class AsbUpdateProgressBarContent extends StatelessWidget {
  const AsbUpdateProgressBarContent({
    super.key,
    required this.state,
    required this.onCancel,
    required this.onRetry,
    required this.onDismiss,
  });

  final AsbUpdateDownloadState state;
  final VoidCallback onCancel;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  String _headline() {
    switch (state.phase) {
      case AsbUpdatePhase.idle:
        return '';
      case AsbUpdatePhase.downloading:
        final ver = state.versionName.trim();
        return ver.isEmpty
            ? 'در حال دریافت نسخه‌ی تازه…'
            : 'در حال دریافت نسخه‌ی ${PersianUtils.toPersianDigits(ver)}…';
      case AsbUpdatePhase.verifying:
        return 'در حال بررسی اصالت فایل…';
      case AsbUpdatePhase.installing:
        return 'در حال باز کردن نصب‌کننده…';
      case AsbUpdatePhase.error:
        return (state.errorMessage != null && state.errorMessage!.isNotEmpty)
            ? state.errorMessage!
            : 'خطا در دریافت به‌روزرسانی';
    }
  }

  String _subtitle() {
    if (state.phase == AsbUpdatePhase.error) {
      return 'در صورت تمایل دوباره تلاش کنید';
    }
    if (state.phase == AsbUpdatePhase.verifying) {
      return 'بررسی امضا و یکپارچگی بسته';
    }
    if (state.phase == AsbUpdatePhase.installing) {
      final ver = state.versionName.trim();
      return ver.isEmpty
          ? 'آماده‌ی نصب بر روی دستگاه'
          : 'آماده‌ی نصب نسخه‌ی ${PersianUtils.toPersianDigits(ver)}';
    }
    if (state.totalBytes > 0) {
      final got = AsbUpdateProgressBar.formatMegabytes(state.receivedBytes);
      final tot = AsbUpdateProgressBar.formatMegabytes(state.totalBytes);
      return '$got از $tot مگابایت';
    }
    if (state.receivedBytes > 0) {
      return '${AsbUpdateProgressBar.formatMegabytes(state.receivedBytes)} مگابایت دریافت شد';
    }
    return 'در حال برقراری ارتباط…';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isError = state.phase == AsbUpdatePhase.error;
    final ringColor = isError ? AsbColors.highlightRed : AsbColors.ochre;
    final pct = state.progress != null
        ? (state.progress! * 100).round().clamp(0, 100)
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: ringColor.withValues(alpha: isDark ? 0.42 : 0.34),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                child: Row(
                  children: [
                    _LeadingProgressRing(
                      phase: state.phase,
                      progress: state.progress,
                      ringColor: ringColor,
                      onCancel: onCancel,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _headline(),
                            maxLines: isError ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.0,
                              fontWeight: FontWeight.w600,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _subtitle(),
                            maxLines: isError ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.4,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isError) ...[
                      if (onRetry != null)
                        TextButton(
                          onPressed: onRetry,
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
                            'تلاش دوباره',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      IconButton(
                        onPressed: onDismiss,
                        tooltip: 'بستن',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: palette.textSecondary,
                        ),
                      ),
                    ] else if (pct != null &&
                        state.phase == AsbUpdatePhase.downloading)
                      Text(
                        '${PersianUtils.toPersianDigits(pct)}٪',
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.2,
                          fontWeight: FontWeight.w700,
                          color: AsbColors.ochre,
                        ),
                      ),
                  ],
                ),
              ),
              if (!isError)
                SizedBox(
                  height: 3,
                  child: state.progress == null
                      ? LinearProgressIndicator(
                          backgroundColor:
                              AsbColors.ochre.withValues(alpha: 0.14),
                          color: AsbColors.ochre,
                          minHeight: 3,
                        )
                      : TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: state.progress!),
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          builder: (_, val, _) => LinearProgressIndicator(
                            value: val,
                            backgroundColor:
                                AsbColors.ochre.withValues(alpha: 0.14),
                            color: AsbColors.ochre,
                            minHeight: 3,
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

class _LeadingProgressRing extends StatelessWidget {
  const _LeadingProgressRing({
    required this.phase,
    required this.progress,
    required this.ringColor,
    required this.onCancel,
  });

  final AsbUpdatePhase phase;
  final double? progress;
  final Color ringColor;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final canCancel = phase == AsbUpdatePhase.downloading;

    Widget centerGlyph;
    if (canCancel) {
      centerGlyph = Icon(
        Icons.close_rounded,
        size: 16,
        color: palette.textPrimary,
      );
    } else if (phase == AsbUpdatePhase.verifying) {
      centerGlyph = const Icon(
        Icons.verified_user_outlined,
        size: 16,
        color: AsbColors.ochre,
      );
    } else if (phase == AsbUpdatePhase.installing) {
      centerGlyph = const Icon(
        Icons.check_rounded,
        size: 17,
        color: AsbColors.ochre,
      );
    } else {
      centerGlyph = const Icon(
        Icons.error_outline_rounded,
        size: 17,
        color: AsbColors.highlightRed,
      );
    }

    final ring = SizedBox(
      width: 38,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: phase == AsbUpdatePhase.error
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AsbColors.highlightRed.withValues(alpha: 0.12),
                    ),
                  )
                : progress == null
                    ? CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: ringColor,
                        backgroundColor: ringColor.withValues(alpha: 0.18),
                      )
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: progress!),
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        builder: (_, val, _) => CircularProgressIndicator(
                          value: val,
                          strokeWidth: 2.6,
                          color: ringColor,
                          backgroundColor: ringColor.withValues(alpha: 0.18),
                        ),
                      ),
          ),
          centerGlyph,
        ],
      ),
    );

    if (!canCancel) return ring;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onCancel,
        behavior: HitTestBehavior.opaque,
        child: Tooltip(
          message: 'توقف دریافت',
          child: ring,
        ),
      ),
    );
  }
}
