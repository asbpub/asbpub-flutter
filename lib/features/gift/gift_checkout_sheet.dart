import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../commerce/payment_service.dart';
import 'gift_card_widget.dart';

class GiftCheckoutSheet extends ConsumerStatefulWidget {
  const GiftCheckoutSheet({
    super.key,
    required this.slug,
    required this.title,
    required this.price,
    this.author = '',
    this.translator = '',
  });

  final String slug;
  final String title;
  final int price;
  final String author;
  final String translator;

  @override
  ConsumerState<GiftCheckoutSheet> createState() => _GiftCheckoutSheetState();
}

class _GiftCheckoutSheetState extends ConsumerState<GiftCheckoutSheet> {
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _messageController = TextEditingController();
  String _themeId = 'cream';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _recipientNameController.dispose();
    _recipientContactController.dispose();
    _senderNameController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submitGift() async {
    if (_recipientNameController.text.trim().isEmpty &&
        _recipientContactController.text.trim().isEmpty) {
      setState(() => _error = 'نام یا ایمیل/شماره‌ی گیرنده را وارد کنید.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(paymentServiceProvider).initPayment(
            slug: widget.slug,
            type: 'bitpay',
            isGift: true,
            senderName: _senderNameController.text.trim(),
            recipientName: _recipientNameController.text.trim(),
            recipientEmail: _recipientContactController.text.trim(),
            giftMessage: _messageController.text.trim(),
            cardTheme: _themeId,
          );
      if (res.error != null && res.error!.isNotEmpty) {
        setState(() {
          _busy = false;
          _error = res.error;
        });
        return;
      }
      if (res.paymentUrl != null && res.paymentUrl!.isNotEmpty) {
        final uri = Uri.tryParse(res.paymentUrl!);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      setState(() {
        _busy = false;
        _error = 'شروع خرید هدیه ناموفق بود.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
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
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 14),
            AsbGiftCard(
              bookTitle: widget.title,
              author: widget.author,
              translator: widget.translator,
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
              decoration: const InputDecoration(
                labelText: 'پیام شخصی روی کارت هدیه',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: AsbColors.danger)),
            ],
            const SizedBox(height: 16),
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
                      'پرداخت و ساخت کارت هدیه (${PersianUtils.formatToman(widget.price)})',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
