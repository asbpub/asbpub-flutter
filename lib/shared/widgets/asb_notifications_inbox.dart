import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/notifications_inbox_provider.dart';
import '../../core/services/app_link_handler.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../features/auth/auth_provider.dart';
import 'asb_close_button.dart';
import 'asb_icons.dart';
import 'asb_toast.dart';

const String kAsbEmptyNotificationsText = 'اعلان تازه‌ای ندارید.';

String asbNotifKindLabel(String kind, String code, {String title = ''}) {
  return switch (kind) {
    'new_works' => 'اثر تازه',
    'reading_pick' => 'پیشنهاد مطالعه',
    'preorder' => 'پیش‌خرید',
    'gift' => 'هدیه',
    'app_update' => 'به‌روزرسانی برنامه',
    'comments' => title.contains('ثبت شد') ? 'تأیید دیدگاه' : 'پاسخ دیدگاه',
    'coupon' => 'کد تخفیف',
    _ => code.isNotEmpty ? 'کد تخفیف' : 'اطلاعیه',
  };
}

String asbNotifRelativeTime(String iso) {
  final parsed = DateTime.tryParse(iso)?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (diff.inSeconds < 60) return 'همین الان';
  if (diff.inMinutes < 60) {
    return '${PersianUtils.toPersianDigits('${diff.inMinutes}')} دقیقه پیش';
  }
  if (diff.inHours < 24) {
    return '${PersianUtils.toPersianDigits('${diff.inHours}')} ساعت پیش';
  }
  if (diff.inDays == 1) return 'دیروز';
  if (diff.inDays < 30) {
    return '${PersianUtils.toPersianDigits('${diff.inDays}')} روز پیش';
  }
  final months = (diff.inDays / 30).floor();
  return '${PersianUtils.toPersianDigits('$months')} ماه پیش';
}

String asbNotifFullDate(String iso) {
  final parsed = DateTime.tryParse(iso)?.toLocal();
  if (parsed == null) return '';
  final j = PersianUtils.toJalali(parsed);
  final month = PersianUtils.jalaliMonthNames[j.month - 1];
  final hh = parsed.hour.toString().padLeft(2, '0');
  final mm = parsed.minute.toString().padLeft(2, '0');
  return PersianUtils.toPersianDigits('${j.day} $month ${j.year} ساعت $hh:$mm');
}

