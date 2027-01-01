import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_close_button.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../auth/auth_provider.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/discount_code_field.dart';
import '../commerce/payment_service.dart';
import '../commerce/paywall_tier_picker.dart';
import '../commerce/vpn_notice_dialog.dart';
import '../library/library_service.dart';
import 'gift_card_widget.dart';

const String kPendingGiftOrderCodeKey = 'asb_pending_gift_order_code';
const String kPendingGiftOrderMetaKey = 'asb_pending_gift_order_meta';

class GiftCheckoutSheet extends ConsumerStatefulWidget {
  const GiftCheckoutSheet({
    super.key,
    required this.slug,
    required this.title,
    required this.price,
    this.specialPrice = 0,
    this.author = '',
    this.translator = '',
    this.cover = '',
    this.hasPaypal = false,
    this.paypalPrice,
    this.specialPaypalPrice,
    this.returnTo,
  });

  final String slug;
  final String title;
  final int price;
  final int specialPrice;
  final String author;
  final String translator;
  final String cover;
  final bool hasPaypal;
  final double? paypalPrice;
  final double? specialPaypalPrice;
  final String? returnTo;

  @override
  ConsumerState<GiftCheckoutSheet> createState() => _GiftCheckoutSheetState();
}

class _GiftCheckoutSheetState extends ConsumerState<GiftCheckoutSheet> {
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _messageController = TextEditingController();
  static const String _defaultThemeId = 'night';
  GiftEligibilityResult _eligibility = const GiftEligibilityResult();
  bool _specialTier = false;
  bool _euroLane = false;
  DiscountPreviewResult? _appliedDiscount;
  PaymentInitResult? _pendingOrder;
  String? _statusNote;
  bool _busy = false;
  String? _error;

  bool get _hasEurOption =>
      widget.hasPaypal && (widget.paypalPrice ?? 0) > 0;

  double? get _activeEurPrice {
    final base = widget.paypalPrice;
    if (base == null || base <= 0) return null;
    final spec = widget.specialPaypalPrice;
    if (_specialTier && spec != null && spec > base) return spec;
    return base;
  }

  int get _activeTomanPrice =>
      (_specialTier && widget.specialPrice > widget.price)
          ? widget.specialPrice
          : widget.price;

  @override
  void initState() {
    super.initState();
    final uid = ref.read(authProvider).user?.id;
    final knownRole = AsbRoleCache.knownGiftRole(uid, widget.slug);
    if (knownRole.isNotEmpty) {
      _eligibility = GiftEligibilityResult(role: knownRole);
    } else if (AsbRoleCache.isKnownAdmin(uid)) {
      _eligibility = const GiftEligibilityResult(role: 'admin');
    }
    unawaited(_refreshEligibility());
  }

