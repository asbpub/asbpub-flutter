import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/asb_gallery_saver.dart';
import '../../shared/widgets/asb_icons.dart';
import '../library/library_service.dart';

/// Shared gift dedication word limit matching web checkout/edit forms.
abstract final class GiftMessageWordLimit {
  static const int maxWords = 17;
  static const int maxChars = 130;

  static int countWords(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}

/// Enforces at most [maxWords] whitespace-separated words (and [maxChars]).
class MaxWordsTextInputFormatter extends TextInputFormatter {
  const MaxWordsTextInputFormatter({
    this.maxWords = GiftMessageWordLimit.maxWords,
    this.maxChars = GiftMessageWordLimit.maxChars,
  });

  final int maxWords;
  final int maxChars;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var nextText = newValue.text;
    if (nextText.length <= oldValue.text.length) {
      return newValue;
    }
    if (nextText.length > maxChars) {
      nextText = nextText.substring(0, maxChars);
    }
    final trimmed = nextText.trim();
    if (trimmed.isEmpty) {
      return newValue.copyWith(text: nextText);
    }
    final words = trimmed.split(RegExp(r'\s+'));
    final oldTrimmed = oldValue.text.trim();
    final oldWords = oldTrimmed.isEmpty ? 0 : oldTrimmed.split(RegExp(r'\s+')).length;
    if (words.length > maxWords) {
      if (oldWords >= maxWords) {
        return oldValue;
      }
      final clamped = words.take(maxWords).join(' ');
      return TextEditingValue(
        text: clamped,
        selection: TextSelection.collapsed(offset: clamped.length),
      );
    }
    if (words.length == maxWords && RegExp(r'\s$').hasMatch(nextText)) {
      if (oldWords >= maxWords && nextText.trimRight() == oldValue.text.trimRight()) {
        return oldValue;
      }
      final stripped = nextText.replaceFirst(RegExp(r'\s+$'), '');
      return TextEditingValue(
        text: stripped,
        selection: TextSelection.collapsed(offset: stripped.length),
      );
    }
    if (nextText != newValue.text) {
      return TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    }
    return newValue;
  }
}

/// Exact 5 Website gift card themes mirrored 1:1 from `asbpub/css/src/40-gift.css:466-519`.
class GiftCardPalette {
  const GiftCardPalette({
    required this.id,
    required this.label,
    required this.background,
    required this.foreground,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.border,
    required this.panel,
  });

  final String id;
  final String label;
  final Color background; // --gc-bg
  final Color foreground; // --gc-fg
  final Color muted; // --gc-muted
  final Color accent; // --gc-accent
  final Color onAccent; // --gc-on
  final Color accentText; // --gc-acct
  final Color border; // --gc-line
  final Color panel; // --gc-panel

  static const night = GiftCardPalette(
    id: 'night',
    label: 'شب',
    background: Color(0xFF151515),
    foreground: Color(0xFFFFFFFF),
    muted: Color(0xFFB0B0B0),
    accent: Color(0xFFD49A00),
    onAccent: Color(0xFF151515),
    accentText: Color(0xFFD49A00),
    border: Color(0xFF333333),
    panel: Color(0xFF1E1E1E),
  );

  static const paper = GiftCardPalette(
    id: 'paper',
    label: 'کاغذ',
    background: Color(0xFFF3EFE3),
    foreground: Color(0xFF1A1A1A),
    muted: Color(0xFF555555),
    accent: Color(0xFFD49A00),
    onAccent: Color(0xFF151515),
    accentText: Color(0xFF8A6400),
    border: Color(0xFFDCD3BC),
    panel: Color(0xFFFBF8F0),
  );

  static const ochre = GiftCardPalette(
    id: 'ochre',
    label: 'اخرایی',
    background: Color(0xFFD49A00),
    foreground: Color(0xFF151515),
    muted: Color(0xFF2A2A2A),
    accent: Color(0xFF1A1A1A),
    onAccent: Color(0xFFD49A00),
    accentText: Color(0xFF151515),
    border: Color(0xFFB8860B),
    panel: Color(0x1A151515),
  );

  static const blue = GiftCardPalette(
    id: 'blue',
    label: 'آبی',
    background: Color(0xFF121212),
    foreground: Color(0xFFEAEAEA),
    muted: Color(0xFFA0A0A0),
    accent: Color(0xFF34AAE1),
    onAccent: Color(0xFF121212),
    accentText: Color(0xFF34AAE1),
    border: Color(0xFF333333),
    panel: Color(0xFF1E1E1E),
  );

  static const red = GiftCardPalette(
    id: 'red',
    label: 'سرخ',
    background: Color(0xFFFBF8F0),
    foreground: Color(0xFF1A1A1A),
    muted: Color(0xFF555555),
    accent: Color(0xFFD94848),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFC43C3C),
    border: Color(0xFFDCD3BC),
    panel: Color(0xFFF3EFE3),
  );

  static const all = [night, paper, ochre, blue, red];

  static String normalizeId(String id) {
    final normalized = switch (id.trim().toLowerCase()) {
      'ink' => 'night',
      'cream' => 'paper',
      final other => other,
    };
    for (final p in all) {
      if (p.id == normalized) return p.id;
    }
    return 'night';
  }

  static GiftCardPalette byId(String id) {
    final normalized = normalizeId(id);
    for (final p in all) {
      if (p.id == normalized) return p;
    }
    return night;
  }
}

