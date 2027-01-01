import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_desktop_share_helper.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_toast.dart';
import '../work/work_share_card.dart';

/// Exact horse vector (`1024×1024` viewBox) matching `asbpub/js/src/14-e-reader-engine.js:1961`.
const String _kShareHorsePathD =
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

/// Exact quote mark path (`viewBox="0 -960 960 960"`) matching `14-e-reader-engine.js:1962`.
const String _kShareQuotePathD =
    'm248-240 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t'
    '113-47q66 0 113 47t47 113q0 21-5.5 41T458-480L320-240h-72Zm360 0 94-162q'
    '-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t'
    '47 113q0 21-5.5 41T818-480L680-240h-72Z';

const String _kShareCloseSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round">'
    '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>'
    '</svg>';

/// Builds the exact quote-share caption matching `asbpub/js/src/14-e-reader-engine.js:2284-2339`.
String buildQuoteShareCaption({
  required String title,
  String author = '',
  String translator = '',
  String editor = '',
  required String canonicalUrl,
  bool isPremium = false,
  bool isUpcoming = false,
  int readingTimeMinutes = 0,
  String readingTimeText = '',
}) {
  final cleanTitle = title.trim();
  final cleanAuthor = author.trim();
  final cleanTranslator = translator.trim();
  final cleanEditor = editor.trim();
  final cleanUrl = cleanShareCanonicalUrl(canonicalUrl);

  final String readLine;
  if (isUpcoming) {
    readLine = 'در نشر اسب بخوانید:';
  } else if (isPremium) {
    readLine = 'بخشی از این اثر را می‌توانید رایگان در نشر اسب بخوانید:';
  } else {
    readLine = 'در نشر اسب رایگان بخوانید:';
  }

  final parts = <String>[];
  if (cleanTitle.isNotEmpty) {
    parts.add(
      cleanAuthor.isNotEmpty
          ? 'گزیده‌ای از «$cleanTitle» نوشته‌ی $cleanAuthor'
          : 'گزیده‌ای از «$cleanTitle»',
    );
  }
  final credits = <String>[
    if (cleanTranslator.isNotEmpty) 'ترجمه‌ی $cleanTranslator',
    if (cleanEditor.isNotEmpty) 'ویراسته‌ی $cleanEditor',
  ];
  if (credits.isNotEmpty) {
    parts.add(credits.join(' | '));
  }
  parts.add(readLine);

  var caption = parts.join('\n▪\n');
  if (cleanUrl.isNotEmpty) {
    caption += '\n$cleanUrl';
  }

  final rawRt = readingTimeText.trim();
  if (rawRt.isNotEmpty) {
    final rtLine = rawRt.startsWith('زمان مطالعه:') ? rawRt : 'زمان مطالعه: $rawRt';
    caption += '\n$rtLine';
  } else if (readingTimeMinutes > 0) {
    caption +=
        '\nزمان مطالعه: ${PersianUtils.toPersianDigits(readingTimeMinutes)} دقیقه';
  }

  return caption;
}

/// Exact 6 quote-card themes from `asbpub/css/src/21-reader-annotations.css:33-214`.
class QuoteCardThemeSpec {
  const QuoteCardThemeSpec({
    required this.id,
    required this.label,
    required this.sheetBg,
    required this.boxInk,
    required this.frame,
    required this.background,
    required this.textPrimary,
    required this.soft,
    required this.ink,
    required this.band,
    required this.rule,
    required this.mark,
    this.useMutedRule = false,
  });

  final String id;
  final String label;
  final Color sheetBg;
  final Color boxInk;
  final Color frame;
  final Color background; // --card-bg
  final Color textPrimary; // --card-ink
  final Color soft; // --card-soft
  final Color ink; // --card-muted (alias kept compatible with tests)
  final Color band; // --card-band
  final Color rule; // --card-rule
  final Color mark; // --card-mark
  final bool useMutedRule;