  Future<void> _refreshEligibility() async {
    final uid = ref.read(authProvider).user?.id;
    if (_eligibility.role.isEmpty && uid != null && uid.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('asb_is_admin_v1_$uid') == true) {
          AsbRoleCache.setKnownAdmin(uid, true);
          if (mounted && _eligibility.role.isEmpty) {
            setState(() => _eligibility = const GiftEligibilityResult(role: 'admin'));
          }
        }
      } catch (_) {}
    }
    final next = await ref
        .read(paymentServiceProvider)
        .checkGiftEligibility(widget.slug);
    if (!next.verified) return;
    if (uid != null && uid.isNotEmpty) {
      AsbRoleCache.setKnownGiftRole(uid, widget.slug, next.role);
      AsbRoleCache.setKnownAdmin(uid, next.isAdmin);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('asb_is_admin_v1_$uid', next.isAdmin);
      } catch (_) {}
    }
    if (mounted && next.role != _eligibility.role) {
      setState(() => _eligibility = next);
    }
  }

  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientContactController.dispose();
    _senderNameController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  bool _validateContact(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    final emailOk = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(trimmed);
    final phoneOk = PersianUtils.normalizeIranPhone(trimmed) != null;
    return emailOk || phoneOk;
  }

  Future<void> _openIssuedGiftSheet(LibraryGiftItem item) async {
    ref.invalidate(librarySnapshotProvider);
    final rootNav = Navigator.of(context, rootNavigator: true);
    final hostContext = rootNav.context;
    Navigator.of(context).pop();
    if (hostContext.mounted) {
      unawaited(
        showAsbGiftCardPreviewSheet(
          hostContext,
          gift: item,
          fallbackCoverUrl: widget.cover,
          readOnly: false,
        ),
      );
    }
  }

  Future<void> _submitGift() async {
    final recName = _recipientNameController.text.trim();
    final recContact = _recipientContactController.text.trim();
    if (_eligibility.eligible) {
      if (recName.isEmpty) {
        setState(() => _error = 'لطفاً نام گیرنده را وارد کنید.');
        return;
      }
      if (!_validateContact(recContact)) {
        setState(
          () => _error =
              'لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.',
        );
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        final answer = await ref.read(paymentServiceProvider).issueInstantGift(
              slug: widget.slug,
              senderName: _senderNameController.text.trim(),
              recipientName: recName,
              recipientEmail: recContact,
              giftMessage: _messageController.text.trim(),
              cardTheme: _defaultThemeId,
            );
        if (!mounted) return;
        final status = answer['status'];
        if (status == 403) {
          unawaited(_refreshEligibility());
          setState(() {
            _busy = false;
            _error = 'اجازه‌ی صدور رایگان این کارت هدیه را ندارید.';
          });
          return;
        }
        if (status == 409 && answer['error'] == 'recipient_already_owns') {
          setState(() {
            _busy = false;
            _error = 'کاربر مورد نظرتان پیش‌تر این اثر را تهیه کرده‌است.';
          });
          return;
        }
        final cardMap = answer['card'] is Map<String, dynamic>
            ? answer['card'] as Map<String, dynamic>
            : answer;
        final giftCode =
            (cardMap['giftCode'] ?? answer['giftCode'] ?? '').toString().trim();
        if (answer['ok'] != true || giftCode.isEmpty) {
          setState(() {
            _busy = false;
            _error = (answer['message'] ?? 'خطا در برقراری ارتباط با سرور.')
                .toString();
          });
          return;
        }

        final giftItem = LibraryGiftItem(
          code: giftCode,
          status: (cardMap['giftStatus'] ?? 'pending').toString(),
          contentSlug: widget.slug,
          workTitle: (cardMap['workTitle'] ?? widget.title).toString(),
          workCreator: (cardMap['workCreator'] ?? widget.author).toString(),
          workTranslator:
              (cardMap['workTranslator'] ?? widget.translator).toString(),
          cover: (cardMap['cover'] ?? widget.cover).toString(),
          senderName:
              (cardMap['senderName'] ?? _senderNameController.text).toString(),
          recipientName: (cardMap['recipientName'] ?? recName).toString(),
          message:
              (cardMap['giftMessage'] ?? _messageController.text).toString(),
          cardTheme: GiftCardPalette.normalizeId(
            (cardMap['cardTheme'] ?? _defaultThemeId).toString(),
          ),
          recipientEmail: (cardMap['recipientEmail'] ?? '').toString(),
          recipientPhone: (cardMap['recipientPhone'] ?? '').toString(),
          recipientIsMember: cardMap['recipientIsMember'] is bool
              ? cardMap['recipientIsMember'] as bool
              : null,
          isSent: true,
          canEdit: cardMap['canEdit'] == true,
          canDelete: cardMap['canDelete'] == true,
        );
        await _openIssuedGiftSheet(giftItem);
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = 'خطا در برقراری ارتباط با سرور.';
          });
        }
      }
      return;
    }

    if (recName.isEmpty && recContact.isEmpty) {
      setState(() => _error = 'نام یا ایمیل/شماره‌ی گیرنده را وارد کنید.');
      return;
    }
    if (!_validateContact(recContact)) {
      setState(
        () => _error =
            'لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.',
      );
      return;
    }

    final usePaypal = _euroLane && _hasEurOption;
    final isFreeDiscount = _appliedDiscount?.isFree ?? false;
    if (!usePaypal && !isFreeDiscount) {
      final proceed = await showVpnOffBeforeGatewayDialog(context);
      if (!proceed || !mounted) return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _statusNote = null;
    });
    try {
      var type = usePaypal ? 'paypal' : 'bitpay';
      final tier = _specialTier ? 'special' : 'standard';
      var res = await ref.read(paymentServiceProvider).initPayment(
            slug: widget.slug,
            type: type,
            tier: tier,
            discountCode: _appliedDiscount?.code,
            returnTo: widget.returnTo ?? '/',
            isGift: true,
            senderName: _senderNameController.text.trim(),
            recipientName: recName,
            recipientEmail: recContact,
            giftMessage: _messageController.text.trim(),
            cardTheme: _defaultThemeId,
          );
      if (!usePaypal && res.shouldTriggerManualFallback) {
        type = 'telegram';
        res = await ref.read(paymentServiceProvider).initPayment(
              slug: widget.slug,
              type: 'telegram',
              tier: tier,
              discountCode: _appliedDiscount?.code,
              returnTo: widget.returnTo ?? '/',
              isGift: true,
              senderName: _senderNameController.text.trim(),
              recipientName: recName,
              recipientEmail: recContact,
              giftMessage: _messageController.text.trim(),
              cardTheme: _defaultThemeId,
            );
        _statusNote =
            'درگاه بانکی شتاب موقتاً در دسترس نیست؛ می‌توانید با کارت‌به‌کارت هدیه را پرداخت کنید.';
      }
      if (!mounted) return;
      if (res.error != null && res.error!.isNotEmpty) {
        setState(() {
          _busy = false;
          _error = res.error;
        });
        return;
      }

      if (res.completedInstant &&
          res.isGift &&
          (res.giftCode ?? '').trim().isNotEmpty) {
        final giftItem = LibraryGiftItem(
          code: res.giftCode!.trim(),
          status: 'pending',
          contentSlug: widget.slug,
          workTitle: (res.workTitle ?? '').isNotEmpty
              ? res.workTitle!
              : widget.title,
          workCreator: (res.workCreator ?? '').isNotEmpty
              ? res.workCreator!
              : widget.author,
          workTranslator: (res.workTranslator ?? '').isNotEmpty
              ? res.workTranslator!
              : widget.translator,
          cover: (res.workCover ?? '').isNotEmpty
              ? res.workCover!
              : widget.cover,
          senderName: (res.senderName ?? _senderNameController.text).trim(),
          recipientName: (res.recipientName ?? recName).trim(),
          message: (res.giftMessage ?? _messageController.text).trim(),
          cardTheme: GiftCardPalette.normalizeId(
            res.cardTheme ?? _defaultThemeId,
          ),
          recipientEmail: res.recipientEmail ?? '',
          recipientPhone: res.recipientPhone ?? '',
          recipientIsMember: res.recipientIsMember,
          isSent: true,
          canEdit: true,
          canDelete: true,
        );
        await _openIssuedGiftSheet(giftItem);
        return;
      }

      if ((res.trackingCode ?? '').isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(kPendingGiftOrderCodeKey, res.trackingCode!);
          await prefs.setString(
            kPendingGiftOrderMetaKey,
            jsonEncode({
              'slug': widget.slug,
              'title': widget.title,
              'author': widget.author,
              'translator': widget.translator,
              'cover': widget.cover,
              'senderName': _senderNameController.text.trim(),
              'recipientName': recName,
              'message': _messageController.text.trim(),
              'cardTheme': _defaultThemeId,
            }),
          );
        } catch (_) {}
      }

      setState(() {
        _busy = false;
        _pendingOrder = res;
      });

      if (type == 'bitpay' &&
          res.paymentUrl != null &&
          res.paymentUrl!.isNotEmpty) {
        final opened = await PaymentService.launchBitpayGateway(res.paymentUrl!);
        if (!opened && mounted) {
          setState(() {
            _statusNote =
                'مرورگر به صورت خودکار باز نشد؛ روی «باز کردن دوباره درگاه» بزنید.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'شروع خرید هدیه ناموفق بود.';
        });
      }
    }
  }

  Future<void> _verifyGiftOrder() async {
    final code = (_pendingOrder?.trackingCode ?? '').trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _statusNote = null;
    });
    try {
      final res = await ref.read(paymentServiceProvider).verifyPayment(code);
      if (!mounted) return;
      final giftCode = (res['giftCode'] ?? '').toString().trim();
      if (res['success'] == true && giftCode.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingGiftOrderCodeKey);
          await prefs.remove(kPendingGiftOrderMetaKey);
        } catch (_) {}
        if (!mounted) return;
        final giftItem = LibraryGiftItem(
          code: giftCode,
          status: (res['giftStatus'] ?? 'pending').toString(),
          contentSlug: (res['slug'] ?? widget.slug).toString(),
          workTitle: (res['workTitle'] ?? widget.title).toString(),
          workCreator: (res['workCreator'] ?? widget.author).toString(),
          workTranslator:
              (res['workTranslator'] ?? widget.translator).toString(),
          cover: (res['cover'] ?? widget.cover).toString(),
          senderName:
              (res['senderName'] ?? _senderNameController.text).toString(),
          recipientName:
              (res['recipientName'] ?? _recipientNameController.text)
                  .toString(),
          message: (res['giftMessage'] ?? _messageController.text).toString(),
          cardTheme: GiftCardPalette.normalizeId(
            (res['cardTheme'] ?? _defaultThemeId).toString(),
          ),
          recipientEmail: (res['recipientEmail'] ?? '').toString(),
          recipientPhone: (res['recipientPhone'] ?? '').toString(),
          recipientIsMember: res['recipientIsMember'] is bool
              ? res['recipientIsMember'] as bool
              : null,
          isSent: true,
          canEdit: true,
          canDelete: true,
        );
        await _openIssuedGiftSheet(giftItem);
        return;
      }

      final orderStatus = (res['orderStatus'] ?? '').toString();
      if (orderStatus == 'cancelled' ||
          orderStatus == 'failed' ||
          orderStatus == 'expired') {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingGiftOrderCodeKey);
          await prefs.remove(kPendingGiftOrderMetaKey);
        } catch (_) {}
        if (!mounted) return;
        setState(() {
          _busy = false;
          _pendingOrder = null;
          _error = 'این سفارش منقضی یا لغو شده‌است. لطفاً دوباره اقدام کنید.';
        });
        return;
      }

      setState(() {
        _busy = false;
        _statusNote = (res['error'] ??
                'پرداخت هنوز تأیید نشده‌است. به محض تأیید، کارت هدیه ساخته می‌شود.')
            .toString();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'بررسی وضعیت سفارش هدیه ناموفق بود.';
        });
      }
    }
  }

  String _submitButtonLabel() {
    if (_eligibility.eligible) {
      return _eligibility.isCreator
          ? 'صدور رایگان کارت هدیه'
          : 'صدور آنی کارت هدیه (مدیر)';
    }
    final disc = _appliedDiscount;
    if (disc != null) {
      if (disc.isFree) return 'ساخت رایگان کارت هدیه با کد تخفیف';
      final amtText =
          formatDiscountMoney(disc.finalAmount, isEuro: disc.isEuro);
      return 'پرداخت و ساخت کارت هدیه ($amtText)';
    }
    final baseLabel = (_euroLane && _hasEurOption && _activeEurPrice != null)
        ? formatEuroFa(_activeEurPrice!)
        : PersianUtils.formatToman(_activeTomanPrice);
    return 'پرداخت و ساخت کارت هدیه ($baseLabel)';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final hasTierPicker = !_eligibility.eligible &&
        _pendingOrder == null &&
        (widget.specialPrice > widget.price || _hasEurOption);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: isDesktopNative
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.border),
              )
            : const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          bottom: !isDesktopNative,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              isDesktopNative ? 18 : 14,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isDesktopNative) ...[
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.border,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 38),
                        child: Text(
                          'هدیه',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        end: 0,
                        child: AsbCloseButton(
                          color: palette.textSecondary,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (hasTierPicker) ...[
                    AsbPaywallTierPicker(
                      price: widget.price,
                      specialPrice: widget.specialPrice,
                      hasPaypal: widget.hasPaypal,
                      paypalPrice: widget.paypalPrice,
                      specialPaypalPrice: widget.specialPaypalPrice,
                      selectedSpecial: _specialTier,
                      selectedEuro: _euroLane,
                      onChanged: ({required special, required euro}) {
                        setState(() {
                          _specialTier = special;
                          _euroLane = euro;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  _GiftFieldLabel('نام گیرنده', palette: palette),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _recipientNameController,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    style: _giftInputStyle(palette),
                    decoration: _giftInputDecoration(palette),
                  ),
                  const SizedBox(height: 10),
                  _GiftFieldLabel(
                    'ایمیل یا شماره‌ی گیرنده (اختیاری)',
                    palette: palette,
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _recipientContactController,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    textDirection: TextDirection.ltr,
                    style: _giftInputStyle(palette),
                    decoration: _giftInputDecoration(palette),
                  ),
                  const SizedBox(height: 10),
                  _GiftFieldLabel(
                    'یادداشت برای گیرنده (اختیاری)',
                    palette: palette,
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _messageController,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    onChanged: (_) => setState(() {}),
                    minLines: 2,
                    maxLines: 2,
                    maxLength: GiftMessageWordLimit.maxChars,
                    inputFormatters: const [MaxWordsTextInputFormatter()],
                    style: _giftInputStyle(palette),
                    buildCounter: (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) =>
                        null,
                    decoration: _giftInputDecoration(
                      palette,
                      hintText: 'یادداشتی کوتاه برای گیرنده…',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Builder(
                    builder: (_) {
                      final left = math.max(
                        0,
                        GiftMessageWordLimit.maxChars -
                            _messageController.text.length,
                      );
                      final isFull = left == 0;
                      return Text(
                        '${PersianUtils.toPersianDigits(left)} نویسه باقی‌مانده',
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          fontWeight:
                              isFull ? FontWeight.w700 : FontWeight.w400,
                          color: isFull
                              ? AsbColors.danger
                              : palette.textSecondary.withValues(alpha: 0.72),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _GiftFieldLabel('نام شما (فرستنده)', palette: palette),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _senderNameController,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    style: _giftInputStyle(palette),
                    decoration: _giftInputDecoration(palette),
                  ),
                  if (!_eligibility.eligible && _pendingOrder == null) ...[
                    const SizedBox(height: 10),
                    AsbDiscountCodeField(
                      slug: widget.slug,
                      tier: _specialTier ? 'special' : 'standard',
                      lane: _euroLane ? 'eur' : 'rial',
                      isGift: true,
                      enabled: !_busy,
                      onChanged: (d) => setState(() => _appliedDiscount = d),
                    ),
                  ],
                  if (_pendingOrder != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_pendingOrder!.provider == 'paypal' ||
                              _euroLane) ...[
                            Text(
                              'کد پیگیری: ${_pendingOrder!.trackingCode ?? '—'}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  'ایمیل پی‌پال:',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: SelectableText(
                                      'ashoolius@yahoo.com',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Clipboard.setData(
                                    const ClipboardData(
                                      text: 'ashoolius@yahoo.com',
                                    ),
                                  ),
                                  child: const Text('کپی ایمیل'),
                                ),
                              ],
                            ),
                            Text(
                              'مبلغ: ${formatEuroFa(double.tryParse(_pendingOrder!.amountEur ?? '') ?? (_activeEurPrice ?? widget.paypalPrice ?? 0))}، کد پیگیری را در یادداشت (Note) بنویسید.',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          ] else if (_pendingOrder!.provider == 'telegram' ||
                              (_pendingOrder!.cardNumber ?? '').isNotEmpty)
                            AsbCardToCardDetailsBox(order: _pendingOrder!)
                          else ...[
                            Text(
                              'سفارش هدیه با کد ${_pendingOrder!.trackingCode ?? ''} ثبت شد. پس از پرداخت در درگاه، دکمه‌ی زیر را بزنید.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.7,
                                color: palette.textPrimary,
                              ),
                            ),
                            if ((_pendingOrder!.paymentUrl ?? '').isNotEmpty) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => PaymentService.launchBitpayGateway(
                                          _pendingOrder!.paymentUrl!,
                                        ),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 17,
                                ),
                                label: const Text('باز کردن دوباره درگاه'),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (_statusNote != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _statusNote!,
                      style: const TextStyle(
                        color: AsbColors.ochre,
                        fontSize: 12.5,
                        height: 1.6,
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(color: AsbColors.danger),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_pendingOrder != null) ...[
                    FilledButton(
                      onPressed: _busy ? null : _verifyGiftOrder,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('بررسی وضعیت پرداخت و ساخت کارت هدیه'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _pendingOrder = null;
                                _statusNote = null;
                                _error = null;
                              }),
                      child: const Text('بازگشت و تغییر روش'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: _busy ? null : _submitGift,
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_submitButtonLabel()),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GiftFieldLabel extends StatelessWidget {
  const _GiftFieldLabel(this.text, {required this.palette});

  final String text;
  final AsbPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: AsbFonts.ui,
        fontSize: 13.0,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
    );
  }
}

TextStyle _giftInputStyle(AsbPalette palette) => TextStyle(
      fontFamily: AsbFonts.ui,
      fontSize: 14.0,
      color: palette.textPrimary,
    );

InputDecoration _giftInputDecoration(
  AsbPalette palette, {
  String? hintText,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 10,
  ),
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      fontFamily: AsbFonts.ui,
      fontSize: 13.2,
      color: palette.textSecondary.withValues(alpha: 0.62),
    ),
    filled: true,
    fillColor: palette.surface,
    isDense: true,
    contentPadding: contentPadding,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: palette.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: palette.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AsbColors.ochre, width: 1.4),
    ),
  );
}