/// Strips redundant leading «از طرف / از جانب / از سوی / از نماینده‌ی» from sender names,
/// matching `asbpub/js/src/41-gift-card.js:stripPrefix`.
String stripGiftPrefix(String raw) {
  return raw
      .replaceFirst(
        RegExp(r'^\s*(?:از\s+)?(?:طرف|جانب|سوی|نماینده)(?:\s*\u200C)?\s+'),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Formats the canonical gift dedication greeting matching `asbpub/js/src/41-gift-card.js:greetingOf`.
String giftGreetingOf({
  String recipientName = '',
  String senderName = '',
}) {
  final cleanSender = stripGiftPrefix(senderName);
  final sender = cleanSender.isNotEmpty ? cleanSender : 'یک دوست';
  final recipient = recipientName.replaceAll(RegExp(r'\s+'), ' ').trim();
  return recipient.isNotEmpty
      ? 'تقدیم به $recipient، از طرف $sender.'
      : 'تقدیم به شما، از طرف $sender.';
}

/// Normalizes a translator credit into «ترجمه‌ی `<name>`» without doubling if already prefixed,
/// matching `asbpub/js/src/41-gift-card.js:translatorLine`.
String normalizeGiftTranslator(String raw) {
  final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.isEmpty) return '';
  if (RegExp(r'^ترجمه').hasMatch(clean)) return clean;
  return 'ترجمه‌ی $clean';
}

/// Builds the canonical Website download/share filename (`asb-gift-<slug>-<code>.png`).
String giftDownloadFilename({
  String slug = '',
  String code = '',
}) {
  final cleanSlug = slug
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final cleanCode = code
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '');
  final slugPart = cleanSlug.isNotEmpty ? cleanSlug : 'card';
  return cleanCode.isNotEmpty
      ? 'asb-gift-$slugPart-$cleanCode.png'
      : 'asb-gift-$slugPart.png';
}

/// Builds the full gift share caption matching `asbpub/js/src/41-gift-card.js:giftText`.
String buildGiftShareCaption({
  required String code,
  String recipientName = '',
  String senderName = '',
}) {
  final greeting = giftGreetingOf(
    recipientName: recipientName,
    senderName: senderName,
  );
  final cleanCode = code.trim().toUpperCase();
  return [
    '🎁 $greeting',
    '',
    '🔑 کد هدیه: $cleanCode',
    '',
    '🔗 دریافت:',
    'asbpub.ir/library?gift=$cleanCode',
    '',
    '💬 اگر مشکلی پیش آمد پشتیبانی اسب همیشه همراه شماست:',
    't.me/asb_pub_billing',
  ].join('\n');
}

/// Builds a clean caption when sharing an already-redeemed/received gift card
/// from the user's Library without exposing a consumed code.
String buildGiftReadOnlyShareCaption({
  required String bookTitle,
  String recipientName = '',
  String senderName = '',
}) {
  final greeting = giftGreetingOf(
    recipientName: recipientName,
    senderName: senderName,
  );
  final cleanTitle = bookTitle.trim();
  return [
    '🎁 $greeting',
    if (cleanTitle.isNotEmpty) '«$cleanTitle» — نشر اسب',
    'asbpub.ir/library',
  ].join('\n');
}

class _GiftPlan {
  const _GiftPlan({
    required this.textWidth,
    required this.wide,
    required this.coverW,
    required this.coverH,
    required this.titleSize,
    required this.whoSize,
    required this.msgLines,
  });

  final double textWidth;
  final bool wide;
  final double coverW;
  final double coverH;
  final double titleSize;
  final double whoSize;
  final int msgLines;
}

/// Pixel-exact `880×560` (`1760×1120` PNG at 2×) voucher renderer matching
/// `asbpub/js/src/41-gift-card.js:289-745` and `asbpub/css/src/40-gift.css:445-774`.
abstract final class GiftCardRenderer {
  static const double cardW = 880.0;
  static const double cardH = 560.0;
  static const double exportScale = 2.0; // 1760x1120

  static const double ribW = 150.0;
  static const double padX = 48.0;
  static const double padY = 40.0;
  static const double bodyW = cardW - ribW; // 730
  static const double contentRight = bodyW - padX; // 682
  static const double textW = bodyW - padX * 2; // 634
  static const double coverGap = 26.0;
  static const double portraitW = 170.0;
  static const double wideW = 188.0;