  static const all = [
    QuoteCardThemeSpec(
      id: 'light',
      label: 'روشن',
      sheetBg: Color(0xFFFBF8F0),
      boxInk: Color(0xFF787168),
      frame: Color(0xFFE8E2D4),
      background: Color(0xFFFCFAF5),
      textPrimary: Color(0xFF1B1915),
      soft: Color(0xFF443F37),
      ink: Color(0xFF787168),
      band: Color(0xFFF1ECE1),
      rule: Color(0x211B1915),
      mark: Color(0xFF857A6A),
    ),
    QuoteCardThemeSpec(
      id: 'sepia',
      label: 'کاغذی',
      sheetBg: Color(0xFFF0E6CF),
      boxInk: Color(0xFF6C6047),
      frame: Color(0xFFDFD0AF),
      background: Color(0xFFF5EBD5),
      textPrimary: Color(0xFF2A2217),
      soft: Color(0xFF4E4433),
      ink: Color(0xFF6C6047),
      band: Color(0xFFEADFC3),
      rule: Color(0x292A2217),
      mark: Color(0xFF7E6440),
    ),
    QuoteCardThemeSpec(
      id: 'dark',
      label: 'تیره',
      sheetBg: Color(0xFF1E1E1E),
      boxInk: Color(0xFF9A9488),
      frame: Color(0xFF1A1A1A),
      background: Color(0xFF0D0D0D),
      textPrimary: Color(0xFFF4F1EA),
      soft: Color(0xFFCFC9BE),
      ink: Color(0xFF9A9488),
      band: Color(0xFF181818),
      rule: Color(0x2BF4F1EA),
      mark: Color(0xFFF4F1EA),
      useMutedRule: true,
    ),
    QuoteCardThemeSpec(
      id: 'gold',
      label: 'طلایی',
      sheetBg: Color(0xFFF8E09A),
      boxInk: Color(0xFF5C4708),
      frame: Color(0xFFE2B53A),
      background: Color(0xFFF8E09A),
      textPrimary: Color(0xFF2A1F00),
      soft: Color(0xFF4A3A08),
      ink: Color(0xFF5C4708),
      band: Color(0xFFF0CF6C),
      rule: Color(0x292A1F00),
      mark: Color(0xFF8A5E00),
    ),
    QuoteCardThemeSpec(
      id: 'rose',
      label: 'گلبهی',
      sheetBg: Color(0xFFFBE9E7),
      boxInk: Color(0xFF7A4B4B),
      frame: Color(0xFFEBC3C3),
      background: Color(0xFFFBE9E7),
      textPrimary: Color(0xFF2B1111),
      soft: Color(0xFF4F2B2B),
      ink: Color(0xFF7A4B4B),
      band: Color(0xFFF4D3D0),
      rule: Color(0x262B1111),
      mark: Color(0xFFC93C3C),
    ),
    QuoteCardThemeSpec(
      id: 'sky',
      label: 'آبی',
      sheetBg: Color(0xFFE6F3FA),
      boxInk: Color(0xFF46677B),
      frame: Color(0xFFBFDDEE),
      background: Color(0xFFE6F3FA),
      textPrimary: Color(0xFF0F2330),
      soft: Color(0xFF2C4757),
      ink: Color(0xFF46677B),
      band: Color(0xFFCFE7F4),
      rule: Color(0x260F2330),
      mark: Color(0xFF1F8FC4),
    ),
  ];

  static QuoteCardThemeSpec byId(String id) {
    for (final spec in all) {
      if (spec.id == id) return spec;
    }
    return all.first;
  }
}

class QuoteStyledRun {
  const QuoteStyledRun({
    required this.text,
    this.bold = false,
    this.italic = false,
  });

  final String text;
  final bool bold;
  final bool italic;
}

/// Pure vector & Canvas renderer for `400×560` quote cards (`1200×1680` at 3× export),
/// matching `asbpub/js/src/14-e-reader-engine.js:1980-2251` pixel-for-pixel.
abstract final class QuoteCardRenderer {
  static const double cardW = 400.0;
  static const double cardH = 560.0;
  static const double exportScale = 3.0; // 1200x1680

  static double leadingForSize(double px) =>
      px >= 25 ? 1.60 : px >= 21 ? 1.70 : px >= 18 ? 1.78 : 1.86;

