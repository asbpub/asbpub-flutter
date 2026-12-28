import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/notifications_inbox_provider.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../shell/desktop_top_bar.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_notifications_inbox.dart';
import '../../shared/widgets/asb_toast.dart';

enum _NotifFilter {
  all('همه'),
  unread('خوانده‌نشده'),
  promo('تخفیف و هدیه'),
  works('آثار و مطالعه'),
  updates('اطلاعیه‌ها');

  const _NotifFilter(this.label);
  final String label;
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();
  _NotifFilter _filter = _NotifFilter.all;
  bool _oldestFirst = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(authProvider).isLoggedIn) {
        unawaited(
          ref.read(notificationsInboxProvider.notifier).refresh(force: true),
        );
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<AsbInboxNotification> _applyFilterAndSort(
    List<AsbInboxNotification> source,
  ) {
    final filtered = source.where((it) {
      return switch (_filter) {
        _NotifFilter.all => true,
        _NotifFilter.unread => !it.read,
        _NotifFilter.promo =>
          it.kind == 'coupon' || it.kind == 'gift' || it.code.isNotEmpty,
        _NotifFilter.works => it.kind == 'new_works' ||
            it.kind == 'reading_pick' ||
            it.kind == 'preorder',
        _NotifFilter.updates => it.kind == 'news' ||
            it.kind == 'comments' ||
            it.kind == 'app_update',
      };
    }).toList();

    filtered.sort((a, b) {
      final ta = DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch ?? 0;
      final tb = DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch ?? 0;
      return _oldestFirst ? ta.compareTo(tb) : tb.compareTo(ta);
    });
    return filtered;
  }

  Future<void> _copyCode(AsbInboxNotification item) async {
    await Clipboard.setData(ClipboardData(text: item.code));
    unawaited(
      ref.read(notificationsInboxProvider.notifier).markRead(item.id),
    );
    if (mounted) {
      showAsbToast(context, 'کد تخفیف ${item.code} کپی شد.');
    }
  }

  Widget _buildFilterStrip(AsbPalette palette) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _NotifFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Builder(
              builder: (_) {
                final f = _NotifFilter.values[i];
                final active = _filter == f;
                return Material(
                  color: active
                      ? AsbColors.ochre.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    borderRadius: BorderRadius.circular(999),
                    hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
                    onTap: () => setState(() => _filter = f),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: active ? AsbColors.ochre : palette.border,
                        ),
                      ),
                      child: Text(
                        f.label,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.2,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                          color:
                              active ? AsbColors.ochre : palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSortControl(AsbPalette palette) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.textPrimary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SortChip(
            label: 'جدیدترین',
            active: !_oldestFirst,
            onTap: () => setState(() => _oldestFirst = false),
          ),
          _SortChip(
            label: 'قدیمی‌ترین',
            active: _oldestFirst,
            onTap: () => setState(() => _oldestFirst = true),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);
    final inbox = ref.watch(notificationsInboxProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final wide = isWideShellWidth(screenWidth);
    final compactControls = screenWidth < 720;
    final horizontalPad = asbCenteredHorizontalPadding(
      screenWidth,
      maxWidth: 820,
      minPadding: wide ? 24 : 16,
    );
    final topPad = asbPageTopPadding(context, mobile: 18, desktop: 26);
    final items = _applyFilterAndSort(inbox.archiveItems);

    Widget content;
    if (!auth.isLoggedIn) {
      content = Padding(
        padding: EdgeInsets.fromLTRB(horizontalPad, topPad, horizontalPad, 40),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              Text(
                'برای دیدن اعلان‌ها، هدیه‌ها و کدهای تخفیف خود وارد حساب کاربری شوید.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.8,
                  height: 1.75,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => showAsbAuthModal(context),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: const Color(0xFF100F0D),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'ورود به حساب کاربری',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      final scrollView = CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  topPad,
                  horizontalPad,
                  18,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.only(bottom: 12),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom:
                                BorderSide(color: AsbColors.ochre, width: 2),
                          ),
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const AsbSvgIcon(
                                  AsbIcons.accountBell,
                                  size: 24,
                                  color: AsbColors.ochre,
                                ),
                                Text(
                                  'اعلان‌ها',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                if (inbox.unreadCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AsbColors.ochre
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${PersianUtils.toPersianDigits('${inbox.unreadCount}')} خوانده‌نشده',
                                      style: const TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 11.4,
                                        fontWeight: FontWeight.w600,
                                        color: AsbColors.ochre,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (inbox.unreadCount > 0)
                              TextButton(
                                onPressed: () => ref
                                    .read(notificationsInboxProvider.notifier)
                                    .markAllRead(),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'همه خوانده شد',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: palette.border),
                          ),
                        ),
                        child: compactControls
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildFilterStrip(palette),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        inbox.isLoading && inbox.items.isEmpty
                                            ? ''
                                            : '${PersianUtils.toPersianDigits('${items.length}')} اعلان',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                      _buildSortControl(palette),
                                    ],
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(child: _buildFilterStrip(palette)),
                                  const SizedBox(width: 12),
                                  _buildSortControl(palette),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              if (inbox.isLoading && inbox.items.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AsbColors.ochre,
                        strokeWidth: 2.4,
                      ),
                    ),
                  ),
                )
              else if (items.isEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    0,
                    horizontalPad,
                    wide ? 40 : 96,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 44,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: AsbColors.ochre.withValues(alpha: 0.10),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AsbColors.ochre.withValues(alpha: 0.24),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const AsbSvgIcon(
                              AsbIcons.accountBell,
                              size: 24,
                              color: AsbColors.ochre,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            inbox.items.isEmpty
                                ? kAsbEmptyNotificationsText
                                : 'در این دسته اعلانی نیست.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14.8,
                              fontWeight: FontWeight.w600,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Text(
                              inbox.items.isEmpty
                                  ? 'خبرهای تازه، هدیه‌ها، پیشنهادهای مطالعه و کدهای تخفیف شما این‌جا ثبت می‌شوند.'
                                  : 'برای دیدن دیگر اعلان‌های خود می‌توانید به دسته‌ی «همه» برگردید.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.8,
                                height: 1.85,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                          if (inbox.items.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => _filter = _NotifFilter.all),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AsbColors.ochre,
                                backgroundColor:
                                    AsbColors.ochre.withValues(alpha: 0.12),
                                side: const BorderSide(color: AsbColors.ochre),
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 8,
                                ),
                              ),
                              child: const Text(
                                'نمایش همه‌ی اعلان‌ها',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12.4,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    0,
                    horizontalPad,
                    wide ? 40 : 96,
                  ),
                  sliver: SliverList.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      final item = items[i];
                      return AsbNotificationCard(
                        item: item,
                        compact: false,
                        surfaceColor: palette.surface,
                        timeText: asbNotifFullDate(item.createdAt),
                        onTap: () =>
                            unawaited(asbOpenNotificationItem(ctx, ref, item)),
                        onCopyCode: () => _copyCode(item),
                      );
                    },
                  ),
                ),
            ],
          );
      content = RefreshIndicator(
        color: AsbColors.ochre,
        onRefresh: () =>
            ref.read(notificationsInboxProvider.notifier).refresh(force: true),
        child: isDesktopNative
            ? RawScrollbar(
                controller: _scrollController,
                thumbVisibility: wide,
                scrollbarOrientation: ScrollbarOrientation.right,
                thickness: 6,
                radius: const Radius.circular(999),
                thumbColor: AsbColors.ochre.withValues(alpha: 0.45),
                child: scrollView,
              )
            : scrollView,
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: palette.body,
        appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
        body: content,
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark
        ? Color.alphaBlend(
            palette.textPrimary.withValues(alpha: 0.10),
            palette.surface,
          )
        : palette.surface;
    return Material(
      color: active ? activeBg : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(999),
        hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: active && isDark ? Border.all(color: palette.border) : null,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11.8,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? palette.textPrimary : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