  static const double footSize = 16.0;
  static const double footLh = footSize * 1.7;
  static const double footGap = 6.0;
  static const double gap = 8.0;
  static const double whoMargin = 6.0;
  static const double msgMargin = 10.0;
  static const double msgGap = 2.0;
  static const double codeMargin = 10.0;
  static const double topSize = 17.0;
  static const double topLh = topSize * 1.7;
  static const double whoLh = 1.5;
  static const double titleLh = 1.35;
  static const double metaSize = 17.0;
  static const double metaLh = metaSize * 1.6;
  static const double lblSize = 15.0;
  static const double msgLabelLh = lblSize * 1.7;
  static const double msgSize = 18.0;
  static const double msgLineH = msgSize * 1.6;
  static const double msgInset = 17.0;
  static const double codeSize = 19.0;
  static const double pillH = codeSize * 1.65 + 5 * 2 + 2 * 2; // 45.35
  static const double codeLimit = cardH - padY * 2 - footLh - footGap; // 446.8
  static const double codeTop = padY + codeLimit - pillH; // 441.45

  static const String libraryDisplay = 'asbpub.ir/library';

  static TextPainter _makePainter({
    required String text,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    double? height,
    String fontFamily = AsbFonts.cardUi,
    TextDirection textDirection = TextDirection.rtl,
    TextAlign textAlign = TextAlign.right,
    int? maxLines,
    String? ellipsis,
    double? letterSpacing,
  }) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: height,
          color: color,
          letterSpacing: letterSpacing,
        ),
      ),
      strutStyle: height != null
          ? StrutStyle(
              fontFamily: fontFamily,
              fontSize: fontSize,
              height: height,
              forceStrutHeight: true,
            )
          : null,
      textDirection: textDirection,
      textAlign: textAlign,
      maxLines: maxLines,
      ellipsis: ellipsis,
    );
  }

  static _GiftPlan _planFor({
    required String title,
    required String who,
    required String author,
    required String translator,
    required String message,
    ui.Image? coverImage,
  }) {
    final wide = coverImage != null && coverImage.width > coverImage.height;
    final coverW = coverImage != null ? (wide ? wideW : portraitW) : 0.0;
    final coverH = coverW > 0
        ? (coverW * (wide ? 3.0 / 4.0 : 4.0 / 3.0)).roundToDouble()
        : 0.0;
    final availTextW = textW - (coverW > 0 ? coverW + coverGap : 0.0);
    final quotedTitle = '«${title.trim()}»';
    final metaCount = [author.trim(), translator.trim()]
        .where((s) => s.isNotEmpty)
        .take(2)
        .length;

    int lineCount(String text, double size, FontWeight weight, double maxW) {
      final tp = _makePainter(
        text: text,
        fontSize: size,
        fontWeight: weight,
        color: const Color(0xFFFFFFFF),
      )..layout(maxWidth: maxW);
      return math.max(1, tp.computeLineMetrics().length);
    }

    int messageNatural = 0;
    final cleanMsg = message.trim();
    if (cleanMsg.isNotEmpty) {
      messageNatural = lineCount(
        cleanMsg,
        msgSize,
        FontWeight.w400,
        availTextW - msgInset,
      );
    }
    final messageTarget = math.min(math.max(messageNatural, 1), 4);

    double heightAt(double titleSize, double whoSize, int messageCount) {
      final titleLines =
          lineCount(quotedTitle, titleSize, FontWeight.w800, availTextW);
      final whoLines = lineCount(who, whoSize, FontWeight.w700, availTextW);
      return padY +
          topLh +
          gap +
          whoMargin +
          whoLines * whoSize * whoLh +
          gap +
          titleLines * titleSize * titleLh +
          gap +
          metaCount * metaLh +
          gap +
          (messageCount > 0
              ? msgMargin + msgLabelLh + msgGap + messageCount * msgLineH + gap
              : 0.0) +
          codeMargin +
          pillH;
    }

    bool fits(double titleSize, double whoSize) {
      final titleLines =
          lineCount(quotedTitle, titleSize, FontWeight.w800, availTextW);
      final whoLines = lineCount(who, whoSize, FontWeight.w700, availTextW);
      return (titleLines <= 2 || titleSize == 30.0) &&
          (whoLines <= 2 || whoSize == 22.0);
    }

    const combos = [
      (44.0, 28.0),
      (36.0, 28.0),
      (36.0, 22.0),
      (30.0, 22.0),
    ];

    double? chosenTitle;
    double? chosenWho;
    int? chosenMsg;

    if (cleanMsg.isNotEmpty) {
      for (var count = messageTarget; count >= 1 && chosenTitle == null; count--) {
        for (final (titleSize, whoSize) in combos) {
          if (!fits(titleSize, whoSize)) continue;
          if (heightAt(titleSize, whoSize, count) <= codeLimit) {
            chosenTitle = titleSize;
            chosenWho = whoSize;
            chosenMsg = count;
            break;
          }
        }
      }
    } else {
      for (final (titleSize, whoSize) in combos) {
        if (!fits(titleSize, whoSize)) continue;
        if (heightAt(titleSize, whoSize, 0) <= codeLimit) {
          chosenTitle = titleSize;
          chosenWho = whoSize;
          chosenMsg = 0;
          break;
        }
      }
    }

    return _GiftPlan(
      textWidth: availTextW,
      wide: wide,
      coverW: coverW,
      coverH: coverH,
      titleSize: chosenTitle ?? 30.0,
      whoSize: chosenWho ?? 22.0,
      msgLines: chosenMsg ?? (cleanMsg.isNotEmpty ? 1 : 0),
    );
  }

  static void _drawGiftMark(
    Canvas canvas,
    double centerX,
    double top,
    double size,
    Color color,
  ) {
    final s = size / 120.0;
    canvas.save();
    canvas.translate(centerX - 60.0 * s, top);
    canvas.scale(s, s);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final lidPath = Path()..addRect(const Rect.fromLTWH(14, 48, 92, 20));
    final boxPath = Path()
      ..moveTo(20, 68)
      ..lineTo(20, 106)
      ..lineTo(100, 106)
      ..lineTo(100, 68)
      ..moveTo(60, 48)
      ..lineTo(60, 106);
    final bowPath = Path()
      ..moveTo(60, 48)
      ..cubicTo(40, 48, 30, 40, 36, 30)
      ..cubicTo(42, 20, 60, 30, 60, 48)
      ..cubicTo(60, 30, 78, 20, 84, 30)
      ..cubicTo(90, 40, 80, 48, 60, 48)
      ..close();

    canvas.drawPath(lidPath, strokePaint);
    canvas.drawPath(boxPath, strokePaint);
    canvas.drawPath(bowPath, strokePaint);
    canvas.restore();
  }

  static void _drawDashedRRect(
    Canvas canvas,
    RRect rrect,
    Paint paint, {
    double dashLength = 5.0,
    double gapLength = 4.0,
  }) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  static void _drawCover(
    Canvas canvas,
    ui.Image image,
    double x,
    double y,
    double w,
    double h,
    bool wide,
    GiftCardPalette palette,
  ) {
    final cx = x + w / 2.0;
    final cy = y + h / 2.0;
    final halfW = w / 2.0;
    final halfH = h / 2.0;
    const r = 10.0;

    // 1. Back tilted card
    canvas.save();
    canvas.translate(cx + 4.0, cy + 3.0);
    canvas.rotate((wide ? 1.8 : 2.2) * math.pi / 180.0);
    final backRect = RRect.fromLTRBR(-halfW, -halfH, halfW, halfH, const Radius.circular(r));
    canvas.drawRRect(
      backRect.shift(const Offset(0, 6.0)),
      Paint()
        ..color = const Color(0x57000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
    );
    canvas.drawRRect(backRect, Paint()..color = palette.panel);
    canvas.drawRRect(
      RRect.fromLTRBR(
        -halfW + 0.6,
        -halfH + 0.6,
        halfW - 0.6,
        halfH - 0.6,
        const Radius.circular(r),
      ),
      Paint()
        ..color = palette.accent.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.restore();

    // 2. Front tilted cover frame
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-(wide ? 1.8 : 2.6) * math.pi / 180.0);
    final frontRect =
        RRect.fromLTRBR(-halfW, -halfH, halfW, halfH, const Radius.circular(r));
    canvas.drawRRect(
      frontRect.shift(const Offset(4.0, 10.0)),
      Paint()
        ..color = const Color(0x6B000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.0),
    );
    canvas.drawRRect(frontRect, Paint()..color = palette.panel);

    canvas.save();
    canvas.clipRRect(frontRect);
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final ratio = math.min(w / iw, h / ih);
    final dw = iw * ratio;
    final dh = ih * ratio;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromLTRB(-dw / 2.0, -dh / 2.0, dw / 2.0, dh / 2.0),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    canvas.drawRRect(
      RRect.fromLTRBR(
        -halfW + 0.5,
        -halfH + 0.5,
        halfW - 0.5,
        halfH - 0.5,
        const Radius.circular(r),
      ),
      Paint()
        ..color = palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.restore();
  }

  /// Paints the `880×560` gift card onto [canvas] scaled to [size].
  static void paint({
    required Canvas canvas,
    required Size size,
    required String bookTitle,
    String author = '',
    String translator = '',
    String recipientName = '',
    String senderName = '',
    String message = '',
    String giftCode = '',
    String themeId = 'night',
    ui.Image? coverImage,
  }) {
    final palette = GiftCardPalette.byId(themeId);
    final cleanTitle = bookTitle.trim().isNotEmpty ? bookTitle.trim() : 'نشر اسب';
    final cleanAuthor = author.trim();
    final cleanTranslator = normalizeGiftTranslator(translator);
    final cleanMessage = message.trim();
    final cleanCode = giftCode.trim().toUpperCase();
    final who = giftGreetingOf(
      recipientName: recipientName,
      senderName: senderName,
    );

    final plan = _planFor(
      title: cleanTitle,
      who: who,
      author: cleanAuthor,
      translator: cleanTranslator,
      message: cleanMessage,
      coverImage: coverImage,
    );

    canvas.save();
    canvas.scale(size.width / cardW, size.height / cardH);

    // 1. Background surface
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, cardW, cardH),
      Paint()..color = palette.background,
    );

    // 2. Right ribbon + centered gift mark
    canvas.drawRect(
      const Rect.fromLTWH(bodyW, 0, ribW, cardH),
      Paint()..color = palette.accent,
    );
    const markSize = 84.0;
    _drawGiftMark(
      canvas,
      bodyW + ribW / 2.0,
      (cardH - markSize) / 2.0,
      markSize,
      palette.onAccent,
    );

    // 3. RTL right text column
    var y = padY;

    final topTp = _makePainter(
      text: 'نشر اسب | کارت هدیه',
      fontSize: topSize,
      fontWeight: FontWeight.w700,
      color: palette.accentText,
      height: 1.7,
    )..layout(maxWidth: plan.textWidth);
    topTp.paint(canvas, Offset(contentRight - topTp.width, y));
    y += topLh + gap + whoMargin;

    final whoTp = _makePainter(
      text: who,
      fontSize: plan.whoSize,
      fontWeight: FontWeight.w700,
      color: palette.foreground,
      height: whoLh,
    )..layout(maxWidth: plan.textWidth);
    whoTp.paint(canvas, Offset(contentRight - whoTp.width, y));
    y += whoTp.height + gap;

    final titleTp = _makePainter(
      text: '«$cleanTitle»',
      fontSize: plan.titleSize,
      fontWeight: FontWeight.w800,
      color: palette.accentText,
      height: titleLh,
    )..layout(maxWidth: plan.textWidth);
    titleTp.paint(canvas, Offset(contentRight - titleTp.width, y));
    y += titleTp.height + gap;

    final metaItems = <String>[
      if (cleanAuthor.isNotEmpty) cleanAuthor,
      if (cleanTranslator.isNotEmpty) cleanTranslator,
    ].take(2).toList(growable: false);
    if (metaItems.isNotEmpty) {
      for (final line in metaItems) {
        final metaTp = _makePainter(
          text: line,
          fontSize: metaSize,
          fontWeight: FontWeight.w400,
          color: palette.muted,
          height: 1.6,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: plan.textWidth);
        metaTp.paint(canvas, Offset(contentRight - metaTp.width, y));
        y += metaLh;
      }
    }
    y += gap;

    if (cleanMessage.isNotEmpty && plan.msgLines > 0) {
      y += msgMargin;
      final msgLblTp = _makePainter(
        text: 'پیام:',
        fontSize: lblSize,
        fontWeight: FontWeight.w400,
        color: palette.muted,
        height: 1.7,
      )..layout(maxWidth: plan.textWidth);
      msgLblTp.paint(canvas, Offset(contentRight - msgLblTp.width, y));
      y += msgLabelLh + msgGap;

      final msgTp = _makePainter(
        text: cleanMessage,
        fontSize: msgSize,
        fontWeight: FontWeight.w400,
        color: palette.foreground,
        height: 1.6,
        maxLines: plan.msgLines,
        ellipsis: '…',
      )..layout(maxWidth: plan.textWidth - msgInset);
      final blockHeight = math.max(msgTp.height, msgLineH);
      canvas.drawRect(
        Rect.fromLTWH(
          contentRight - 3.0,
          y + 2.0,
          3.0,
          math.max(blockHeight - 6.0, 8.0),
        ),
        Paint()..color = palette.accent,
      );
      msgTp.paint(canvas, Offset(contentRight - msgInset - msgTp.width, y));
      y += blockHeight + gap;
    }

    // 4. Pinned code row
    var columnBottom = y;
    if (cleanCode.isNotEmpty) {
      y = codeTop;
      final mid = y + pillH / 2.0;

      final codeLblTp = _makePainter(
        text: 'کد هدیه:',
        fontSize: lblSize,
        fontWeight: FontWeight.w400,
        color: palette.muted,
      )..layout();
      codeLblTp.paint(
        canvas,
        Offset(contentRight - codeLblTp.width, mid - codeLblTp.height / 2.0),
      );

      final codeTp = _makePainter(
        text: cleanCode,
        fontSize: codeSize,
        fontWeight: FontWeight.w700,
        color: palette.foreground,
        fontFamily: 'monospace',
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.left,
        letterSpacing: codeSize * 0.05,
      )..layout();

      final pillW = codeTp.width + 32.0;
      final pillRight = contentRight - codeLblTp.width - 14.0;
      final pillLeft = pillRight - pillW;
      final pillTop = mid - pillH / 2.0;
      final pillRRect = RRect.fromLTRBR(
        pillLeft,
        pillTop,
        pillRight,
        pillTop + pillH,
        Radius.circular(pillH / 2.0),
      );
      canvas.drawRRect(pillRRect, Paint()..color = palette.panel);

      _drawDashedRRect(
        canvas,
        RRect.fromLTRBR(
          pillLeft + 1.0,
          pillTop + 1.0,
          pillRight - 1.0,
          pillTop + pillH - 1.0,
          Radius.circular((pillH - 2.0) / 2.0),
        ),
        Paint()
          ..color = palette.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );

      codeTp.paint(
        canvas,
        Offset(pillLeft + 16.0, mid - codeTp.height / 2.0),
      );
      columnBottom = y + pillH;
    } else {
      columnBottom = math.max(y, codeTop + pillH);
    }

    // 5. Left tilted cover
    if (coverImage != null && plan.coverW > 0 && plan.coverH > 0) {
      final columnHeight = math.max(columnBottom - padY, plan.coverH);
      final coverY = padY + (columnHeight - plan.coverH) / 2.0;
      _drawCover(
        canvas,
        coverImage,
        padX,
        coverY,
        plan.coverW,
        plan.coverH,
        plan.wide,
        palette,
      );
    }

    // 6. Full-width footer row
    final footY = cardH - padY - footLh;
    final footLblTp = _makePainter(
      text: 'لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:',
      fontSize: footSize,
      fontWeight: FontWeight.w400,
      color: palette.muted,
      height: 1.7,
    )..layout();
    footLblTp.paint(canvas, Offset(contentRight - footLblTp.width, footY));

    final footUrlTp = _makePainter(
      text: libraryDisplay,
      fontSize: footSize,
      fontWeight: FontWeight.w700,
      color: palette.foreground,
      height: 1.7,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
    )..layout();
    footUrlTp.paint(
      canvas,
      Offset(contentRight - footLblTp.width - 10.0 - footUrlTp.width, footY),
    );

    canvas.restore();
  }

  static Future<ui.Image?> loadCoverImage(String rawCoverUrl) async {
    final trimmed = rawCoverUrl.trim();
    if (trimmed.isEmpty) return null;
    try {
      final resolved = AppConfig.resolveSiteUrl(trimmed);
      final file = await AsbImageCacheManager.instance
          .getSingleFile(resolved)
          .timeout(const Duration(seconds: 5));
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  /// Renders the high-res `1760×1120` PNG matching `41-gift-card.js:composeCard`.
  static Future<Uint8List?> renderPng({
    required String bookTitle,
    String author = '',
    String translator = '',
    String coverUrl = '',
    String recipientName = '',
    String senderName = '',
    String message = '',
    String giftCode = '',
    String themeId = 'night',
    ui.Image? coverImage,
  }) async {
    final resolvedCover = coverImage ?? await loadCoverImage(coverUrl);
    final shouldDisposeCover = coverImage == null && resolvedCover != null;

    try {
      final pixelW = (cardW * exportScale).round();
      final pixelH = (cardH * exportScale).round();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paint(
        canvas: canvas,
        size: Size(pixelW.toDouble(), pixelH.toDouble()),
        bookTitle: bookTitle,
        author: author,
        translator: translator,
        recipientName: recipientName,
        senderName: senderName,
        message: message,
        giftCode: giftCode,
        themeId: themeId,
        coverImage: resolvedCover,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(pixelW, pixelH);
      picture.dispose();
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return byteData?.buffer.asUint8List();
    } finally {
      if (shouldDisposeCover) {
        resolvedCover.dispose();
      }
    }
  }
}

class _GiftCardPainter extends CustomPainter {
  const _GiftCardPainter({
    required this.bookTitle,
    required this.author,
    required this.translator,
    required this.recipientName,
    required this.senderName,
    required this.message,
    required this.giftCode,
    required this.themeId,
    required this.coverImage,
  });

  final String bookTitle;
  final String author;
  final String translator;
  final String recipientName;
  final String senderName;
  final String message;
  final String giftCode;
  final String themeId;
  final ui.Image? coverImage;

  @override
  void paint(Canvas canvas, Size size) {
    GiftCardRenderer.paint(
      canvas: canvas,
      size: size,
      bookTitle: bookTitle,
      author: author,
      translator: translator,
      recipientName: recipientName,
      senderName: senderName,
      message: message,
      giftCode: giftCode,
      themeId: themeId,
      coverImage: coverImage,
    );
  }

  @override
  bool shouldRepaint(covariant _GiftCardPainter oldDelegate) {
    return oldDelegate.bookTitle != bookTitle ||
        oldDelegate.author != author ||
        oldDelegate.translator != translator ||
        oldDelegate.recipientName != recipientName ||
        oldDelegate.senderName != senderName ||
        oldDelegate.message != message ||
        oldDelegate.giftCode != giftCode ||
        oldDelegate.themeId != themeId ||
        oldDelegate.coverImage != coverImage;
  }
}

/// Native `880×560` Asb Publishing gift card matching `41-gift-card.js` & `40-gift.css`.
class AsbGiftCard extends StatefulWidget {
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
  State<AsbGiftCard> createState() => _AsbGiftCardState();
}

class _AsbGiftCardState extends State<AsbGiftCard> {
  ui.Image? _coverImage;
  int _coverEpoch = 0;

  @override
  void initState() {
    super.initState();
    _loadCover();
  }

  @override
  void didUpdateWidget(covariant AsbGiftCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverUrl.trim() != widget.coverUrl.trim()) {
      _loadCover();
    }
  }

  Future<void> _loadCover() async {
    final epoch = ++_coverEpoch;
    final img = await GiftCardRenderer.loadCoverImage(widget.coverUrl);
    if (!mounted || epoch != _coverEpoch) {
      img?.dispose();
      return;
    }
    final old = _coverImage;
    setState(() => _coverImage = img);
    old?.dispose();
  }

  @override
  void dispose() {
    _coverEpoch++;
    _coverImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = GiftCardPalette.byId(widget.themeId);
    final who = giftGreetingOf(
      recipientName: widget.recipientName,
      senderName: widget.senderName,
    );
    final codePart =
        widget.giftCode.trim().isNotEmpty ? ' · کد: ${widget.giftCode.trim()}' : '';

    return Semantics(
      label: '$who «${widget.bookTitle}»$codePart',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border, width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3D000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: GiftCardRenderer.cardW / GiftCardRenderer.cardH,
          child: CustomPaint(
            painter: _GiftCardPainter(
              bookTitle: widget.bookTitle,
              author: widget.author,
              translator: widget.translator,
              recipientName: widget.recipientName,
              senderName: widget.senderName,
              message: widget.message,
              giftCode: widget.giftCode,
              themeId: widget.themeId,
              coverImage: _coverImage,
            ),
          ),
        ),
      ),
    );
  }
}

