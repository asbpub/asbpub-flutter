import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_icons.dart';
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
    background: Color(0xFF171717),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFE0A810),
    border: Color(0xFF2E2E2E),
  );

  static const forest = GiftCardPalette(
    id: 'forest',
    label: 'زمردی',
    background: Color(0xFF1B3B2F),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFE0A810),
    border: Color(0xFF2D5947),
  );

  static const blue = GiftCardPalette(
    id: 'blue',
    label: 'آبی',
    background: Color(0xFF162436),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFE0A810),
    border: Color(0xFF2A425E),
  );

  static const red = GiftCardPalette(
    id: 'red',
    label: 'سرخ',
    background: Color(0xFF3E1418),
    foreground: Color(0xFFF3EFE3),
    accent: Color(0xFFE0A810),
    border: Color(0xFF66242B),
  );

  static const all = [ink, cream, ochre, forest, blue, red];

  static GiftCardPalette byId(String id) {
    final normalized = switch (id.trim().toLowerCase()) {
      'night' => 'ink',
      'paper' => 'cream',
      final other => other,
    };
    for (final p in all) {
      if (p.id == normalized) return p;
    }
    return ink;
  }
}

/// Native Asb Publishing horizontal gift card matching `step_48_shot_1_gift_card_viewer.png`.
class AsbGiftCard extends StatelessWidget {
  const AsbGiftCard({
    super.key,
    required this.bookTitle,
    this.author = '',
    this.translator = '',
    this.coverUrl = '',
    this.recipientName = '',
    this.senderName = '',
    this.message = '',
    this.giftCode = '',
    this.themeId = 'night',
  });

  final String bookTitle;
  final String author;
  final String translator;
  final String coverUrl;
  final String recipientName;
  final String senderName;
  final String message;
  final String giftCode;
  final String themeId;

  @override
  Widget build(BuildContext context) {
    final p = GiftCardPalette.byId(themeId);
    final resolvedCover = coverUrl.isNotEmpty
        ? AppConfig.resolveSiteUrl(coverUrl)
        : '';
    final onAccent = p.accent.computeLuminance() > 0.45
        ? const Color(0xFF141210)
        : Colors.white;
    final cleanRecipient =
        recipientName.trim().isNotEmpty ? recipientName.trim() : 'شما';
    final cleanSender = senderName.trim();
    final headingSentence = cleanSender.isNotEmpty
        ? 'هدیه‌ای کتابی برای $cleanRecipient، از طرف $cleanSender.'
        : 'هدیه‌ای کتابی برای $cleanRecipient.';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.border, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Right-side solid gold/accent ribbon with centered gift box icon
              Container(
                width: 58,
                color: p.accent,
                alignment: Alignment.center,
                child: AsbSvgIcon(
                  AsbIcons.libTileGifts,
                  size: 28,
                  color: onAccent,
                ),
              ),
              // Main content + left cover
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'نشر اسب | هدیه‌ی کتابی',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: p.accent,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              headingSentence,
                              style: TextStyle(
                                fontFamily: AsbFonts.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                height: 1.5,
                                color: p.foreground,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '«$bookTitle»',
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: p.accent,
                              ),
                            ),
                            if (author.isNotEmpty || translator.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              if (author.isNotEmpty)
                                Text(
                                  author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 9.5,
                                    color: p.foreground.withValues(alpha: 0.78),
                                  ),
                                ),
                              if (translator.isNotEmpty)
                                Text(
                                  'ترجمه‌ی $translator',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 9.5,
                                    color: p.foreground.withValues(alpha: 0.72),
                                  ),
                                ),
                            ],
                            if (message.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'پیام:',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 9,
                                  color: p.foreground.withValues(alpha: 0.65),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 8,
                                  top: 2,
                                  bottom: 2,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    right: BorderSide(
                                      color: p.accent,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  message.trim(),
                                  style: TextStyle(
                                    fontFamily: AsbFonts.primary,
                                    fontSize: 10.5,
                                    height: 1.55,
                                    color: p.foreground.withValues(alpha: 0.94),
                                  ),
                                ),
                              ),
                            ],
                            if (giftCode.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'کد هدیه:',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 9,
                                      color: p.foreground.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: p.accent.withValues(alpha: 0.8),
                                      ),
                                    ),
                                    child: Text(
                                      giftCode.trim(),
                                      textDirection: TextDirection.ltr,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                        color: p.foreground,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید: asbpub.ir/library',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 8,
                                  color: p.foreground.withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (resolvedCover.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Container(
                          width: 68,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.32),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: AspectRatio(
                            aspectRatio: AsbSpacing.bookCoverAspectRatio,
                            child: CachedNetworkImage(
                              cacheManager: AsbImageCacheManager.instance,
                              imageUrl: resolvedCover,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => ColoredBox(
                                color: p.border,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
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
  String? fallbackCoverUrl,
  VoidCallback? onRedeem,
}) {
  final boundaryKey = GlobalKey();
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final palette = ctx.asb;
      final cover = gift.cover.isNotEmpty
          ? gift.cover
          : (fallbackCoverUrl ?? '');
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            14,
            MediaQuery.viewPaddingOf(ctx).bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Text(
                        'کارت هدیه‌ی شما',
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
                      child: IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: AsbSvgIcon(
                          AsbIcons.close,
                          size: 18,
                          color: palette.textSecondary,
                        ),
                        tooltip: 'بستن',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'این کارت هدیه همیشه در کتابخانه‌ی شما می‌ماند.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                RepaintBoundary(
                  key: boundaryKey,
                  child: AsbGiftCard(
                    bookTitle: gift.workTitle,
                    author: gift.workCreator,
                    translator: gift.workTranslator,
                    coverUrl: cover,
                    recipientName: gift.recipientName,
                    senderName: gift.senderName,
                    message: gift.message,
                    giftCode: gift.code,
                    themeId: gift.cardTheme,
                  ),
                ),
                const SizedBox(height: 14),
                if (onRedeem != null) ...[
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      onRedeem();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: const Color(0xFF100F0D),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.redeem_rounded, size: 18),
                    label: const Text(
                      'دریافت هدیه',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text(
                    'بارگیری تصویر کارت',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
