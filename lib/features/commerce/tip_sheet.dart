import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'payment_service.dart';

const _tipPresets = [20000, 50000, 100000, 200000];

class TipSheet extends ConsumerStatefulWidget {
  const TipSheet({
    super.key,
    required this.slug,
    required this.creatorName,
    this.initialAmount,
  });

  final String slug;
  final String creatorName;
  final int? initialAmount;

  @override
  ConsumerState<TipSheet> createState() => _TipSheetState();
}

class _TipSheetState extends ConsumerState<TipSheet> {
  late int _selectedAmount;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialAmount;
    _selectedAmount = (initial != null && initial >= 20000) ? initial : 50000;
  }

  Future<void> _submitTip() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(paymentServiceProvider).initTip(
            slug: widget.slug,
            amount: _selectedAmount,
          );
      final url = (res['paymentUrl'] ?? res['payment_url'] ?? res['url'])?.toString();
      if (url != null && url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
        if (mounted) Navigator.of(context).pop();
      } else {
        setState(() {
          _busy = false;
          _error = 'درگاه حمایت در حال حاضر در دسترس نیست.';
        });
      }
    } catch (_) {
      setState(() {
        _busy = false;
        _error = 'شروع پرداخت حمایتی ناموفق بود.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
          const SizedBox(height: 14),
          Text(
            'حمایت از ${widget.creatorName}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontFamily: AsbFonts.reading,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'این اثر رایگان است. در صورت تمایل می‌توانید از پدیدآورنده و نشر اسب حمایت کنید.',
            style: TextStyle(color: palette.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amount in {
                ..._tipPresets,
                if (_selectedAmount >= 20000) _selectedAmount,
              }.toList()
                ..sort())
                ChoiceChip(
                  label: Text(PersianUtils.formatToman(amount)),
                  selected: _selectedAmount == amount,
                  selectedColor: AsbColors.ochre.withValues(alpha: 0.2),
                  onSelected: (_) => setState(() => _selectedAmount = amount),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AsbColors.danger)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _submitTip,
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
                    'پرداخت حمایتی (${PersianUtils.formatToman(_selectedAmount)})',
                  ),
          ),
        ],
      ),
    );
  }
}