/// Two-tone miniature voucher swatches matching `asbpub/css/src/40-gift.css:824-890`.
class AsbGiftThemeSwatches extends StatelessWidget {
  const AsbGiftThemeSwatches({
    super.key,
    required this.selectedId,
    required this.onSelected,
    this.showLabel = true,
  });

  final String selectedId;
  final ValueChanged<String> onSelected;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final activeId = GiftCardPalette.normalizeId(selectedId);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          if (showLabel)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Text(
                'رنگ کارت',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textSecondary,
                ),
              ),
            ),
          for (final theme in GiftCardPalette.all)
            Tooltip(
              message: theme.label,
              child: InkWell(
                onTap: () => onSelected(theme.id),
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: activeId == theme.id
                              ? AsbColors.ochre
                              : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Container(
                        width: 26,
                        height: 17,
                        decoration: BoxDecoration(
                          color: theme.background,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: theme.border, width: 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: 0.26,
                            heightFactor: 1.0,
                            child: ColoredBox(color: theme.accent),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shows the parity Website-style gift card viewer/sender sheet.
///
/// When `readOnly` is `false` and `gift.canEdit && gift.status == 'pending'`,
/// the 5 two-tone theme swatches update the card live and persist via `/gift/update`,
/// alongside sender actions («فرستادن کارت و متن هدیه», «بارگیری تصویر کارت»,
/// «کپی متن و لینک»). When `readOnly` is `true`, shows optional «دریافت هدیه»
/// plus «اشتراک‌گذاری کارت» and «بارگیری تصویر کارت».
Future<void> showAsbGiftCardPreviewSheet(
  BuildContext context, {
  required LibraryGiftItem gift,
  String? fallbackCoverUrl,
  VoidCallback? onRedeem,
  VoidCallback? onNew,
  bool readOnly = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _GiftCardSheetBody(
      gift: gift,
      fallbackCoverUrl: fallbackCoverUrl,
      onRedeem: onRedeem,
      onNew: onNew,
      readOnly: readOnly,
    ),
  );
}

class _GiftCardSheetBody extends ConsumerStatefulWidget {
  const _GiftCardSheetBody({
    required this.gift,
    this.fallbackCoverUrl,
    this.onRedeem,
    this.onNew,
    this.readOnly = false,
  });

  final LibraryGiftItem gift;
  final String? fallbackCoverUrl;
  final VoidCallback? onRedeem;
  final VoidCallback? onNew;
  final bool readOnly;

  @override
  ConsumerState<_GiftCardSheetBody> createState() => _GiftCardSheetBodyState();
}

class _GiftCardSheetBodyState extends ConsumerState<_GiftCardSheetBody> {
  late String _themeId;
  bool _busy = false;
  bool _copied = false;
  Timer? _copyTimer;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    _themeId = GiftCardPalette.normalizeId(widget.gift.cardTheme);
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _saveDebounce?.cancel();
    super.dispose();
  }

  String get _resolvedCover => widget.gift.cover.isNotEmpty
      ? widget.gift.cover
      : (widget.fallbackCoverUrl ?? '');

  bool get _canSwitchTheme =>
      !widget.readOnly && widget.gift.canEdit && widget.gift.status == 'pending';

  String get _shareCaption {
    if (widget.readOnly && widget.gift.status != 'pending') {
      return buildGiftReadOnlyShareCaption(
        bookTitle: widget.gift.workTitle,
        recipientName: widget.gift.recipientName,
        senderName: widget.gift.senderName,
      );
    }
    return buildGiftShareCaption(
      code: widget.gift.code,
      recipientName: widget.gift.recipientName,
      senderName: widget.gift.senderName,
    );
  }

  void _selectTheme(String nextId) {
    final normalized = GiftCardPalette.normalizeId(nextId);
    if (normalized == _themeId) return;
    final previousId = _themeId;
    setState(() => _themeId = normalized);
    if (!_canSwitchTheme) return;

    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final res = await ref.read(libraryServiceProvider).updateGift(
              code: widget.gift.code,
              recipientName: widget.gift.recipientName,
              message: widget.gift.message,
              cardTheme: normalized,
            );
        if (!mounted) return;
        if (res.ok) {
          ref.invalidate(librarySnapshotProvider);
        } else {
          setState(() => _themeId = previousId);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                res.message.isNotEmpty
                    ? res.message
                    : 'ذخیره‌ی رنگ کارت هدیه انجام نشد.',
                style: const TextStyle(fontFamily: AsbFonts.ui),
              ),
            ),
          );
        }
      } catch (_) {
        if (!mounted) return;
        setState(() => _themeId = previousId);
      }
    });
  }

  Future<void> _shareCard() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await GiftCardRenderer.renderPng(
        bookTitle: widget.gift.workTitle,
        author: widget.gift.workCreator,
        translator: widget.gift.workTranslator,
        coverUrl: _resolvedCover,
        recipientName: widget.gift.recipientName,
        senderName: widget.gift.senderName,
        message: widget.gift.message,
        giftCode: widget.gift.code,
        themeId: _themeId,
      );
      if (png == null || png.isEmpty) {
        await Clipboard.setData(ClipboardData(text: _shareCaption));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'متن و لینک هدیه کپی شد.',
              style: TextStyle(fontFamily: AsbFonts.ui),
            ),
          ),
        );
        return;
      }

      final filename = giftDownloadFilename(
        slug: widget.gift.contentSlug,
        code: widget.gift.code,
      );
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$filename');
      await file.writeAsBytes(png, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: _shareCaption,
          title: 'نشر اسب',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadCard() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await GiftCardRenderer.renderPng(
        bookTitle: widget.gift.workTitle,
        author: widget.gift.workCreator,
        translator: widget.gift.workTranslator,
        coverUrl: _resolvedCover,
        recipientName: widget.gift.recipientName,
        senderName: widget.gift.senderName,
        message: widget.gift.message,
        giftCode: widget.gift.code,
        themeId: _themeId,
      );
      if (png == null || png.isEmpty) return;

      final filename = giftDownloadFilename(
        slug: widget.gift.contentSlug,
        code: widget.gift.code,
      );
      final saved = await AsbGallerySaver.savePng(png, filename: filename);
      if (!mounted) return;
      if (saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'تصویر کارت هدیه در گالری ذخیره شد.',
              style: TextStyle(fontFamily: AsbFonts.ui),
            ),
          ),
        );
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$filename');
        await file.writeAsBytes(png, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'image/png')],
            title: 'نشر اسب',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyCaption() async {
    await Clipboard.setData(ClipboardData(text: _shareCaption));
    _copyTimer?.cancel();
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final heading =
        widget.readOnly ? 'کارت هدیه‌ی شما' : 'کارت هدیه آماده است';
    final sub = widget.readOnly
        ? 'این کارت هدیه همیشه در کتابخانه‌ی شما می‌ماند.'
        : 'کارت و کد را برای گیرنده بفرستید؛ همیشه در کتابخانه ← هدیه‌ها هم می‌ماند.';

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
          MediaQuery.viewPaddingOf(context).bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      heading,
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
                      onPressed: () => Navigator.of(context).pop(),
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
                sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  height: 1.7,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              AsbGiftCard(
                bookTitle: widget.gift.workTitle,
                author: widget.gift.workCreator,
                translator: widget.gift.workTranslator,
                coverUrl: _resolvedCover,
                recipientName: widget.gift.recipientName,
                senderName: widget.gift.senderName,
                message: widget.gift.message,
                giftCode: widget.gift.code,
                themeId: _themeId,
              ),
              if (_canSwitchTheme) ...[
                const SizedBox(height: 12),
                AsbGiftThemeSwatches(
                  selectedId: _themeId,
                  onSelected: _selectTheme,
                ),
              ],
              const SizedBox(height: 14),
              if (!widget.readOnly) ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _shareCard,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: const Color(0xFF100F0D),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: AsbSvgIcon(
                    AsbIcons.share,
                    size: 17,
                    color: const Color(0xFF100F0D),
                  ),
                  label: const Text(
                    'فرستادن کارت و متن هدیه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _downloadCard,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          side: BorderSide(color: palette.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.download_outlined, size: 17),
                        label: const Text(
                          'بارگیری تصویر کارت',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _copyCaption,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          side: BorderSide(color: palette.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _copied ? 'کپی شد' : 'کپی متن و لینک',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.onNew != null) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onNew!();
                      },
                      child: Text(
                        'ساخت هدیه‌ی تازه',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ] else ...[
                if (widget.onRedeem != null) ...[
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onRedeem!();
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
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _shareCard,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          side: BorderSide(color: palette.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: AsbSvgIcon(
                          AsbIcons.share,
                          size: 16,
                          color: palette.textPrimary,
                        ),
                        label: const Text(
                          'اشتراک‌گذاری کارت',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _downloadCard,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          side: BorderSide(color: palette.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.download_outlined, size: 17),
                        label: const Text(
                          'بارگیری تصویر کارت',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
