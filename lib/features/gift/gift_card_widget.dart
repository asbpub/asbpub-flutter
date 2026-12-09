import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/asb_tokens.dart';
import '../library/library_service.dart';

class GiftCardPalette {
  const GiftCardPalette({
    required this.id,
    required this.label,
    required this.background,
    required this.foreground,
    required this.accent,
    required this.border,
  });

  final String id;
  final String label;
  final Color background;
  final Color foreground;
  final Color accent;
  final Color border;

  static const cream = GiftCardPalette(
    id: 'cream',
    label: 'کاهی',
    background: Color(0xFFFBF8F0),
    foreground: Color(0xFF1A1A1A),
    accent: Color(0xFFD49A00),
    border: Color(0xFFDCD3BC),
  );

  static const ochre = GiftCardPalette(
    id: 'ochre',
    label: 'اخرایی',
    background: Color(0xFFD49A00),
    foreground: Color(0xFF1A1A1A),
    accent: Color(0xFF1A1A1A),
    border: Color(0xFFB8860B),
  );

  static const ink = GiftCardPalette(
    id: 'ink',
    label: 'سیاه',
    background: Color(0xFF181818),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFF0C24A),
    border: Color(0xFF333333),
  );

  static const forest = GiftCardPalette(
    id: 'forest',
    label: 'زمردی',
    background: Color(0xFF1B3B2F),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFF0C24A),
    border: Color(0xFF2D5947),
  );

  static const blue = GiftCardPalette(
    id: 'blue',
    label: 'آبی',
    background: Color(0xFF162436),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFF0C24A),
    border: Color(0xFF2A425E),
  );

  static const red = GiftCardPalette(
    id: 'red',
    label: 'سرخ',
    background: Color(0xFF3E1418),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFF0C24A),
    border: Color(0xFF66242B),
  );

  static const all = [cream, ochre, ink, forest, blue, red];

  static GiftCardPalette byId(String id) {
    final normalized = switch (id.trim().toLowerCase()) {
      'night' => 'ink',
      'paper' => 'cream',
      final other => other,
    };
    for (final p in all) {
      if (p.id == normalized) return p;
    }
    return cream;
  }
}

/// Native Asb Publishing gift card that renders crisply to PNG via [RepaintBoundary].
class AsbGiftCard extends StatelessWidget {
  const AsbGiftCard({
    super.key,
    required this.bookTitle,
    this.author = '',
    this.translator = '',
    this.recipientName = '',
    this.senderName = '',
    this.message = '',
    this.giftCode = '',
    this.themeId = 'cream',
  });

  final String bookTitle;
  final String author;
  final String translator;
  final String recipientName;
  final String senderName;
  final String message;
  final String giftCode;
  final String themeId;

  @override
  Widget build(BuildContext context) {
    final p = GiftCardPalette.byId(themeId);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/images/favicon.svg',
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(p.accent, BlendMode.srcIn),
              ),
              const SizedBox(width: 8),
              Text(
                'هدیه‌ی نشر اسب',
                style: TextStyle(
                  fontFamily: AsbFonts.brand,
                  fontSize: 16,
                  color: p.accent,
                ),
              ),
              const Spacer(),
              if (recipientName.trim().isNotEmpty)
                Text(
                  'برای ${recipientName.trim()}',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: p.foreground.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            bookTitle,
            style: TextStyle(
              fontFamily: AsbFonts.reading,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: p.foreground,
            ),
          ),
          if (author.isNotEmpty || translator.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (author.isNotEmpty) author,
                if (translator.isNotEmpty) 'ترجمه‌ی $translator',
              ].join(' · '),
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12.5,
                color: p.foreground.withValues(alpha: 0.78),
              ),
            ),
          ],
          if (message.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.foreground.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                message.trim(),
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 13.5,
                  height: 1.7,
                  color: p.foreground,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (senderName.trim().isNotEmpty)
                Expanded(
                  child: Text(
                    'از طرف ${senderName.trim()}',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: p.foreground.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              if (giftCode.trim().isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.accent.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    giftCode.trim(),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: p.foreground,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Captures a [RepaintBoundary] keyed widget to a PNG file and opens native share.
Future<void> shareBoundaryAsPng({
  required GlobalKey boundaryKey,
  required String filename,
  String? shareText,
}) async {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) return;
  final image = await renderObject.toImage(pixelRatio: 3.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) return;

  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$filename');
  await file.writeAsBytes(byteData.buffer.asUint8List());
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path)],
      text: shareText,
    ),
  );
}

/// Shows a read-only preview modal of a gift card (usable before & after redemption).
Future<void> showAsbGiftCardPreviewSheet(
  BuildContext context, {
  required LibraryGiftItem gift,
  VoidCallback? onRedeem,
}) {
  final boundaryKey = GlobalKey();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final palette = ctx.asb;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.viewPaddingOf(ctx).bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'کارت هدیه‌ی شما',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'بستن',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                RepaintBoundary(
                  key: boundaryKey,
                  child: AsbGiftCard(
                    bookTitle: gift.workTitle,
                    author: gift.workCreator,
                    translator: gift.workTranslator,
                    recipientName: gift.recipientName,
                    senderName: gift.senderName,
                    message: gift.message,
                    giftCode: gift.isSent && gift.status == 'pending'
                        ? gift.code
                        : '',
                    themeId: gift.cardTheme,
                  ),
                ),
                const SizedBox(height: 16),
                if (onRedeem != null) ...[
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      onRedeem();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.redeem_rounded),
                    label: const Text('دریافت هدیه'),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: () => shareBoundaryAsPng(
                    boundaryKey: boundaryKey,
                    filename:
                        'asbpub-gift-${gift.code.isNotEmpty ? gift.code : gift.contentSlug}.png',
                    shareText: 'هدیه‌ی نشر اسب: ${gift.workTitle}',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('ذخیره یا اشتراک‌گذاری کارت'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
