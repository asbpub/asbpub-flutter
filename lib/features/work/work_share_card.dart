import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/asb_image_cache.dart';
import '../../core/theme/asb_tokens.dart';

/// Builds the localized promotional sentence used by `54-work-share-card.js`.
String buildWorkShareSentence({
  required String title,
  required bool isPremium,
}) {
  final cleanTitle = title.trim();
  return isPremium
      ? '«$cleanTitle» را در نشر اسب بخوانید:'
      : '«$cleanTitle» را در نشر اسب رایگان بخوانید:';
}

/// Strips `?query` and `#fragment` from a canonical URL so shared links stay clean.
String cleanShareCanonicalUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return '';
  final parsed = Uri.tryParse(trimmed);
  if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
    return Uri(
      scheme: parsed.scheme,
      userInfo: parsed.userInfo,
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
      path: parsed.path,
    ).toString();
  }
  return trimmed.split('#').first.split('?').first.trim();
}

/// Builds the credit lines (`نوشته‌ی ...` and optional `ترجمه‌ی ...`).
List<String> _buildWorkShareCredits({
  String author = '',
  String translator = '',
}) {
  final lines = <String>[];
  final cleanAuthor = author.trim();
  final cleanTranslator = translator.trim();
  if (cleanAuthor.isNotEmpty) lines.add('نوشته‌ی $cleanAuthor');
  if (cleanTranslator.isNotEmpty) lines.add('ترجمه‌ی $cleanTranslator');
  return lines;
}

/// Builds the Telegram/X share text (`sentence\ncredits`) without URL.
String buildWorkShareLinkText({
  required String title,
  required bool isPremium,
  String author = '',
  String translator = '',
}) {
  final sentence = buildWorkShareSentence(title: title, isPremium: isPremium);
  final credits = _buildWorkShareCredits(author: author, translator: translator);
  return [sentence, ...credits].join('\n');
}

/// Builds the share-sheet text (`sentence\ncanonicalUrl\ncredits`) matching `54-work-share-card.js`.
String buildWorkShareCaption({
  required String title,
  required bool isPremium,
  required String canonicalUrl,
  String author = '',
  String translator = '',
}) {
  final sentence = buildWorkShareSentence(title: title, isPremium: isPremium);
  final cleanUrl = cleanShareCanonicalUrl(canonicalUrl);
  final credits = _buildWorkShareCredits(author: author, translator: translator);
  return [
    sentence,
    if (cleanUrl.isNotEmpty) cleanUrl,
    ...credits,
  ].join('\n');
}

/// Builds the PNG attachment filename (`asbpub-<slug>.png`).
String workShareFilename(String slug) {
  final cleanSlug = slug.trim();
  return 'asbpub-${cleanSlug.isNotEmpty ? cleanSlug : 'work'}.png';
}

/// Ports `asbpub/build.py:dominant_cover_color` to sample the cover's dominant hue.
///
/// Samples a uniform 64×64 grid, quantizes RGB channels into 32-step buckets,
/// and returns `#D49A00` whenever the top bucket does not beat the runner-up by
/// at least 1.5×.
Future<Color> dominantCoverColor(
  ui.Image image, {
  Color fallback = const Color(0xFFD49A00),
}) async {
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null || image.width <= 0 || image.height <= 0) {
      return fallback;
    }
    final bytes = byteData.buffer.asUint8List();
    final width = image.width;
    final height = image.height;
    final buckets = <int, int>{};

    const grid = 64;
    for (var gy = 0; gy < grid; gy++) {
      final y = ((gy + 0.5) * height / grid).floor().clamp(0, height - 1);
      final rowOffset = y * width;
      for (var gx = 0; gx < grid; gx++) {
        final x = ((gx + 0.5) * width / grid).floor().clamp(0, width - 1);
        final idx = (rowOffset + x) * 4;
        final qr = bytes[idx] >> 5;
        final qg = bytes[idx + 1] >> 5;
        final qb = bytes[idx + 2] >> 5;
        final key = (qr << 6) | (qg << 3) | qb;
        buckets[key] = (buckets[key] ?? 0) + 1;
      }
    }

    if (buckets.isEmpty) return fallback;
    final sorted = buckets.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.length >= 2 && sorted[0].value < 1.5 * sorted[1].value) {
      return fallback;
    }

    final bestKey = sorted[0].key;
    final qr = (bestKey >> 6) & 7;
    final qg = (bestKey >> 3) & 7;
    final qb = bestKey & 7;
    return Color.fromARGB(255, qr * 32 + 16, qg * 32 + 16, qb * 32 + 16);
  } catch (_) {
    return fallback;
  }
}