  static String _hexRgb(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  static Future<PictureInfo?> loadHorseVector(Color color) async {
    try {
      final svg =
          '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
          'viewBox="0 0 1024 1024"><path fill="${_hexRgb(color)}" d="$_kShareHorsePathD"/></svg>';
      return await vg.loadPicture(SvgStringLoader(svg), null);
    } catch (_) {
      return null;
    }
  }

  static Future<PictureInfo?> loadQuoteVector(Color color) async {
    try {
      final svg =
          '<svg xmlns="http://www.w3.org/2000/svg" width="960" height="960" '
          'viewBox="0 -960 960 960"><path fill="${_hexRgb(color)}" d="$_kShareQuotePathD"/></svg>';
      return await vg.loadPicture(SvgStringLoader(svg), null);
    } catch (_) {
      return null;
    }
  }

  static TextSpan buildStyledQuoteSpan({
    required String quote,
    List<List<QuoteStyledRun>>? styledParagraphs,
    required TextStyle baseStyle,
  }) {
    final paras = styledParagraphs;
    if (paras == null || paras.isEmpty) {
      return TextSpan(text: quote, style: baseStyle);
    }
    final children = <InlineSpan>[];
    for (var pIdx = 0; pIdx < paras.length; pIdx++) {
      if (pIdx > 0) {
        children.add(TextSpan(text: '\n', style: baseStyle));
      }
      for (final run in paras[pIdx]) {
        children.add(
          TextSpan(
            text: run.text,
            style: baseStyle.copyWith(
              fontWeight: run.bold ? FontWeight.w700 : FontWeight.w400,
              fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        );
      }
    }
    return TextSpan(style: baseStyle, children: children);
  }

  static void paintCard({
    required Canvas canvas,
    required Size size,
    required String quote,
    List<List<QuoteStyledRun>>? styledParagraphs,
    required String bookTitle,
    required String author,
    required QuoteCardThemeSpec theme,
    PictureInfo? horsePicture,
    PictureInfo? quotePicture,
  }) {
    canvas.save();
    canvas.scale(size.width / cardW, size.height / cardH);

    // 1. Pre-measure footer band height (bandW = 374, bandTextW = 330)
    const bandW = cardW - 26.0;
    const bandTextW = bandW - 44.0;
    final cleanAuthor = author.trim();
    final quotedTitle = '«${bookTitle.trim()}»';

    var authorPx = 13.0;
    var titlePx = 12.5;
    late TextPainter authorTp;
    late TextPainter titleTp;
    double computeBandHeight() {
      if (cleanAuthor.isNotEmpty) {
        authorTp = TextPainter(
          text: TextSpan(
            text: cleanAuthor,
            style: TextStyle(
              fontFamily: AsbFonts.cardUi,
              fontWeight: FontWeight.w600,
              fontSize: authorPx,
              height: 1.35,
              color: theme.textPrimary,
            ),
          ),
          strutStyle: StrutStyle(
            fontFamily: AsbFonts.cardUi,
            fontSize: authorPx,
            height: 1.35,
            forceStrutHeight: true,
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        )..layout(minWidth: bandTextW, maxWidth: bandTextW);
      } else {
        authorTp = TextPainter(textDirection: TextDirection.rtl);
      }
      titleTp = TextPainter(
        text: TextSpan(
          text: quotedTitle,
          style: TextStyle(
            fontFamily: AsbFonts.cardUi,
            fontWeight: FontWeight.w400,
            fontSize: titlePx,
            height: 1.35,
            color: theme.ink,
          ),
        ),
        strutStyle: StrutStyle(
          fontFamily: AsbFonts.cardUi,
          fontSize: titlePx,
          height: 1.35,
          forceStrutHeight: true,
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(minWidth: bandTextW, maxWidth: bandTextW);

      final authorH = cleanAuthor.isNotEmpty ? (authorTp.height + 5 + 1 + 5) : 0.0;
      return 1.0 + 11.0 + authorH + titleTp.height + 13.0;
    }

    var bandH = computeBandHeight();
    while (bandH > 492.0 && authorPx > 8.0) {
      authorPx -= 0.5;
      titlePx -= 0.5;
      bandH = computeBandHeight();
    }
    final bandTop = 548.0 - bandH;

    // 2. Fit quote text into exact (328 x availH) region matching 14-e-reader-engine.js:2160-2172
    const quoteTop = 97.0;
    const maxQuoteW = 328.0;
    final availH = math.max(24.0, (bandTop - 24.0) - quoteTop);

    TextPainter layoutQuote(double fontSize, double lead) {
      final baseStyle = TextStyle(
        fontFamily: AsbFonts.cardUi,
        fontWeight: FontWeight.w400,
        fontSize: fontSize,
        height: lead,
        color: theme.textPrimary,
      );
      return TextPainter(
        text: buildStyledQuoteSpan(
          quote: quote,
          styledParagraphs: styledParagraphs,
          baseStyle: baseStyle,
        ),
        strutStyle: StrutStyle(
          fontFamily: AsbFonts.cardUi,
          fontSize: fontSize,
          height: lead,
          forceStrutHeight: true,
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.start,
      )..layout(minWidth: maxQuoteW, maxWidth: maxQuoteW);
    }

    var px = 30.0;
    var lead = leadingForSize(px);
    var quoteTp = layoutQuote(px, lead);

    while (quoteTp.height > availH + 0.5 && px > 15.0) {
      px -= 0.5;
      lead = leadingForSize(px);
      quoteTp = layoutQuote(px, lead);
    }
    while (quoteTp.height > availH + 0.5 && px > 13.0) {
      px -= 0.5;
      lead = leadingForSize(px);
      quoteTp = layoutQuote(px, lead);
    }
    while (quoteTp.height > availH + 0.5 && lead > 1.40) {
      lead -= 0.03;
      quoteTp = layoutQuote(px, lead);
    }
    while (quoteTp.height > availH + 0.5 && px > 9.0) {
      px -= 0.5;
      lead = leadingForSize(px);
      quoteTp = layoutQuote(px, lead);
    }
    while (quoteTp.height > availH + 0.5 && lead > 1.20) {
      lead -= 0.03;
      quoteTp = layoutQuote(px, lead);
    }

    // 3. Paint card frame, inner background, clipped footer band, then clean 1px border ON TOP
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, cardW, cardH),
      Paint()..color = theme.frame,
    );
    final innerRRect = RRect.fromLTRBR(
      12.0,
      12.0,
      cardW - 12.0,
      cardH - 12.0,
      const Radius.circular(12.0),
    );
    canvas.save();
    canvas.clipRRect(innerRRect);
    canvas.drawRect(
      const Rect.fromLTWH(12.0, 12.0, cardW - 24.0, cardH - 24.0),
      Paint()..color = theme.background,
    );
    canvas.drawRect(
      Rect.fromLTWH(12.0, bandTop, cardW - 24.0, cardH - 12.0 - bandTop),
      Paint()..color = theme.band,
    );
    canvas.drawRect(
      Rect.fromLTWH(13.0, bandTop, bandW, 1.0),
      Paint()..color = theme.rule,
    );
    canvas.restore();

    canvas.drawRRect(
      innerRRect,
      Paint()
        ..color = theme.rule
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 4. Top row: horse logo at (35, 33) 40x40; quote mark at (325, 27) 40x40
    if (horsePicture != null && horsePicture.size.width > 0) {
      canvas.save();
      canvas.translate(35.0, 33.0);
      canvas.scale(40.0 / horsePicture.size.width, 40.0 / horsePicture.size.height);
      canvas.drawPicture(horsePicture.picture);
      canvas.restore();
    }
    if (quotePicture != null && quotePicture.size.width > 0) {
      canvas.save();
      canvas.translate(325.0, 27.0);
      canvas.scale(40.0 / quotePicture.size.width, 40.0 / quotePicture.size.height);
      canvas.drawPicture(quotePicture.picture);
      canvas.restore();
    }

    // 5. Quote prose centered vertically in availH, anchored right edge at x=365 (37 + 328)
    final qy = quoteTop + math.max(0.0, (availH - quoteTp.height) / 2.0);
    quoteTp.paint(canvas, Offset(37.0, qy));

    // 6. Footer band contents: author -> separator -> book title
    const bandCX = 13.0 + bandW / 2.0;
    var by = bandTop + 1.0 + 11.0;
    if (cleanAuthor.isNotEmpty) {
      authorTp.paint(canvas, Offset(bandCX - bandTextW / 2.0, by));
      by += authorTp.height + 5.0;
      final sepColor = theme.useMutedRule
          ? theme.ink.withValues(alpha: 0.55)
          : theme.mark;
      canvas.drawRect(
        Rect.fromLTWH(bandCX - 23.0, by, 46.0, theme.useMutedRule ? 1.0 : 2.0),
        Paint()..color = sepColor,
      );
      by += 1.0 + 5.0;
    }
    titleTp.paint(canvas, Offset(bandCX - bandTextW / 2.0, by));

    canvas.restore();
  }

  /// Renders a razor-sharp `1200×1680` PNG byte buffer matching Website export scale `3.0`.
  static Future<Uint8List?> renderPng({
    required String quote,
    List<List<QuoteStyledRun>>? styledParagraphs,
    required String bookTitle,
    String author = '',
    required QuoteCardThemeSpec theme,
  }) async {
    PictureInfo? horsePic;
    PictureInfo? quotePic;
    try {
      horsePic = await loadHorseVector(theme.mark);
      quotePic = await loadQuoteVector(theme.mark);

      final outW = (cardW * exportScale).toInt();
      final outH = (cardH * exportScale).toInt();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      );
      paintCard(
        canvas: canvas,
        size: Size(outW.toDouble(), outH.toDouble()),
        quote: quote,
        styledParagraphs: styledParagraphs,
        bookTitle: bookTitle,
        author: author,
        theme: theme,
        horsePicture: horsePic,
        quotePicture: quotePic,
      );
      final pic = recorder.endRecording();
      final img = await pic.toImage(outW, outH);
      pic.dispose();
      try {
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        return data?.buffer.asUint8List();
      } finally {
        img.dispose();
      }
    } finally {
      horsePic?.picture.dispose();
      quotePic?.picture.dispose();
    }
  }

  static Future<
      ({Uint8List pngBytes, Uint8List rgbaBytes, int width, int height})?>
      renderImagePayloads({
    required String quote,
    List<List<QuoteStyledRun>>? styledParagraphs,
    required String bookTitle,
    String author = '',
    required QuoteCardThemeSpec theme,
  }) async {
    PictureInfo? horsePic;
    PictureInfo? quotePic;
    try {
      horsePic = await loadHorseVector(theme.mark);
      quotePic = await loadQuoteVector(theme.mark);

      final outW = (cardW * exportScale).toInt();
      final outH = (cardH * exportScale).toInt();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      );
      paintCard(
        canvas: canvas,
        size: Size(outW.toDouble(), outH.toDouble()),
        quote: quote,
        styledParagraphs: styledParagraphs,
        bookTitle: bookTitle,
        author: author,
        theme: theme,
        horsePicture: horsePic,
        quotePicture: quotePic,
      );
      final pic = recorder.endRecording();
      final img = await pic.toImage(outW, outH);
      pic.dispose();
      try {
        final pngData = await img.toByteData(format: ui.ImageByteFormat.png);
        final rgbaData =
            await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (pngData == null || rgbaData == null) return null;
        return (
          pngBytes: pngData.buffer.asUint8List(),
          rgbaBytes: rgbaData.buffer.asUint8List(),
          width: outW,
          height: outH,
        );
      } finally {
        img.dispose();
      }
    } finally {
      horsePic?.picture.dispose();
      quotePic?.picture.dispose();
    }
  }
}

/// Opens [sheet] inside a centered dialog on Windows/macOS/Linux so the card,
/// swatches, and buttons never clip behind the taskbar.
Future<void> showAsbQuoteCardDesktopDialog(
  BuildContext context,
  QuoteCardSheet sheet,
) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (ctx) {
      final maxH = MediaQuery.sizeOf(ctx).height * 0.90;
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 440, maxHeight: maxH),
          child: sheet,
        ),
      );
    },
  );
}