Future<void> asbOpenNotificationItem(
  BuildContext context,
  WidgetRef ref,
  AsbInboxNotification item, {
  VoidCallback? beforeNavigate,
}) async {
  unawaited(
    ref.read(notificationsInboxProvider.notifier).markRead(item.id),
  );
  final router = GoRouter.maybeOf(context);
  beforeNavigate?.call();
  final raw = item.link.trim();
  final uri = raw.startsWith('/')
      ? Uri.tryParse('https://www.asbpub.org$raw')
      : Uri.tryParse(raw);
  if (uri == null) return;
  final resolved = AsbAppLinkHandler.resolveUri(uri);
  if (resolved != null && router != null) {
    router.push(resolved.routePath);
    return;
  }
  if (AsbAppLinkHandler.isExternalOnlyUri(uri) ||
      uri.scheme == 'https' ||
      uri.scheme == 'http') {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}

/// Shared notification card widget used inside both the bell popover/sheet
/// and the standalone `/notifications` screen.
class AsbNotificationCard extends StatelessWidget {
  const AsbNotificationCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onCopyCode,
    this.onDismiss,
    this.surfaceColor,
    this.timeText,
    this.compact = true,
  });

  final AsbInboxNotification item;
  final VoidCallback onTap;
  final VoidCallback onCopyCode;
  final VoidCallback? onDismiss;
  final Color? surfaceColor;
  final String? timeText;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final redeemedColor =
        isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
    final label = asbNotifKindLabel(item.kind, item.code, title: item.title);
    final resolvedTime = timeText ?? asbNotifRelativeTime(item.createdAt);
    final isGift = item.kind == 'gift' && item.giftCode.isNotEmpty;
    final isRedeemed = item.giftStatus == 'redeemed';

    final cardBg = item.read
        ? (surfaceColor ?? palette.body)
        : AsbColors.ochre.withValues(alpha: 0.07);

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(12),
        hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
        onTap: onTap,
        child: Container(
          padding: compact
              ? const EdgeInsets.all(12)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: item.read
                  ? palette.border
                  : AsbColors.ochre.withValues(alpha: 0.45),
            ),
          ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      color:
                          item.read ? palette.textSecondary : AsbColors.ochre,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (resolvedTime.isNotEmpty)
                  Text(
                    resolvedTime,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11,
                      color: palette.textMuted,
                    ),
                  ),
                if (!item.read) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AsbColors.ochre,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
                if (onDismiss != null) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'رد کردن اعلان',
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        hoverColor:
                            AsbColors.highlightRed.withValues(alpha: 0.14),
                        onTap: onDismiss,
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: compact ? 13.4 : 14.2,
                fontWeight: FontWeight.w700,
                height: 1.55,
                color: palette.textPrimary,
              ),
            ),
            if (item.body.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                item.body,
                textAlign: TextAlign.start,
                maxLines: compact ? 3 : null,
                overflow: compact ? TextOverflow.ellipsis : null,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: compact ? 12.2 : 13,
                  height: 1.65,
                  color: palette.textSecondary,
                ),
              ),
            ],
            if (isGift) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isRedeemed
                        ? const Color(0xFF2E7D32).withValues(alpha: 0.12)
                        : AsbColors.ochre.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isRedeemed
                          ? redeemedColor.withValues(alpha: 0.35)
                          : AsbColors.ochre.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    isRedeemed ? 'دریافت‌شده' : 'مشاهده و دریافت هدیه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      color: isRedeemed ? redeemedColor : AsbColors.ochre,
                    ),
                  ),
                ),
              ),
            ],
            if (item.code.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.code,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.6,
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    ),
                    Material(
                      color: AsbColors.ochre,
                      borderRadius: BorderRadius.circular(7),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        borderRadius: BorderRadius.circular(7),
                        hoverColor: Colors.black.withValues(alpha: 0.12),
                        onTap: onCopyCode,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            'کپی کد',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.4,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

/// Bell icon button shown ONLY when the user is signed in.
class AsbNotificationBellButton extends ConsumerWidget {
  const AsbNotificationBellButton({
    super.key,
    required this.isDesktop,
    required this.iconColor,
    this.hoverColor,
  });

  final bool isDesktop;
  final Color iconColor;
  final Color? hoverColor;

  void _openInbox(BuildContext context, WidgetRef ref) {
    unawaited(ref.read(notificationsInboxProvider.notifier).refresh(force: true));
    if (isDesktop) {
      final box = context.findRenderObject() as RenderBox?;
      final screen = MediaQuery.sizeOf(context);
      final panelWidth = (screen.width - 24).clamp(280.0, 376.0);
      double top = 96;
      double left = 24;
      if (box != null && box.hasSize) {
        final offset = box.localToGlobal(Offset.zero);
        top = (offset.dy + box.size.height + 8).clamp(48.0, screen.height - 200);
        left = offset.dx.clamp(12.0, screen.width - panelWidth - 12);
      }
      showGeneralDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: 'بستن صندوق اعلان‌ها',
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (dialogCtx, _, _) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Stack(
              children: [
                Positioned(
                  top: top,
                  left: left,
                  width: panelWidth,
                  child: Material(
                    color: Colors.transparent,
                    child: _AsbNotificationsPanel(
                      isDesktop: true,
                      onClose: () => Navigator.of(dialogCtx).pop(),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        transitionBuilder: (ctx, anim, _, child) {
          return FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
              ),
              alignment: Alignment.topLeft,
              child: child,
            ),
          );
        },
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final maxHeight = MediaQuery.sizeOf(sheetCtx).height * 0.78;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: _AsbNotificationsPanel(
              isDesktop: false,
              onClose: () => Navigator.of(sheetCtx).pop(),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (!auth.isLoggedIn) return const SizedBox.shrink();

    final unread = ref.watch(
      notificationsInboxProvider.select((s) => s.popoverUnreadCount),
    );
    final badgeText = unread > 99
        ? '۹۹+'
        : PersianUtils.toPersianDigits('$unread');

    return SizedBox(
      width: isDesktop ? 36 : 40,
      height: isDesktop ? 36 : 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: IconButton(
              tooltip: 'اعلان‌ها',
              onPressed: () => _openInbox(context, ref),
              iconSize: isDesktop ? 19 : 21,
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(
                width: isDesktop ? 34 : 40,
                height: isDesktop ? 34 : 40,
              ),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              hoverColor: hoverColor,
              icon: AsbSvgIcon(
                AsbIcons.accountBell,
                size: isDesktop ? 19 : 21,
                color: iconColor,
              ),
            ),
          ),
          if (unread > 0)
            Positioned(
              top: 2,
              left: 1,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: AsbColors.ochre,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: context.asb.body,
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 9.8,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.1,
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

class _AsbNotificationsPanel extends ConsumerStatefulWidget {
  const _AsbNotificationsPanel({
    required this.isDesktop,
    required this.onClose,
  });

  final bool isDesktop;
  final VoidCallback onClose;

  @override
  ConsumerState<_AsbNotificationsPanel> createState() =>
      _AsbNotificationsPanelState();
}

class _AsbNotificationsPanelState
    extends ConsumerState<_AsbNotificationsPanel> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _copyCode(
    BuildContext context,
    AsbInboxNotification item,
  ) async {
    await Clipboard.setData(ClipboardData(text: item.code));
    unawaited(
      ref.read(notificationsInboxProvider.notifier).markRead(item.id),
    );
    if (context.mounted) {
      showAsbToast(context, 'کد تخفیف ${item.code} کپی شد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(notificationsInboxProvider);
    final popoverItems = state.popoverItems;
    final popoverUnread = popoverItems.length;
    final previewItems = popoverItems.take(8).toList(growable: false);

    return Container(
      constraints: BoxConstraints(
        maxHeight: widget.isDesktop ? 480 : double.infinity,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: widget.isDesktop
            ? BorderRadius.circular(16)
            : const BorderRadius.vertical(top: Radius.circular(22)),
        border: widget.isDesktop ? Border.all(color: palette.border) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        bottom: !widget.isDesktop,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.isDesktop)
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 2),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Text(
                    'اعلان‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (popoverUnread > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AsbColors.ochre.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${PersianUtils.toPersianDigits('$popoverUnread')} تازه',
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (popoverUnread > 0)
                    TextButton(
                      onPressed: () => ref
                          .read(notificationsInboxProvider.notifier)
                          .markAllRead(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'همه خوانده شد',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  AsbCloseButton(
                    size: 32,
                    iconSize: 18,
                    borderRadius: 8,
                    color: palette.textSecondary,
                    onPressed: widget.onClose,
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            Flexible(
              child: state.isLoading && state.items.isEmpty
                  ? const SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          heightFactor: 1,
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ),
                      ),
                    )
                  : previewItems.isEmpty
                      ? SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 42,
                            ),
                            child: Text(
                              kAsbEmptyNotificationsText,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        )
                      : widget.isDesktop
                          ? RawScrollbar(
                              controller: _scrollController,
                              thumbVisibility: true,
                              scrollbarOrientation: ScrollbarOrientation.right,
                              thickness: 5,
                              radius: const Radius.circular(999),
                              thumbColor:
                                  AsbColors.ochre.withValues(alpha: 0.48),
                              child: ListView.separated(
                                controller: _scrollController,
                                shrinkWrap: true,
                                padding: const EdgeInsets.all(10),
                                itemCount: previewItems.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (ctx, i) {
                                  final item = previewItems[i];
                                  return AsbNotificationCard(
                                    item: item,
                                    onTap: () => unawaited(
                                      asbOpenNotificationItem(
                                        context,
                                        ref,
                                        item,
                                        beforeNavigate: widget.onClose,
                                      ),
                                    ),
                                    onCopyCode: () => _copyCode(context, item),
                                    onDismiss: () => unawaited(
                                      ref
                                          .read(notificationsInboxProvider
                                              .notifier)
                                          .dismissFromPopover(item.id),
                                    ),
                                  );
                                },
                              ),
                            )
                          : ListView.separated(
                              controller: _scrollController,
                              shrinkWrap: true,
                              padding: const EdgeInsets.all(10),
                              itemCount: previewItems.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, i) {
                                final item = previewItems[i];
                                return AsbNotificationCard(
                                  item: item,
                                  onTap: () => unawaited(
                                    asbOpenNotificationItem(
                                      context,
                                      ref,
                                      item,
                                      beforeNavigate: widget.onClose,
                                    ),
                                  ),
                                  onCopyCode: () => _copyCode(context, item),
                                  onDismiss: () => unawaited(
                                    ref
                                        .read(
                                            notificationsInboxProvider.notifier)
                                        .dismissFromPopover(item.id),
                                  ),
                                );
                              },
                            ),
            ),
            Divider(height: 1, color: palette.border),
            InkWell(
              mouseCursor: SystemMouseCursors.click,
              hoverColor: AsbColors.ochre.withValues(alpha: 0.09),
              onTap: () {
                final router = GoRouter.maybeOf(context);
                widget.onClose();
                router?.push('/notifications');
              },
              child: const SizedBox(
                width: double.infinity,
                height: 44,
                child: Center(
                  child: Text(
                    'مشاهده‌ی همه‌ی اعلان‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AsbColors.ochre,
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