/// Renders the 1080×1080 Asb Publishing work/magazine share card PNG verbatim
/// from `asbpub/js/src/54-work-share-card.js`.
abstract final class WorkShareCardRenderer {
  static const double cardSize = 1080.0;
  static const double _topPad = 64.0;
  static const double _bandH = 100.0;
  static const double _bandPad = 56.0;
  static const double _horseSize = 58.0;
  static const double _textW = 860.0;

  static const Color _bg = Color(0xFF151515);
  static const Color _gold = Color(0xFFD49A00);
  static const Color _ink = Color(0xFF151515);
  static const Color _authorColor = Color(0xFFEDEDED);
  static const Color _translatorColor = Color(0xFF8F8F8F);
  static const Color _edge = Color(0x14FFFFFF);
  static const Color _panel = Color(0xFF1E1E1E);
  static const Color _back = Color(0xFF1D1D1D);
  static const Color _backEdge = Color(0x40D49A00);

  /// Exact horse path from `asbpub/js/src/54-work-share-card.js:40`.
  static const String _horseSvgPath =
      'M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 '
      '1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-'
      '13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 '
      '16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-'
      '1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 '
      '5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-'
      '9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 '
      '2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-'
      '56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 '
      '9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-'
      '7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-'
      '25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-'
      '175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 '
      '11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 '
      '20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-'
      '106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-'
      '51.5.1z';

  static const String _horseSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
      'viewBox="0 0 1024 1024"><path fill="#151515" d="$_horseSvgPath"/></svg>';

  /// Renders a PNG byte buffer for the work or magazine share card.
  static Future<Uint8List?> renderPng({
    required String title,
    String author = '',
    String translator = '',
    required bool isMagazine,
    ui.Image? coverImage,
    Color? glowColorOverride,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return null;

    final glowColor = (!isMagazine && coverImage != null)
        ? (glowColorOverride ?? await dominantCoverColor(coverImage))
        : _gold;

    PictureInfo? horsePicture;
    try {
      horsePicture = await vg.loadPicture(
        const SvgStringLoader(_horseSvg),
        null,
      );
    } catch (_) {
      horsePicture = null;
    }

    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, cardSize, cardSize),
      );