class _QuoteCardPainter extends CustomPainter {
  const _QuoteCardPainter({
    required this.quote,
    this.styledParagraphs,
    required this.bookTitle,
    required this.author,
    required this.theme,
    this.horsePicture,
    this.quotePicture,
  });

  final String quote;
  final List<List<QuoteStyledRun>>? styledParagraphs;
  final String bookTitle;
  final String author;
  final QuoteCardThemeSpec theme;
  final PictureInfo? horsePicture;
  final PictureInfo? quotePicture;

  @override
  void paint(Canvas canvas, Size size) {
    QuoteCardRenderer.paintCard(
      canvas: canvas,
      size: size,
      quote: quote,
      styledParagraphs: styledParagraphs,
      bookTitle: bookTitle,
      author: author,
      theme: theme,
      horsePicture: horsePicture,
      quotePicture: quotePicture,
    );
  }

  @override
  bool shouldRepaint(covariant _QuoteCardPainter oldDelegate) =>
      oldDelegate.quote != quote ||
      oldDelegate.styledParagraphs != styledParagraphs ||
      oldDelegate.bookTitle != bookTitle ||
      oldDelegate.author != author ||
      oldDelegate.theme != theme ||
      oldDelegate.horsePicture != horsePicture ||
      oldDelegate.quotePicture != quotePicture;
}

