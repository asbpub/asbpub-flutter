import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/theme/asb_theme.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_confirm_dialog.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_rounded_frame.dart';
import '../../../shared/widgets/asb_text_context_menu.dart';
import '../../../shared/widgets/asb_toast.dart';
import '../../gift/gift_card_widget.dart';
import '../library_service.dart';

class LibraryGiftsView extends ConsumerStatefulWidget {
  const LibraryGiftsView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;

  @override
  ConsumerState<LibraryGiftsView> createState() => _LibraryGiftsViewState();
}

class _LibraryGiftsViewState extends ConsumerState<LibraryGiftsView> {
  String _dir = 'sent';
  String _filter = 'all';
  bool _expandedMore = false;
  bool _dirInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dirInitialized) {
      _dirInitialized = true;
      _dir = (widget.snapshot.sentGifts.isNotEmpty ||
              widget.snapshot.receivedGifts.isEmpty)
          ? 'sent'
          : 'received';
    }
  }

  Future<void> _openRedeemDialog({String initialCode = ''}) async {
    final msg = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _RedeemGiftDialog(initialCode: initialCode),
    );
    if (msg != null && msg.isNotEmpty && mounted) {
      showAsbToast(context, msg);
    }
  }

  Future<void> _openEditGiftDialog(LibraryGiftItem gift) async {
    final msg = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _EditGiftDialog(gift: gift),
    );
    if (msg != null && msg.isNotEmpty && mounted) {
      showAsbToast(context, msg);
    }
  }

  Future<void> _confirmRevoke(LibraryGiftItem gift) async {
    final yes = await showAsbConfirmDialog(
      context,
      message: 'آیا از حذف این کارت هدیه مطمئن هستید؟',
    );
    if (yes != true) return;
    final res = await ref.read(libraryServiceProvider).revokeGift(gift.code);
    await ref.read(librarySnapshotProvider.notifier).refresh();
    if (mounted) {
      showAsbToast(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final waiting = widget.snapshot.waitingGifts;
    final sent = widget.snapshot.sentGifts;
    final received = widget.snapshot.receivedGifts;

    final outgoingCount = sent.length;
    final receivedCount = received.length;

    int countState(String s) => sent.where((g) => g.stateKey == s).length;
    final currentList = _dir == 'sent'
        ? sent
            .where((g) => _filter == 'all' || g.stateKey == _filter)
            .toList(growable: false)
        : received;

    const foldLimit = 5;
    final shownList =
        _expandedMore || _dir != 'sent'
            ? currentList
            : currentList.take(foldLimit).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Top Redeem Bar (`کد هدیه را وارد کنید` + `ثبت`)
        InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: () => _openRedeemDialog(),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'کد هدیه را وارد کنید',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: palette.textMuted,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AsbColors.ochre,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ثبت',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF100F0D),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Waiting Gifts Banner (`مشاهده‌ی کارت` + `دریافت`)
        for (final gift in waiting) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final wideBanner = constraints.maxWidth >= 520;
              final titleText = Text(
                '🎁 شما هدیه‌ای از طرف ${gift.senderName.isNotEmpty ? gift.senderName : 'یک دوست'} دارید',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              );
              final actions = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => showAsbGiftCardPreviewSheet(
                      context,
                      gift: gift,
                      fallbackCoverUrl:
                          widget.bookBySlug[gift.contentSlug]?.fullCoverUrl,
                      readOnly: true,
                      onRedeem: () => _openRedeemDialog(
                        initialCode: gift.code,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AsbColors.ochre,
                      side: const BorderSide(color: AsbColors.ochre),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text(
                      'مشاهده‌ی کارت',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () =>
                        _openRedeemDialog(initialCode: gift.code),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: const Color(0xFF100F0D),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text(
                      'دریافت',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              );

              return Container(
                padding: EdgeInsets.symmetric(
                  horizontal: wideBanner ? 16 : 14,
                  vertical: wideBanner ? 12 : 14,
                ),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AsbColors.ochre),
                ),
                child: wideBanner
                    ? Row(
                        children: [
                          Expanded(child: titleText),
                          const SizedBox(width: 12),
                          actions,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titleText,
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [actions],
                          ),
                        ],
                      ),
              );
            },
          ),
        ],

        // 3. Segmented Toggle (`فرستاده‌ها X` / `رسیده‌ها Y`)
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: palette.surfaceAlt,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [
              Expanded(
                child: _SegmentBtn(
                  label:
                      'فرستاده‌ها ${PersianUtils.toPersianDigits(outgoingCount)}',
                  selected: _dir == 'sent',
                  onTap: () => setState(() => _dir = 'sent'),
                ),
              ),
              Expanded(
                child: _SegmentBtn(
                  label:
                      'رسیده‌ها ${PersianUtils.toPersianDigits(receivedCount)}',
                  selected: _dir == 'received',
                  onTap: () => setState(() => _dir = 'received'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Filter Chips for Sent Gifts (wrapped cleanly so zero 390px clipping!)
        if (_dir == 'sent') ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in [
                ('all', 'همه', outgoingCount),
                ('redeemed', 'دریافت‌شده', countState('redeemed')),
                ('pending', 'در انتظار دریافت', countState('pending')),
                ('closed', 'لغوشده', countState('closed')),
              ])
                Material(
                  color: _filter == chip.$1
                      ? AsbColors.ochre.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () => setState(() {
                      _filter = chip.$1;
                      _expandedMore = false;
                    }),
                    borderRadius: BorderRadius.circular(999),
                    hoverColor: AsbColors.ochre.withValues(alpha: 0.09),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _filter == chip.$1
                              ? AsbColors.ochre
                              : palette.border,
                        ),
                      ),
                    child: Text(
                      '${chip.$2} ${PersianUtils.toPersianDigits(chip.$3)}',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: _filter == chip.$1
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: _filter == chip.$1
                            ? AsbColors.ochre
                            : palette.textSecondary,
                      ),
                    ),
                  ),
                ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        // 5. Gift Rows
        if (currentList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Text(
              _dir == 'sent'
                  ? 'هنوز هدیه‌ای نفرستاده‌اید.'
                  : 'هنوز هدیه‌ای دریافت نکرده‌اید.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                color: palette.textMuted,
              ),
            ),
          )
        else ...[
          for (var i = 0; i < shownList.length; i++) ...[
            if (i > 0) Divider(height: 1, color: palette.border),
            _GiftRowTile(
              gift: shownList[i],
              sent: _dir == 'sent',
              fallbackWork: widget.bookBySlug[shownList[i].contentSlug],
              onViewCard: () => showAsbGiftCardPreviewSheet(
                context,
                gift: shownList[i],
                fallbackCoverUrl:
                    widget.bookBySlug[shownList[i].contentSlug]?.fullCoverUrl,
                readOnly: !(_dir == 'sent' && shownList[i].stateKey == 'pending'),
              ),
              onEdit: () => _openEditGiftDialog(shownList[i]),
              onDelete: () => _confirmRevoke(shownList[i]),
              onOpenWork: () {
                final w = widget.bookBySlug[shownList[i].contentSlug];
                if (shownList[i].contentSlug.isNotEmpty) {
                  context.push('/work/${shownList[i].contentSlug}', extra: w);
                }
              },
            ),
          ],
          if (_dir == 'sent' && currentList.length > foldLimit) ...[
            const SizedBox(height: 10),
            Center(
              child: OutlinedButton(
                onPressed: () => setState(() => _expandedMore = !_expandedMore),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textPrimary,
                  side: BorderSide(color: palette.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  _expandedMore
                      ? 'بستن'
                      : 'نمایش بیش‌تر (${PersianUtils.toPersianDigits(currentList.length - foldLimit)})',
                  style: const TextStyle(fontFamily: AsbFonts.ui, fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _SegmentBtn extends StatelessWidget {
  const _SegmentBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? palette.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? palette.textPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _GiftRowTile extends StatelessWidget {
  const _GiftRowTile({
    required this.gift,
    required this.sent,
    required this.fallbackWork,
    required this.onViewCard,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenWork,
  });

  final LibraryGiftItem gift;
  final bool sent;
  final WorkSummary? fallbackWork;
  final VoidCallback onViewCard;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onOpenWork;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final state = gift.stateKey;
    final statusLabel = switch (state) {
      'unpaid' => 'در انتظار تأیید پرداخت',
      'redeemed' => 'دریافت‌شده',
      'closed' => gift.status == 'revoked' ? 'لغوشده' : 'منقضی‌شده',
      _ => 'در انتظار دریافت',
    };
    final date = PersianUtils.formatJalaliIso(gift.createdAt);
    final who = sent
        ? 'به ${gift.recipientName.isNotEmpty ? gift.recipientName : 'گیرنده'}'
        : 'از طرف ${gift.senderName.isNotEmpty ? gift.senderName : 'یک دوست'}';
    final cover = gift.cover.isNotEmpty
        ? AppConfig.resolveSiteUrl(gift.cover)
        : (fallbackWork?.fullCoverUrl ?? '');
    final showCode = sent && (state == 'pending' || state == 'unpaid');
    final copyTarget = state == 'unpaid' ? gift.orderCode : gift.code;
    // Matches `42-library-gifts.js:166`: show `مشاهده‌ی کارت` on received gifts
    // AND on redeemed/pending gifts!
    final showViewCard = gift.code.isNotEmpty && (!sent || state == 'redeemed' || state == 'pending');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: sent && state == 'pending' ? onViewCard : onOpenWork,
            borderRadius: BorderRadius.circular(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AsbRoundedFrame(
                  width: 44,
                  height: 59,
                  radius: 5,
                  backgroundColor: palette.surfaceAlt,
                  border: Border.all(color: palette.border),
                  child: cover.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: cover,
                          fit: BoxFit.cover,
                        )
                      : Center(
                          child: AsbSvgIcon(
                            AsbIcons.libTileGifts,
                            size: 18,
                            color: palette.textMuted,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gift.workTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$who${date.isNotEmpty ? ' · $date' : ''}',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      if (showCode && copyTarget.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: copyTarget));
                            showAsbToast(context, 'کد کپی شد.');
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  copyTarget,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                AsbSvgIcon(
                                  AsbIcons.copy,
                                  size: 12,
                                  color: palette.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: state == 'redeemed'
                              ? palette.badgeFreeBg
                              : state == 'closed'
                                  ? palette.surfaceAlt
                                  : AsbColors.ochre.withValues(alpha: 0.12),
                          border: Border.all(
                            color: state == 'redeemed'
                                ? palette.badgeFree.withValues(alpha: 0.5)
                                : state == 'closed'
                                    ? palette.border
                                    : AsbColors.ochre.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: state == 'redeemed'
                                ? palette.badgeFree
                                : state == 'closed'
                                    ? palette.textMuted
                                    : AsbColors.ochre,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showViewCard || (sent && (gift.canEdit || gift.canDelete))) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.start,
              children: [
                if (showViewCard)
                  OutlinedButton.icon(
                    onPressed: onViewCard,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.textSecondary,
                      side: BorderSide(color: palette.border),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: AsbSvgIcon(
                      AsbIcons.giftCardOutline,
                      size: 14,
                      color: palette.textSecondary,
                    ),
                    label: const Text(
                      'مشاهده‌ی کارت',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (sent && gift.canEdit)
                  IconButton(
                    onPressed: onEdit,
                    icon: AsbSvgIcon(
                      AsbIcons.pencil,
                      size: 16,
                      color: palette.textSecondary,
                    ),
                    tooltip: 'ویرایش',
                  ),
                if (sent && gift.canDelete)
                  IconButton(
                    onPressed: onDelete,
                    icon: const AsbSvgIcon(
                      AsbIcons.privacyTrash,
                      size: 16,
                      color: AsbColors.danger,
                    ),
                    tooltip: 'حذف',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RedeemGiftDialog extends ConsumerStatefulWidget {
  const _RedeemGiftDialog({required this.initialCode});

  final String initialCode;

  @override
  ConsumerState<_RedeemGiftDialog> createState() => _RedeemGiftDialogState();
}

class _RedeemGiftDialogState extends ConsumerState<_RedeemGiftDialog> {
  late final TextEditingController _codeCtrl;
  String? _errMsg;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.initialCode);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 468),
          child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.border),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        title: const Text(
          'دریافت هدیه',
          style: TextStyle(fontFamily: AsbFonts.display, fontSize: 19),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'کد هدیه‌تان را بنویسید تا این اثر در کتاب‌خانه‌تان قرار بگیرد.',
              style: TextStyle(fontFamily: AsbFonts.primary, height: 1.7),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeCtrl,
              contextMenuBuilder: buildAsbTextContextMenu,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'GIFT-XXXX-XXXX',
                border: OutlineInputBorder(),
              ),
            ),
            if (_errMsg != null) ...[
              const SizedBox(height: 8),
              Text(
                _errMsg!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  color: AsbColors.danger,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('بستن'),
          ),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    final code = _codeCtrl.text.trim().toUpperCase();
                    if (code.isEmpty) {
                      setState(() => _errMsg = 'لطفاً کد هدیه را وارد کنید.');
                      return;
                    }
                    setState(() {
                      _busy = true;
                      _errMsg = null;
                    });
                    final res = await ref
                        .read(libraryServiceProvider)
                        .redeemGiftCode(code);
                    if (!mounted) return;
                    if (res.ok) {
                      ref.invalidate(ownedAccessTypesProvider);
                      ref.invalidate(ownedSlugsProvider);
                      ref.invalidate(continueReadingProvider);
                      await ref
                          .read(librarySnapshotProvider.notifier)
                          .refresh();
                      if (context.mounted) {
                        Navigator.of(context).pop(res.message);
                      }
                    } else {
                      setState(() {
                        _busy = false;
                        _errMsg = res.message;
                      });
                    }
                  },
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: const Color(0xFF100F0D),
            ),
            child: Text(_busy ? 'در حال دریافت…' : 'ثبت کد هدیه'),
          ),
        ],
          ),
        ),
      ),
    );
  }
}

class _EditGiftDialog extends ConsumerStatefulWidget {
  const _EditGiftDialog({required this.gift});

  final LibraryGiftItem gift;

  @override
  ConsumerState<_EditGiftDialog> createState() => _EditGiftDialogState();
}

class _EditGiftDialogState extends ConsumerState<_EditGiftDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _msgCtrl;
  late String _theme;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.gift.recipientName);
    _msgCtrl = TextEditingController(text: widget.gift.message);
    _theme = GiftCardPalette.normalizeId(widget.gift.cardTheme);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 488),
          child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.border),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        title: const Text(
          'ویرایش کارت هدیه',
          style: TextStyle(fontFamily: AsbFonts.display, fontSize: 19),
        ),
        content: AsbRoundedScrollbarScope(
          radius: 18,
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                maxLength: 60,
                buildCounter: (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) =>
                    Text(
                  '${PersianUtils.toPersianDigits(currentLength)} از ${PersianUtils.toPersianDigits(maxLength ?? 60)}',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.5,
                    color: palette.textSecondary.withValues(alpha: 0.72),
                  ),
                ),
                decoration: const InputDecoration(
                  labelText: 'نام گیرنده',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _msgCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                maxLines: 3,
                maxLength: GiftMessageWordLimit.maxChars,
                inputFormatters: const [MaxWordsTextInputFormatter()],
                onChanged: (_) => setState(() {}),
                buildCounter: (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) {
                  final left = math.max(
                    0,
                    GiftMessageWordLimit.maxChars - _msgCtrl.text.length,
                  );
                  final isFull = left == 0;
                  return Text(
                    '${PersianUtils.toPersianDigits(left)} نویسه باقی‌مانده',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      fontWeight: isFull ? FontWeight.w700 : FontWeight.w400,
                      color: isFull
                          ? AsbColors.danger
                          : palette.textSecondary.withValues(alpha: 0.72),
                    ),
                  );
                },
                decoration: const InputDecoration(
                  labelText: 'یادداشت برای گیرنده (اختیاری)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              AsbGiftThemeSwatches(
                selectedId: _theme,
                onSelected: (id) => setState(() => _theme = id),
              ),
            ],
          ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    if (_nameCtrl.text.trim().isEmpty) return;
                    setState(() => _saving = true);
                    final res =
                        await ref.read(libraryServiceProvider).updateGift(
                              code: widget.gift.code,
                              recipientName: _nameCtrl.text,
                              message: _msgCtrl.text,
                              cardTheme: _theme,
                            );
                    if (!mounted) return;
                    await ref.read(librarySnapshotProvider.notifier).refresh();
                    if (context.mounted) {
                      Navigator.of(context).pop(res.message);
                    }
                  },
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: const Color(0xFF100F0D),
            ),
            child: Text(_saving ? 'در حال ذخیره…' : 'ذخیره'),
          ),
        ],
          ),
        ),
      ),
    );
  }
}
