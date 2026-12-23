import 'dart:io';

import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../commerce/payment_service.dart';
import '../library/library_service.dart';
import 'gift_card_widget.dart';

/// Normalizes a raw gift code into `GIFT-XXXX-XXXX`.
String normalizeGiftCode(String raw) {
  final cleaned = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final body = cleaned.startsWith('GIFT') ? cleaned.substring(4) : cleaned;
  if (body.length < 8) return raw.trim().toUpperCase();
  return 'GIFT-${body.substring(0, 4)}-${body.substring(4, 8)}';
}

class GiftRedeemScreen extends ConsumerStatefulWidget {
  const GiftRedeemScreen({super.key, this.initialCode});

  final String? initialCode;

  @override
  ConsumerState<GiftRedeemScreen> createState() => _GiftRedeemScreenState();
}

class _GiftRedeemScreenState extends ConsumerState<GiftRedeemScreen> {
  final _codeController = TextEditingController();
  GiftLookupResult? _lookup;
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _codeController.text = normalizeGiftCode(widget.initialCode!);
      Future.microtask(_lookupCode);
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _lookupCode() async {
    final code = normalizeGiftCode(_codeController.text);
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final result = await ref.read(paymentServiceProvider).lookupGift(code);
      if (mounted) {
        setState(() {
          _busy = false;
          _lookup = result.valid ? result : null;
          if (!result.valid) {
            _isError = true;
            _statusMessage = result.error ?? 'کد هدیه معتبر نیست.';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _isError = true;
          _statusMessage = 'بررسی کد هدیه ناموفق بود.';
        });
      }
    }
  }

  Future<void> _redeem() async {
    final code = normalizeGiftCode(_codeController.text);
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final res = await ref.read(paymentServiceProvider).redeemGift(code);
      if (res['ok'] == true) {
        ref.invalidate(ownedAccessTypesProvider);
        ref.invalidate(ownedSlugsProvider);
        ref.invalidate(librarySnapshotProvider);
        ref.invalidate(continueReadingProvider);
        final slug = res['slug']?.toString() ?? _lookup?.slug ?? '';
        if (mounted) {
          setState(() {
            _busy = false;
            _statusMessage = 'هدیه با موفقیت به کتاب‌خانه‌ی شما اضافه شد!';
          });
          if (slug.isNotEmpty) {
            context.push('/work/$slug');
          }
        }
      } else {
        if (mounted) {
          setState(() {
            _busy = false;
            _isError = true;
            _statusMessage =
                (res['error'] ?? 'ثبت کد هدیه ناموفق بود.').toString();
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _isError = true;
          _statusMessage = 'برای دریافت هدیه ابتدا وارد حساب کاربری شوید.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              asbCenteredHorizontalPadding(
                MediaQuery.sizeOf(context).width,
                maxWidth: 720,
                minPadding: 20,
              ),
              asbPageTopPadding(context, mobile: 20, desktop: 40),
              asbCenteredHorizontalPadding(
                MediaQuery.sizeOf(context).width,
                maxWidth: 720,
                minPadding: 20,
              ),
              AsbSpacing.screenBottomClearance,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'دریافت هدیه',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    color: context.asb.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Container(height: 2, color: AsbColors.ochre),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    labelText: 'کد هدیه',
                    hintText: 'GIFT-XXXX-XXXX',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _lookupCode,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('بررسی کد هدیه'),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _statusMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _isError
                          ? AsbColors.danger
                          : const Color(0xFF2E7D32),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (_lookup != null) ...[
                  const SizedBox(height: 20),
                  AsbGiftCard(
                    bookTitle: _lookup!.title,
                    author: _lookup!.author,
                    translator: _lookup!.translator,
                    coverUrl: _lookup!.cover,
                    recipientName: _lookup!.recipientName,
                    senderName: _lookup!.senderName,
                    message: _lookup!.message,
                    giftCode: _lookup!.code,
                    themeId: _lookup!.cardTheme,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : _redeem,
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('افزودن به کتاب‌خانه'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () async {
                          final lookup = _lookup;
                          if (lookup == null) return;
                          final png = await GiftCardRenderer.renderPng(
                            bookTitle: lookup.title,
                            author: lookup.author,
                            translator: lookup.translator,
                            coverUrl: lookup.cover,
                            recipientName: lookup.recipientName,
                            senderName: lookup.senderName,
                            message: lookup.message,
                            giftCode: lookup.code,
                            themeId: lookup.cardTheme,
                          );
                          if (png == null || png.isEmpty) return;
                          final dir = await getTemporaryDirectory();
                          final file = File(
                            '${dir.path}/${giftDownloadFilename(slug: lookup.slug, code: lookup.code)}',
                          );
                          await file.writeAsBytes(png, flush: true);
                          await SharePlus.instance.share(
                            ShareParams(
                              files: [XFile(file.path, mimeType: 'image/png')],
                              text: buildGiftShareCaption(
                                code: lookup.code,
                                recipientName: lookup.recipientName,
                                senderName: lookup.senderName,
                              ),
                              title: 'نشر اسب',
                            ),
                          );
                        },
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('کارت'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