class QuoteCardSheet extends StatefulWidget {
  const QuoteCardSheet({
    super.key,
    required this.quote,
    required this.bookTitle,
    this.author = '',
    this.translator = '',
    this.editor = '',
    this.canonicalUrl = '',
    this.isPremium = false,
    this.isUpcoming = false,
    this.readingTimeMinutes = 0,
    this.readingTimeText = '',
    this.fontFamily = AsbFonts.cardUi,
    this.initialThemeId = 'light',
    this.styledParagraphs,
  });

  final String quote;
  final String bookTitle;
  final String author;
  final String translator;
  final String editor;
  final String canonicalUrl;
  final bool isPremium;
  final bool isUpcoming;
  final int readingTimeMinutes;
  final String readingTimeText;
  final String fontFamily;
  final String initialThemeId;
  final List<List<QuoteStyledRun>>? styledParagraphs;

  @override
  State<QuoteCardSheet> createState() => _QuoteCardSheetState();
}

class _QuoteCardSheetState extends State<QuoteCardSheet> {
  late QuoteCardThemeSpec _theme;
  PictureInfo? _horsePic;
  PictureInfo? _quotePic;
  int _vectorEpoch = 0;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _theme = QuoteCardThemeSpec.byId(widget.initialThemeId);
    _reloadVectors(_theme.mark);
  }

  Future<void> _reloadVectors(Color markColor) async {
    final epoch = ++_vectorEpoch;
    final h = await QuoteCardRenderer.loadHorseVector(markColor);
    final q = await QuoteCardRenderer.loadQuoteVector(markColor);
    if (!mounted || epoch != _vectorEpoch) {
      h?.picture.dispose();
      q?.picture.dispose();
      return;
    }
    final oldH = _horsePic;
    final oldQ = _quotePic;
    setState(() {
      _horsePic = h;
      _quotePic = q;
    });
    oldH?.picture.dispose();
    oldQ?.picture.dispose();
  }

  @override
  void dispose() {
    _vectorEpoch++;
    _horsePic?.picture.dispose();
    _quotePic?.picture.dispose();
    super.dispose();
  }

  void _selectTheme(QuoteCardThemeSpec spec) {
    if (_theme.id == spec.id) return;
    setState(() => _theme = spec);
    _reloadVectors(spec.mark);
  }

  String _buildCaption() => buildQuoteShareCaption(
        title: widget.bookTitle,
        author: widget.author,
        translator: widget.translator,
        editor: widget.editor,
        canonicalUrl: widget.canonicalUrl,
        isPremium: widget.isPremium,
        isUpcoming: widget.isUpcoming,
        readingTimeMinutes: widget.readingTimeMinutes,
        readingTimeText: widget.readingTimeText,
      );

  Future<void> _copyCardImageDesktop() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final payload = await QuoteCardRenderer.renderImagePayloads(
        quote: widget.quote,
        styledParagraphs: widget.styledParagraphs,
        bookTitle: widget.bookTitle,
        author: widget.author,
        theme: _theme,
      );
      if (payload == null) return;
      final ok = await DesktopWindowControls.copyImageToClipboard(
        pngBytes: payload.pngBytes,
        rgbaBytes: payload.rgbaBytes,
        width: payload.width,
        height: payload.height,
      );
      if (mounted) {
        showAsbToast(
          context,
          ok
              ? 'تصویر کارت کپی شد؛ اکنون می‌توانید آن را در تلگرام، واتساپ یا هر برنامه‌ی دیگری جای‌گذاری کنید.'
              : 'کپی تصویر انجام نشد. از گزینه‌ی ذخیره‌ی تصویر استفاده کنید.',
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _saveCardDesktop() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final pngBytes = await QuoteCardRenderer.renderPng(
        quote: widget.quote,
        styledParagraphs: widget.styledParagraphs,
        bookTitle: widget.bookTitle,
        author: widget.author,
        theme: _theme,
      );
      if (pngBytes == null || pngBytes.isEmpty) return;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final file = await saveBytesToDownloads(pngBytes, 'asb-quote-$ts.png');
      if (mounted) {
        showAsbToast(context, 'تصویر کارت در پوشه‌ی بارگیری‌ها ذخیره شد.');
      }
      await revealFileInExplorer(file.path);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copyQuoteDesktop() async {
    final text = '«${widget.quote}»\n\n${_buildCaption()}';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showAsbToast(context, 'متن نقل‌قول کپی شد.');
    }
  }

  String _desktopShareBodyWithoutUrl() {
    final raw = '«${widget.quote}»\n\n${_buildCaption()}';
    return stripDuplicateUrlFromShareText(raw, widget.canonicalUrl);
  }

  Future<void> _sendTelegramDesktop() async {
    final cleanUrl = widget.canonicalUrl.trim();
    final encodedUrl = Uri.encodeComponent(cleanUrl);
    final encodedText = Uri.encodeComponent(_desktopShareBodyWithoutUrl());
    await launchUrl(
      Uri.parse('https://t.me/share/url?url=$encodedUrl&text=$encodedText'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _sendWhatsAppDesktop() async {
    final cleanUrl = widget.canonicalUrl.trim();
    final body = _desktopShareBodyWithoutUrl();
    final waText = Uri.encodeComponent(
      cleanUrl.isNotEmpty ? '$body\n$cleanUrl' : body,
    );
    await launchUrl(
      Uri.parse('https://wa.me/?text=$waText'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _sendXDesktop() async {
    final cleanUrl = widget.canonicalUrl.trim();
    final encodedUrl = Uri.encodeComponent(cleanUrl);
    final encodedText = Uri.encodeComponent(_desktopShareBodyWithoutUrl());
    await launchUrl(
      Uri.parse('https://x.com/intent/tweet?text=$encodedText&url=$encodedUrl'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _sharePng() async {
    setState(() => _sharing = true);
    try {
      final pngBytes = await QuoteCardRenderer.renderPng(
        quote: widget.quote,
        styledParagraphs: widget.styledParagraphs,
        bookTitle: widget.bookTitle,
        author: widget.author,
        theme: _theme,
      );
      if (pngBytes == null || pngBytes.isEmpty) return;

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/asb-quote.png');
      await file.writeAsBytes(pngBytes, flush: true);

      final caption = buildQuoteShareCaption(
        title: widget.bookTitle,
        author: widget.author,
        translator: widget.translator,
        editor: widget.editor,
        canonicalUrl: widget.canonicalUrl,
        isPremium: widget.isPremium,
        isUpcoming: widget.isUpcoming,
        readingTimeMinutes: widget.readingTimeMinutes,
        readingTimeText: widget.readingTimeText,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: caption,
          title: 'نشر اسب',
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaH = MediaQuery.sizeOf(context).height;
    final cardMaxW = isDesktopNative
        ? math.min(340.0, (mediaH * 0.46) * (400 / 560))
        : math.min(400.0, (mediaH * 0.56) * (400 / 560));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(
        18,
        isDesktopNative ? 12 : 10,
        18,
        isDesktopNative
            ? 16
            : math.max(MediaQuery.paddingOf(context).bottom, 12) + 14,
      ),
      decoration: BoxDecoration(
        color: _theme.sheetBg,
        borderRadius: isDesktopNative
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(22)),
        border: isDesktopNative
            ? Border.all(color: _theme.boxInk.withValues(alpha: 0.14))
            : null,
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isDesktopNative)
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: _theme.boxInk.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              Row(
                children: [
                  const Spacer(),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => Navigator.of(context).pop(),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: SvgPicture.string(
                            _kShareCloseSvg,
                            width: 19,
                            height: 19,
                            colorFilter: ColorFilter.mode(
                              _theme.boxInk,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cardMaxW),
                child: Semantics(
                  label: '${widget.quote} — «${widget.bookTitle}» ${widget.author}',
                  child: AspectRatio(
                    aspectRatio: 400 / 560,
                    child: CustomPaint(
                      painter: _QuoteCardPainter(
                        quote: widget.quote,
                        styledParagraphs: widget.styledParagraphs,
                        bookTitle: widget.bookTitle,
                        author: widget.author,
                        theme: _theme,
                        horsePicture: _horsePic,
                        quotePicture: _quotePic,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final spec in QuoteCardThemeSpec.all) ...[
                    _TwoToneCardSwatch(
                      spec: spec,
                      selected: _theme.id == spec.id,
                      onTap: () => _selectTheme(spec),
                    ),
                    if (spec != QuoteCardThemeSpec.all.last)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              if (isDesktopNative) ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _sharing ? null : _copyCardImageDesktop,
                        style: FilledButton.styleFrom(
                          backgroundColor: AsbColors.ochre,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        icon: const AsbSvgIcon(
                          AsbIcons.copy,
                          size: 16,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'کپی تصویر کارت',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _sharing ? null : _saveCardDesktop,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _theme.boxInk,
                          side: BorderSide(
                            color: _theme.boxInk.withValues(alpha: 0.28),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        icon: Icon(
                          Icons.download_rounded,
                          size: 17,
                          color: _theme.boxInk,
                        ),
                        label: Text(
                          'ذخیره‌ی تصویر',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _theme.boxInk,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _DesktopQuoteCompactAction(
                        label: 'کپی متن',
                        svgIcon: AsbIcons.copy,
                        color: _theme.boxInk,
                        onTap: _copyQuoteDesktop,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _DesktopQuoteCompactAction(
                        label: 'تلگرام',
                        svgIcon: AsbIcons.telegram,
                        color: _theme.boxInk,
                        onTap: _sendTelegramDesktop,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _DesktopQuoteCompactAction(
                        label: 'واتساپ',
                        svgIcon: AsbIcons.whatsapp,
                        color: _theme.boxInk,
                        onTap: _sendWhatsAppDesktop,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _DesktopQuoteCompactAction(
                        label: 'ایکس',
                        svgIcon: AsbIcons.xTwitter,
                        color: _theme.boxInk,
                        onTap: _sendXDesktop,
                      ),
                    ),
                  ],
                ),
              ] else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _sharing ? null : _sharePng,
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'اشتراک‌گذاری',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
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

class _TwoToneCardSwatch extends StatelessWidget {
  const _TwoToneCardSwatch({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final QuoteCardThemeSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: spec.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AsbColors.ochre : Colors.transparent,
                width: 2,
              ),
            ),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: spec.background,
                shape: BoxShape.circle,
                border: Border.all(color: spec.frame, width: 5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2E000000),
                    spreadRadius: 1,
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

class _DesktopQuoteCompactAction extends StatelessWidget {
  const _DesktopQuoteCompactAction({
    required this.label,
    required this.svgIcon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String svgIcon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.24)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(svgIcon, size: 13.5, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    color: color,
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
