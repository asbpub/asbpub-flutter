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

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);
    final inbox = ref.watch(notificationsInboxProvider);
    final wide = isWideShellWidth(MediaQuery.sizeOf(context).width);
    final horizontalPad = asbCenteredHorizontalPadding(
      MediaQuery.sizeOf(context).width,
      maxWidth: 780,
      minPadding: wide ? 24 : 16,
    );
    final topPad = asbPageTopPadding(context, mobile: 16, desktop: 24);
    final items = _applyFilterAndSort(inbox.items);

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
      content = RefreshIndicator(
        color: AsbColors.ochre,
        onRefresh: () =>
            ref.read(notificationsInboxProvider.notifier).refresh(force: true),
        child: RawScrollbar(
          controller: _scrollController,
          thumbVisibility: wide,
          scrollbarOrientation: ScrollbarOrientation.right,
          thickness: 6,
          radius: const Radius.circular(999),
          thumbColor: AsbColors.ochre.withValues(alpha: 0.45),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  topPad,
                  horizontalPad,
                  14,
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
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color:
                                        AsbColors.ochre.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  alignment: Alignment.center,
                                  child: const AsbSvgIcon(
                                    AsbIcons.accountBell,
                                    size: 20,
                                    color: AsbColors.ochre,
                                  ),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _NotifFilter.values.map((f) {
                              final active = _filter == f;
                              return InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(() => _filter = f),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? AsbColors.ochre
                                            .withValues(alpha: 0.14)
                                        : palette.surface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: active
                                          ? AsbColors.ochre
                                          : palette.border,
                                    ),
                                  ),
                                  child: Text(
                                    f.label,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w600,
                                      color: active
                                          ? AsbColors.ochre
                                          : palette.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _SortChip(
                                  label: 'جدیدترین',
                                  active: !_oldestFirst,
                                  onTap: () =>
                                      setState(() => _oldestFirst = false),
                                ),
                                _SortChip(
                                  label: 'قدیمی‌ترین',
                                  active: _oldestFirst,
                                  onTap: () =>
                                      setState(() => _oldestFirst = true),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 48,
                    ),
                    child: Text(
                      inbox.items.isEmpty
                          ? kAsbEmptyNotificationsText
                          : 'در این دسته اعلانی نیست.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.8,
                        color: palette.textSecondary,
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
                        onTap: () =>
                            unawaited(asbOpenNotificationItem(ctx, ref, item)),
                        onCopyCode: () => _copyCode(item),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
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
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? palette.body : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 11.8,
            fontWeight: FontWeight.w600,
            color: active ? AsbColors.ochre : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}