      // 1. Canvas background (#151515)
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, cardSize, cardSize),
        Paint()..color = _bg,
      );

      // 2. Gold footer band (y = 980..1080)
      const bandY = cardSize - _bandH;
      canvas.drawRect(
        const Rect.fromLTWH(0, bandY, cardSize, _bandH),
        Paint()..color = _gold,
      );

      if (horsePicture != null && horsePicture.size.width > 0) {
        canvas.save();
        canvas.translate(
          _bandPad,
          bandY + (_bandH - _horseSize) / 2,
        );
        canvas.scale(
          _horseSize / horsePicture.size.width,
          _horseSize / horsePicture.size.height,
        );
        canvas.drawPicture(horsePicture.picture);
        canvas.restore();
      }

      _drawFooterBandText(canvas, bandY);

      // 3. Main artwork / legacy magazine layout
      if (!isMagazine && coverImage != null) {
        _drawShowcasedCover(canvas, coverImage, bandY, glowColor);
      } else {
        _drawLegacyWorkAndText(
          canvas: canvas,
          img: coverImage,
          bandY: bandY,
          title: cleanTitle,
          author: author.trim(),
          translator: translator.trim(),
        );
      }

      final picture = recorder.endRecording();
      final outImage = await picture.toImage(
        cardSize.toInt(),
        cardSize.toInt(),
      );
      picture.dispose();
      try {
        final pngBytes = await outImage.toByteData(
          format: ui.ImageByteFormat.png,
        );
        return pngBytes?.buffer.asUint8List();
      } finally {
        outImage.dispose();
      }
    } finally {
      horsePicture?.picture.dispose();
    }
  }

  static void _drawFooterBandText(Canvas canvas, double bandY) {
    const footLabel = 'در نشر اسب بخوانید:';
    const domainLabel = 'asbpub.org';

    final footPainter = TextPainter(
      text: const TextSpan(
        text: footLabel,
        style: TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w400,
          fontSize: 25,
          color: _ink,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();

    final domainPainter = TextPainter(
      text: const TextSpan(
        text: domainLabel,
        style: TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w800,
          fontSize: 25,
          color: _ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final bandBase = bandY + _bandH / 2 + 25.0 * 0.36;
    final footTop = bandBase -
        footPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final footDx = cardSize - _bandPad - footPainter.width;
    footPainter.paint(canvas, Offset(footDx, footTop));

    final domainTop = bandBase -
        domainPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final domainDx = footDx - 10.0 - domainPainter.width;
    domainPainter.paint(canvas, Offset(domainDx, domainTop));
  }

  static void _drawShowcasedCover(
    Canvas canvas,
    ui.Image img,
    double bandY,
    Color glowColor,
  ) {
    const cx = cardSize / 2;
    final cy = bandY / 2 - 10.0;
    final contentRect = Rect.fromLTWH(0, 0, cardSize, bandY);

    // Radial ambient glow matching inner r=40..540
    canvas.drawRect(
      contentRect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy),
          540.0,
          <Color>[
            glowColor.withValues(alpha: 0.28),
            glowColor.withValues(alpha: 0.10),
            const Color(0x00151515),
          ],
          const <double>[40.0 / 540.0, 290.0 / 540.0, 1.0],
        ),
    );

    // Subtle radial vignette r=260..760
    canvas.drawRect(
      contentRect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy),
          760.0,
          const <Color>[
            Color(0x00000000),
            Color(0x61000000),
          ],
          const <double>[260.0 / 760.0, 1.0],
        ),
    );

    final nw = img.width.toDouble();
    final nh = img.height.toDouble();
    final wide = nw > nh * 1.08;
    final maxW = wide ? 860.0 : 585.0;
    final maxH = wide ? 610.0 : 775.0;
    final scale = math.min(maxW / nw, maxH / nh);
    final boxW = (nw * scale).roundToDouble();
    final boxH = (nh * scale).roundToDouble();
    final radius = wide ? 18.0 : 16.0;
    final halfW = boxW / 2;
    final halfH = boxH / 2;

    // 1. Soft tilted backing sheet
    canvas.save();
    canvas.translate(cx + 8.0, cy + 6.0);
    canvas.rotate((wide ? 1.8 : 2.2) * math.pi / 180.0);

    final backRect = RRect.fromLTRBR(
      -halfW,
      -halfH,
      halfW,
      halfH,
      Radius.circular(radius),
    );
    canvas.drawRRect(
      backRect.shift(const Offset(0, 18.0)),
      Paint()
        ..color = const Color(0x73000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18.0),
    );
    canvas.drawRRect(backRect, Paint()..color = _back);
    canvas.drawRRect(
      RRect.fromLTRBR(
        -halfW + 0.75,
        -halfH + 0.75,
        halfW - 0.75,
        halfH - 0.75,
        Radius.circular(radius),
      ),
      Paint()
        ..color = _backEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();

    // 2. Main tilted cover with dual drop shadow and crisp rim highlight
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-(wide ? 1.8 : 2.6) * math.pi / 180.0);

    final coverRRect = RRect.fromLTRBR(
      -halfW,
      -halfH,
      halfW,
      halfH,
      Radius.circular(radius),
    );
    canvas.drawRRect(
      coverRRect.shift(const Offset(12.0, 34.0)),
      Paint()
        ..color = const Color(0xB3000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 36.0),
    );
    canvas.drawRRect(
      coverRRect.shift(const Offset(4.0, 12.0)),
      Paint()
        ..color = const Color(0x7A000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11.0),
    );
    canvas.drawRRect(coverRRect, Paint()..color = _panel);

    canvas.save();
    canvas.clipRRect(coverRRect);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, nw, nh),
      Rect.fromLTRB(-halfW, -halfH, halfW, halfH),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    canvas.drawRRect(
      RRect.fromLTRBR(
        -halfW + 1.0,
        -halfH + 1.0,
        halfW - 1.0,
        halfH - 1.0,
        Radius.circular(radius),
      ),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-halfW, -halfH),
          Offset(halfW, halfH),
          const <Color>[
            Color(0x3DFFFFFF),
            Color(0x14FFFFFF),
            Color(0x08FFFFFF),
          ],
          const <double>[0.0, 0.45, 1.0],
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.restore();
  }

  static void _drawLegacyWorkAndText({
    required Canvas canvas,
    required ui.Image? img,
    required double bandY,
    required String title,
    required String author,
    required String translator,
  }) {
    var mediaBottom = _topPad;
    if (img != null && img.width > 0 && img.height > 0) {
      final wide = img.width > img.height;
      final boxW = wide ? 800.0 : 390.0;
      final boxH = wide ? 533.0 : 520.0;
      final boxR = wide ? 16.0 : 12.0;
      final x = (cardSize - boxW) / 2;
      final rrect = RRect.fromLTRBR(
        x,
        _topPad,
        x + boxW,
        _topPad + boxH,
        Radius.circular(boxR),
      );

      canvas.drawRRect(
        rrect.shift(const Offset(0, 22.0)),
        Paint()
          ..color = const Color(0x8C000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 25.0),
      );
      canvas.drawRRect(rrect, Paint()..color = _panel);

      canvas.save();
      canvas.clipRRect(rrect);
      final nw = img.width.toDouble();
      final nh = img.height.toDouble();
      final ratio = math.max(boxW / nw, boxH / nh);
      final dw = nw * ratio;
      final dh = nh * ratio;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, nw, nh),
        Rect.fromLTWH(
          x + (boxW - dw) / 2,
          _topPad + (boxH - dh) / 2,
          dw,
          dh,
        ),
        Paint()..filterQuality = FilterQuality.high,
      );
      canvas.restore();

      canvas.drawRRect(
        RRect.fromLTRBR(
          x + 0.5,
          _topPad + 0.5,
          x + boxW - 0.5,
          _topPad + boxH - 0.5,
          Radius.circular(boxR),
        ),
        Paint()
          ..color = _edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      mediaBottom = _topPad + boxH;
    }

    final quoted = '«$title»';
    var titleSize = 44.0;
    var titleLines = <String>[];
    TextStyle titleStyle(double sz) => TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w800,
          fontSize: sz,
          color: _gold,
        );

    do {
      titleLines = _breakLines(quoted, titleStyle(titleSize), _textW);
      if (titleLines.length <= 3) break;
      titleSize -= 4.0;
    } while (titleSize >= 34.0);

    if (titleLines.length > 3) {
      titleLines = titleLines.sublist(0, 3);
      titleLines[2] = _fitLine('${titleLines[2]} …', titleStyle(titleSize), _textW);
    }

    final rows = <_LegacyRow>[];
    for (final line in titleLines) {
      rows.add(
        _LegacyRow.text(
          text: line,
          style: titleStyle(titleSize),
          slotHeight: titleSize * 1.45,
          fontSize: titleSize,
        ),
      );
    }
    if (author.isNotEmpty) {
      rows.add(const _LegacyRow.gap(16.0));
      rows.add(
        _LegacyRow.text(
          text: 'نوشته‌ی $author',
          style: const TextStyle(
            fontFamily: AsbFonts.cardUi,
            fontWeight: FontWeight.w400,
            fontSize: 28,
            color: _authorColor,
          ),
          slotHeight: 28.0 * 1.6,
          fontSize: 28.0,
        ),
      );
    }
    if (translator.isNotEmpty) {
      rows.add(_LegacyRow.gap(author.isNotEmpty ? 2.0 : 16.0));
      rows.add(
        _LegacyRow.text(
          text: 'ترجمه‌ی $translator',
          style: const TextStyle(
            fontFamily: AsbFonts.cardUi,
            fontWeight: FontWeight.w400,
            fontSize: 22,
            color: _translatorColor,
          ),
          slotHeight: 22.0 * 1.6,
          fontSize: 22.0,
        ),
      );
    }

    final totalHeight = rows.fold<double>(
      0.0,
      (acc, r) => acc + (r.gap ?? r.slotHeight),
    );
    final areaTop = mediaBottom + 20.0;
    final areaBottom = bandY - 28.0;
    var y = areaTop + math.max(0.0, (areaBottom - areaTop - totalHeight) / 2);

    for (final row in rows) {
      if (row.gap != null) {
        y += row.gap!;
        continue;
      }
      final fitted = _fitLine(row.text, row.style, _textW);
      final tp = TextPainter(
        text: TextSpan(text: fitted, style: row.style),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout();
      final baseline =
          tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final dy = (y + row.slotHeight / 2 + row.fontSize * 0.36) - baseline;
      final dx = (cardSize - tp.width) / 2;
      tp.paint(canvas, Offset(dx, dy));
      y += row.slotHeight;
    }
  }

  static double _measureWidth(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  static String _fitLine(String text, TextStyle style, double maxW) {
    if (_measureWidth(text, style) <= maxW) return text;
    var trimmed = text;
    while (trimmed.length > 1 && _measureWidth('$trimmed…', style) > maxW) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return '${trimmed.trimRight()}…';
  }

  static List<String> _breakLines(String text, TextStyle style, double maxW) {
    final words =
        text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const <String>[];

    List<String> wrap(double limit) {
      final lines = <String>[];
      var line = '';
      for (final word in words) {
        final candidate = line.isEmpty ? word : '$line $word';
        if (line.isEmpty || _measureWidth(candidate, style) <= limit) {
          line = candidate;
        } else {
          lines.add(line);
          line = word;
        }
      }
      if (line.isNotEmpty) lines.add(line);
      return lines;
    }

    final first = wrap(maxW);
    if (first.length < 2) return first;
    var lo = maxW / first.length;
    var hi = maxW;
    for (var i = 0; i < 14; i++) {
      final mid = (lo + hi) / 2;
      if (wrap(mid).length > first.length) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return wrap(hi);
  }
}

class _LegacyRow {
  const _LegacyRow.gap(this.gap)
      : text = '',
        style = const TextStyle(),
        slotHeight = 0,
        fontSize = 0;

  const _LegacyRow.text({
    required this.text,
    required this.style,
    required this.slotHeight,
    required this.fontSize,
  }) : gap = null;

  final double? gap;
  final String text;
  final TextStyle style;
  final double slotHeight;
  final double fontSize;
}

/// Loads covers, writes temporary PNGs, and invokes native share for work cards.
abstract final class WorkShareCardService {
  static Future<Uint8List?> generateForWork({
    required String title,
    String author = '',
    String translator = '',
    required bool isMagazine,
    required String coverUrl,
  }) async {
    ImageStream? stream;
    ImageStreamListener? listener;
    ImageInfo? resolvedInfo;
    try {
      final cleanUrl = coverUrl.trim();
      if (cleanUrl.isNotEmpty) {
        final completer = Completer<ImageInfo?>();
        final provider = CachedNetworkImageProvider(
          cleanUrl,
          cacheManager: AsbImageCacheManager.instance,
        );
        stream = provider.resolve(ImageConfiguration.empty);
        listener = ImageStreamListener(
          (ImageInfo info, bool _) {
            if (!completer.isCompleted) {
              completer.complete(info);
            } else {
              info.dispose();
            }
          },
          onError: (_, _) {
            if (!completer.isCompleted) completer.complete(null);
          },
        );
        stream.addListener(listener);
        resolvedInfo = await completer.future.timeout(
          const Duration(seconds: 6),
          onTimeout: () => null,
        );
      }

      return await WorkShareCardRenderer.renderPng(
        title: title,
        author: author,
        translator: translator,
        isMagazine: isMagazine,
        coverImage: resolvedInfo?.image,
      );
    } catch (_) {
      return WorkShareCardRenderer.renderPng(
        title: title,
        author: author,
        translator: translator,
        isMagazine: isMagazine,
      );
    } finally {
      if (stream != null && listener != null) {
        stream.removeListener(listener);
      }
      resolvedInfo?.dispose();
    }
  }

  static Future<File> writeShareCardPng({
    required String slug,
    required Uint8List bytes,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, workShareFilename(slug)));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> shareWorkCardNative({
    required File pngFile,
    required String caption,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile(
            pngFile.path,
            mimeType: 'image/png',
            name: p.basename(pngFile.path),
          ),
        ],
        text: caption,
        title: 'نشر اسب',
      ),
    );
  }
}
