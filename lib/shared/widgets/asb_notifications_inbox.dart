import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/notifications_inbox_provider.dart';
import '../../core/services/app_link_handler.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../features/auth/auth_provider.dart';
import 'asb_icons.dart';
import 'asb_toast.dart';

const String kAsbEmptyNotificationsText = 'اعلان جدیدی ندارید.';

String _notifKindLabel(String kind, String code) {
  return switch (kind) {
    'new_works' => 'اثر تازه',
    'reading_pick' => 'پیشنهاد مطالعه',
    'preorder' => 'پیش‌خرید',
    'comments' => 'پاسخ دیدگاه',
    'coupon' => 'کد تخفیف',
    _ => code.isNotEmpty ? 'کد تخفیف' : 'اطلاعیه',
  };
}

String _notifRelativeTime(String iso) {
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

/// Bell icon button shown ONLY when the user is signed in.
/// On desktop, opens an anchored popover via [showGeneralDialog] so background
/// scrolling is completely locked. On mobile, opens a scrollable modal bottom sheet.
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
      final panelWidth = (screen.width - 24).clamp(280.0, 368.0);
      double top = 96;
      double left = 24;
      if (box != null && box.hasSize) {
        final offset = box.localToGlobal(Offset.zero);
        top = (offset.dy + box.size.height + 8).clamp(48.0, screen.height - 200);
        left = offset.dx.clamp(12.0, screen.width - panelWidth - 12);
      }
      showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'بستن صندوق اعلان‌ها',
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (dialogCtx, _, __) {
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

    final unreadCount =
        ref.watch(notificationsInboxProvider.select((s) => s.unreadCount));
    final badgeText = unreadCount > 99
        ? '۹۹+'
        : PersianUtils.toPersianDigits('$unreadCount');

    final bellChild = Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.all(2),
          child: AsbSvgIcon(
            AsbIcons.accountBell,
            size: isDesktop ? 20 : 21,
            color: iconColor,
          ),
        ),
        if (unreadCount > 0)
          Positioned(
            top: -5,
            left: -5,
            child: Container(
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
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
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );

    if (isDesktop) {
      return Tooltip(
        message: 'صندوق اعلان‌ها',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(10),
            hoverColor: hoverColor ?? context.asb.surface,
            onTap: () => _openInbox(context, ref),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(child: bellChild),
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: 'صندوق اعلان‌ها',
      onPressed: () => _openInbox(context, ref),
      icon: bellChild,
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

  void _openItem(BuildContext context, AsbInboxNotification item) {
    unawaited(
      ref.read(notificationsInboxProvider.notifier).markRead(item.id),
    );
    final router = GoRouter.maybeOf(context);
    widget.onClose();
    if (router == null) return;
    final raw = item.link.trim();
    final uri = raw.startsWith('/')
        ? Uri.tryParse('https://www.asbpub.org$raw')
        : Uri.tryParse(raw);
    if (uri == null) return;
    final resolved = AsbAppLinkHandler.resolveUri(uri);
    if (resolved != null) {
      router.push(resolved.routePath);
    }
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

    return Container(
      constraints: BoxConstraints(
        maxHeight: widget.isDesktop ? 440 : double.infinity,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: widget.isDesktop
            ? BorderRadius.circular(16)
            : const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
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
                if (state.unreadCount > 0) ...[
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
                      '${PersianUtils.toPersianDigits('${state.unreadCount}')} خوانده‌نشده',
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
                if (state.unreadCount > 0)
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
                IconButton(
                  tooltip: 'بستن',
                  onPressed: widget.onClose,
                  iconSize: 18,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: AsbSvgIcon(
                    AsbIcons.close,
                    size: 16,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          Flexible(
            child: state.isLoading && state.items.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                  )
                : state.items.isEmpty
                    ? Padding(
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
                      )
                    : RawScrollbar(
                        controller: _scrollController,
                        thumbVisibility: widget.isDesktop,
                        scrollbarOrientation: ScrollbarOrientation.right,
                        thickness: 5,
                        radius: const Radius.circular(999),
                        thumbColor: AsbColors.ochre.withValues(alpha: 0.48),
                        child: ListView.separated(
                          controller: _scrollController,
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(10),
                          itemCount: state.items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (ctx, i) {
                            final item = state.items[i];
                            final time = _notifRelativeTime(item.createdAt);
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _openItem(context, item),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: item.read
                                      ? palette.body
                                      : AsbColors.ochre.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: item.read
                                        ? palette.border
                                        : AsbColors.ochre
                                            .withValues(alpha: 0.42),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          _notifKindLabel(item.kind, item.code),
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 11.2,
                                            fontWeight: FontWeight.w600,
                                            color: item.read
                                                ? palette.textSecondary
                                                : AsbColors.ochre,
                                          ),
                                        ),
                                        const Spacer(),
                                        if (time.isNotEmpty)
                                          Text(
                                            time,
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
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      item.title,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 13.4,
                                        fontWeight: FontWeight.w700,
                                        height: 1.5,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    if (item.body.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        item.body,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 12.2,
                                          height: 1.6,
                                          color: palette.textSecondary,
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
                                          color: AsbColors.ochre
                                              .withValues(alpha: 0.09),
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          border: Border.all(
                                            color: AsbColors.ochre
                                                .withValues(alpha: 0.55),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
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
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(7),
                                              onTap: () =>
                                                  _copyCode(context, item),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AsbColors.ochre,
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                                child: const Text(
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
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
