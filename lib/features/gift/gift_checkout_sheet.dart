import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../commerce/checkout_sheet.dart';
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
    this.author = '',
    this.translator = '',
    this.cover = '',
    this.hasPaypal = false,
    this.paypalPrice,
    this.returnTo,
  });

  final String slug;
  final String title;
  final int price;
  final String author;
  final String translator;
  final String cover;
  final bool hasPaypal;
  final double? paypalPrice;
  final String? returnTo;

  @override
  ConsumerState<GiftCheckoutSheet> createState() => _GiftCheckoutSheetState();
}

class _GiftCheckoutSheetState extends ConsumerState<GiftCheckoutSheet> {
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _messageController = TextEditingController();
  String _themeId = 'night';
  GiftEligibilityResult _eligibility = const GiftEligibilityResult();
  bool _euroLane = false;
  PaymentInitResult? _pendingOrder;
  String? _statusNote;
  bool _busy = false;
  String? _error;

  bool get _hasEurOption =>
      widget.hasPaypal && (widget.paypalPrice ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshEligibility());
  }

  Future<void> _refreshEligibility() async {
    final next = await ref
        .read(paymentServiceProvider)
        .checkGiftEligibility(widget.slug);
    if (mounted) {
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
              cardTheme: _themeId,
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
          message: (cardMap['giftMessage'] ?? _messageController.text).toString(),
          cardTheme: (cardMap['cardTheme'] ?? _themeId).toString(),
          isSent: true,
          canEdit: cardMap['canEdit'] == true,
          canDelete: cardMap['canDelete'] == true,
        );
        ref.invalidate(librarySnapshotProvider);
        final rootNav = Navigator.of(context, rootNavigator: true);
        final hostContext = rootNav.context;
        Navigator.of(context).pop();
        if (hostContext.mounted) {
          unawaited(
            showAsbGiftCardPreviewSheet(
              hostContext,
              gift: giftItem,
              fallbackCoverUrl: widget.cover,
            ),
          );
        }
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
    if (!usePaypal) {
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
      var res = await ref.read(paymentServiceProvider).initPayment(
            slug: widget.slug,
            type: type,
            returnTo: widget.returnTo ?? '/',
            isGift: true,
            senderName: _senderNameController.text.trim(),
            recipientName: recName,
            recipientEmail: recContact,
            giftMessage: _messageController.text.trim(),
            cardTheme: _themeId,
          );
      if (!usePaypal && res.isManualFallback) {
        type = 'telegram';
        res = await ref.read(paymentServiceProvider).initPayment(
              slug: widget.slug,
              type: 'telegram',
              returnTo: widget.returnTo ?? '/',
              isGift: true,
              senderName: _senderNameController.text.trim(),
              recipientName: recName,
              recipientEmail: recContact,
              giftMessage: _messageController.text.trim(),
              cardTheme: _themeId,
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
              'cardTheme': _themeId,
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
        final uri = PaymentService.resolveBitpayLaunchUri(res.paymentUrl!);
        if (uri != null &&
            uri.host != 't.me' &&
            !uri.host.endsWith('.t.me')) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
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
          workTranslator: widget.translator,
          cover: widget.cover,
          senderName:
              (res['senderName'] ?? _senderNameController.text).toString(),
          recipientName:
              (res['recipientName'] ?? _recipientNameController.text)
                  .toString(),
          message: (res['giftMessage'] ?? _messageController.text).toString(),
          cardTheme: _themeId,
          isSent: true,
          canEdit: true,
          canDelete: true,
        );
        ref.invalidate(librarySnapshotProvider);
        final rootNav = Navigator.of(context, rootNavigator: true);
        final hostContext = rootNav.context;
        Navigator.of(context).pop();
        if (hostContext.mounted) {
          unawaited(
            showAsbGiftCardPreviewSheet(
              hostContext,
              gift: giftItem,
              fallbackCoverUrl: widget.cover,
            ),
          );
        }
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
                'پرداخت هنوز تأیید نشده‌است. به‌محض تأیید، کارت هدیه ساخته می‌شود.')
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

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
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
                  const SizedBox(height: 12),
                  Text(
                    'هدیه دادن «${widget.title}»',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
            const SizedBox(height: 14),
            AsbGiftCard(
              bookTitle: widget.title,
              author: widget.author,
              translator: widget.translator,
              coverUrl: widget.cover,
              recipientName: _recipientNameController.text,
              senderName: _senderNameController.text,
              message: _messageController.text,
              themeId: _themeId,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final p in GiftCardPalette.all)
                  ChoiceChip(
                    label: Text(p.label),
                    selected: _themeId == p.id,
                    onSelected: (_) => setState(() => _themeId = p.id),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _recipientNameController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'نام گیرنده',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _recipientContactController,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'ایمیل یا شماره‌ی موبایل گیرنده (اختیاری)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _senderNameController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'نام شما (فرستنده)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _messageController,
              onChanged: (_) => setState(() {}),
              maxLines: 3,
              maxLength: GiftMessageWordLimit.maxChars,
              inputFormatters: const [MaxWordsTextInputFormatter()],
              buildCounter: (
                context, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) {
                final used = GiftMessageWordLimit.countWords(
                  _messageController.text,
                );
                final isFull = used >= GiftMessageWordLimit.maxWords;
                return Text(
                  '${PersianUtils.toPersianDigits(used)} از ۱۷ واژه',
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
                labelText: 'پیام شخصی روی کارت هدیه',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (!_eligibility.eligible && _hasEurOption && _pendingOrder == null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(
                      'داخل ایران (${PersianUtils.formatToman(widget.price)})',
                    ),
                    selected: !_euroLane,
                    onSelected: (_) => setState(() => _euroLane = false),
                  ),
                  ChoiceChip(
                    label: Text(
                      'خارج از ایران (${formatEuroFa(widget.paypalPrice!)})',
                    ),
                    selected: _euroLane,
                    onSelected: (_) => setState(() => _euroLane = true),
                  ),
                ],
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
                    if (_pendingOrder!.provider == 'paypal' || _euroLane) ...[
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
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Clipboard.setData(
                              const ClipboardData(text: 'ashoolius@yahoo.com'),
                            ),
                            child: const Text('کپی ایمیل'),
                          ),
                        ],
                      ),
                      Text(
                        'مبلغ: ${formatEuroFa(double.tryParse(_pendingOrder!.amountEur ?? '') ?? (widget.paypalPrice ?? 0))} — کد پیگیری را در یادداشت (Note) بنویسید.',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ] else if (_pendingOrder!.provider == 'telegram' ||
                        (_pendingOrder!.cardNumber ?? '').isNotEmpty)
                      AsbCardToCardDetailsBox(order: _pendingOrder!)
                    else
                      Text(
                        'سفارش هدیه با کد ${_pendingOrder!.trackingCode ?? ''} ثبت شد. پس از پرداخت در درگاه، دکمه‌ی زیر را بزنید.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.7,
                          color: palette.textPrimary,
                        ),
                      ),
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
              Text(_error!, style: const TextStyle(color: AsbColors.danger)),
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
                    : Text(
                        _eligibility.eligible
                            ? (_eligibility.isCreator
                                ? 'صدور رایگان کارت هدیه'
                                : 'صدور آنی کارت هدیه (مدیر)')
                            : 'پرداخت و ساخت کارت هدیه (${_euroLane && _hasEurOption ? formatEuroFa(widget.paypalPrice!) : PersianUtils.formatToman(widget.price)})',
                      ),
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
