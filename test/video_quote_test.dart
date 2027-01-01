import 'dart:ui' as ui;

import 'package:asbpub_app/features/home/widgets/free_week_widgets.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/video_quote_engine.dart';
import 'package:asbpub_app/features/reader/video_quote_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('video_quote_engine pure helpers', () {
    test('splitVideoQuoteIntoSlides handles empty, single slide, multi-slide, and >600 chars', () {
      final empty = splitVideoQuoteIntoSlides('   \n  ');
      expect(empty.error, 'empty');
      expect(empty.slides, isEmpty);

      final single = splitVideoQuoteIntoSlides('جهان پر از داستان‌هایی است که هنوز گفته نشده‌اند.');
      expect(single.error, isNull);
      expect(single.slides.length, 1);
      expect(single.slides.first.duration, 9.0);
      expect(single.outroStart, 9.0);
      expect(single.totalDuration, 12.0);

      final twoSlideText = List.filled(
        6,
        'در آسمانی صاف می‌توان تا فیها خالدون توطئه را دید و از هر گوشه‌ی اتاق خبری تازه شنید.',
      ).join(' ');
      final multi = splitVideoQuoteIntoSlides(twoSlideText);
      expect(multi.error, isNull);
      expect(multi.slides.length, inInclusiveRange(2, 3));
      expect(multi.outroDuration, kVideoQuoteOutroSec);
      expect(multi.totalDuration, closeTo(multi.outroStart + kVideoQuoteOutroSec, 0.001));

      final tooLong = splitVideoQuoteIntoSlides('الف' * (kVideoQuoteMaxChars + 5));
      expect(tooLong.error, 'too_long');
      expect(tooLong.maxChars, kVideoQuoteMaxChars);
    });

    test('buildVideoQuoteFilename formats slug and paragraph cleanly', () {
      expect(
        buildVideoQuoteFilename('main/novel/mohsin-hamid/exit-west', 537),
        'asb-exit-west-p537.mp4',
      );
      expect(
        buildVideoQuoteFilename('short-story/wikihistory/', 0),
        'asb-wikihistory.mp4',
      );
      expect(
        buildVideoQuoteFilename('', 0, 'MP4'),
        'asb-quote-video.mp4',
      );
    });

    test('computeVideoTimelineAlphas keeps frame 0 clean and avoids outro overlap', () {
      final plan = splitVideoQuoteIntoSlides('یک جمله‌ی کوتاه برای بررسی زمان‌بندی.');
      final t0 = computeVideoTimelineAlphas(plan, 0.0);
      expect(t0.chromeAlpha, 0.0);
      expect(t0.outroAlpha, 0.0);

      final tMid = computeVideoTimelineAlphas(plan, 3.0);
      expect(tMid.chromeAlpha, 1.0);
      expect(tMid.slideAlphas.first, 1.0);
      expect(tMid.outroAlpha, 0.0);

      // At outroStart, chrome & last slide are already completely faded out (0.0)
      final tOutroStart = computeVideoTimelineAlphas(plan, plan.outroStart);
      expect(tOutroStart.chromeAlpha, 0.0);
      expect(tOutroStart.slideAlphas.last, 0.0);
      expect(tOutroStart.outroAlpha, 0.0);

      // Inside outro, only outro is visible
      final tOutro = computeVideoTimelineAlphas(plan, plan.outroStart + 1.2);
      expect(tOutro.chromeAlpha, 0.0);
      expect(tOutro.slideAlphas.last, 0.0);
      expect(tOutro.outroAlpha, 1.0);
    });

    test('sampleVideoCoverAccentFromRgba returns valid base/mark and 5 mist colors', () {
      final pixels = Uint8List(24 * 36 * 4);
      for (var i = 0; i < pixels.length; i += 4) {
        pixels[i] = 190;
        pixels[i + 1] = 120;
        pixels[i + 2] = 45;
        pixels[i + 3] = 255;
      }
      final accent = sampleVideoCoverAccentFromRgba(pixels, 24, 36);
      expect(accent, isNotNull);
      expect(accent!.mistColors.length, 5);
    });

    test('paintVideoQuoteFrame renders aura and mist modes cleanly across dark/light presets', () {
      final plan = splitVideoQuoteIntoSlides('آزمایش ترسیم فریم مخملی و مه‌آلود روی بوم.');
      final layout = computeVideoQuoteLayout(plan);
      for (final mode in VideoQuoteBgStyle.values) {
        for (final preset in [kVideoQuoteAuras.first, kVideoQuoteAuras.last]) {
          final style = resolveVideoQuoteStyle(selectedColorId: preset.id);
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 360, 640));
          paintVideoQuoteFrame(
            canvas: canvas,
            size: const Size(360, 640),
            plan: plan,
            layout: layout,
            sec: 2.5,
            bgStyle: mode,
            style: style,
            bookTitle: 'خروجی غربی',
            author: 'محسن حمید',
          );
          final pic = recorder.endRecording();
          pic.dispose();
        }
      }
    });
  });

  group('VideoQuoteSheet and chooser widgets', () {
    testWidgets('QuoteShareChooser routes to image and video quote options', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAsbQuoteShareChooser(
                  context,
                  imageSheet: const QuoteCardSheet(
                    quote: 'جمله‌ای آزمایشی',
                    bookTitle: 'نام اثر',
                  ),
                  quote: 'جمله‌ای آزمایشی برای اشتراک ویدئویی.',
                  bookTitle: 'نام اثر',
                  author: 'نویسنده',
                  initialThemeId: 'dark',
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      expect(find.text('اشتراک‌گذاری گزیده'), findsOneWidget);
      expect(find.text('نقل‌قول تصویری'), findsOneWidget);
      expect(find.text('نقل‌قول ویدئویی'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('chooser_video_quote')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(VideoQuoteSheet), findsOneWidget);
      expect(find.text('مخملی'), findsOneWidget);
      expect(find.text('مه‌آلود'), findsOneWidget);
      expect(find.text('۱ از ۷'), findsOneWidget);
    });

    testWidgets('VideoQuoteSheet toggles style, play/pause, swatches, stepper, and copies caption', (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final plan = splitVideoQuoteIntoSlides('متن تستی کوتاه برای استودیوی ویدئویی.');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VideoQuoteSheet(
                quote: 'متن تستی کوتاه برای استودیوی ویدئویی.',
                plan: plan,
                bookTitle: 'اپیکاک',
                author: 'کورت وانه‌گات',
                translator: 'امیرمحمد شیرازیان',
                canonicalUrl: 'https://www.asbpub.org/main/short-story/single/kurt-vonnegut/epicac/',
                initialThemeId: 'sepia',
              ),
            ),
          ),
        ),
      );

      expect(find.text('۱۲ ثانیه'), findsOneWidget);
      expect(find.text('مخملی'), findsOneWidget);
      expect(find.text('مه‌آلود'), findsOneWidget);
      expect(find.text('بدون صدا'), findsOneWidget);
      expect(find.text('۱ از ۷'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('vq_style_mist')));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('vq_play_toggle')));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('vq_swatch_midnight-blue')));
      await tester.pump();

      // Step backward wraps cleanly from 1 to 7
      await tester.tap(find.byKey(const ValueKey<String>('vq_music_prev')));
      await tester.pump();
      expect(find.text('۷ از ۷'), findsOneWidget);
      expect(find.text('مه و سکوت'), findsOneWidget);

      // Copy caption button
      await tester.tap(find.byKey(const ValueKey<String>('vq_copy_caption_btn')));
      await tester.pump();
      expect(copiedText, contains('«اپیکاک»'));
      expect(copiedText, contains('کورت وانه‌گات'));
      expect(copiedText, contains('امیرمحمد شیرازیان'));
      expect(copiedText, contains('در نشر اسب رایگان بخوانید:'));
    });

    testWidgets('QuoteShareChooser rejects video quote > 600 chars with guidance toast', (tester) async {
      final longText = 'الف' * (kVideoQuoteMaxChars + 20);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAsbQuoteShareChooser(
                  context,
                  imageSheet: QuoteCardSheet(
                    quote: longText,
                    bookTitle: 'نام اثر',
                  ),
                  quote: longText,
                  bookTitle: 'نام اثر',
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('chooser_video_quote')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(VideoQuoteSheet), findsNothing);
      expect(find.textContaining('۶۰۰'), findsOneWidget);
    });

    test('paintVideoQuoteFrame clips cover aura blur strictly inside frame bounds', () async {
      final coverRec = ui.PictureRecorder();
      final coverCanvas = Canvas(coverRec, const Rect.fromLTWH(0, 0, 16, 24));
      coverCanvas.drawRect(
        const Rect.fromLTWH(0, 0, 16, 24),
        Paint()..color = const Color(0xFF9ED4E0),
      );
      final coverPic = coverRec.endRecording();
      final coverImg = await coverPic.toImage(16, 24);
      coverPic.dispose();

      final accent = await sampleVideoCoverAccent(coverImg);
      expect(accent, isNotNull);
      final style = resolveVideoQuoteStyle(
        selectedColorId: 'cover',
        coverAccent: accent,
        hasCoverImage: true,
      );
      final plan = splitVideoQuoteIntoSlides('آزمایش برش دقیق هاله‌ی جلد اثر.');
      final layout = computeVideoQuoteLayout(plan);

      const pad = 60.0;
      const frameW = 360.0;
      const frameH = 640.0;
      const totalW = 480;
      const totalH = 760;

      final rec = ui.PictureRecorder();
      final canvas = Canvas(
        rec,
        const Rect.fromLTWH(0, 0, totalW + 0.0, totalH + 0.0),
      );
      canvas.save();
      canvas.translate(pad, pad);
      paintVideoQuoteFrame(
        canvas: canvas,
        size: const Size(frameW, frameH),
        plan: plan,
        layout: layout,
        sec: 2.5,
        bgStyle: VideoQuoteBgStyle.aura,
        style: style,
        bookTitle: 'در آسمانی صاف',
        author: 'دزموند ورّزل',
        coverImage: coverImg,
      );
      canvas.restore();
      final pic = rec.endRecording();
      final rendered = await pic.toImage(totalW, totalH);
      pic.dispose();
      coverImg.dispose();

      final bd = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
      rendered.dispose();
      expect(bd, isNotNull);
      final bytes = bd!.buffer.asUint8List();

      var leakedPixels = 0;
      for (var y = 0; y < totalH; y += 4) {
        for (var x = 0; x < totalW; x += 4) {
          final isOutside = x < 58 || x >= 422 || y < 58 || y >= 702;
          if (!isOutside) continue;
          final alpha = bytes[(y * totalW + x) * 4 + 3];
          if (alpha != 0) leakedPixels++;
        }
      }
      expect(leakedPixels, 0, reason: 'Cover blur must not bleed outside 9:16 frame bounds');
    });

    testWidgets('QuoteShareChooser matches neutral borders, RTL left arrows, and zero mobile side border', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showAsbQuoteShareChooser(
                  context,
                  imageSheet: const QuoteCardSheet(
                    quote: 'جمله‌ای آزمایشی',
                    bookTitle: 'نام اثر',
                  ),
                  quote: 'جمله‌ای آزمایشی برای اشتراک.',
                  bookTitle: 'نام اثر',
                  author: 'نویسنده',
                  initialThemeId: 'dark',
                ),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      BoxDecoration? tileBorderDeco(Key key) {
        final descendants = find.descendant(
          of: find.byKey(key),
          matching: find.byType(Container),
        );
        for (final el in descendants.evaluate()) {
          final c = el.widget as Container;
          final d = c.decoration;
          if (d is BoxDecoration && d.border is Border) {
            return d;
          }
        }
        return null;
      }

      final imgDeco = tileBorderDeco(const ValueKey<String>('chooser_image_quote'));
      final vidDeco = tileBorderDeco(const ValueKey<String>('chooser_video_quote'));
      expect(imgDeco, isNotNull);
      expect(vidDeco, isNotNull);
      expect(
        (vidDeco!.border! as Border).top.color,
        equals((imgDeco!.border! as Border).top.color),
      );
      expect(
        (vidDeco.border! as Border).top.width,
        equals((imgDeco.border! as Border).top.width),
      );

      expect(find.byType(AsbAnimatedLeftArrow), findsNWidgets(2));
      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);

      final outerSheet = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final d = w.decoration;
        return d is BoxDecoration &&
            d.borderRadius == const BorderRadius.vertical(top: Radius.circular(22));
      });
      expect(outerSheet, findsOneWidget);
      final sheetDeco = (tester.widget<Container>(outerSheet).decoration!) as BoxDecoration;
      expect(sheetDeco.border, isNull);
    });

    testWidgets('VideoQuoteSheet clips preview, uses outward house music arrows, and removes mobile side border', (tester) async {
      final plan = splitVideoQuoteIntoSlides('متن کوتاه برای بررسی کادر و فلش‌ها.');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VideoQuoteSheet(
                quote: 'متن کوتاه برای بررسی کادر و فلش‌ها.',
                plan: plan,
                bookTitle: 'در آسمانی صاف',
                author: 'دزموند ورّزل',
                initialThemeId: 'dark',
              ),
            ),
          ),
        ),
      );

      final painterFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is VideoQuotePainter,
      );
      expect(painterFinder, findsOneWidget);
      expect(
        find.ancestor(of: painterFinder, matching: find.byType(ClipRect)),
        findsWidgets,
      );

      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);

      final prevFinder = find.byKey(const ValueKey<String>('vq_music_prev'));
      final nextFinder = find.byKey(const ValueKey<String>('vq_music_next'));
      expect(prevFinder, findsOneWidget);
      expect(nextFinder, findsOneWidget);
      expect(
        tester.getCenter(prevFinder).dx,
        greaterThan(tester.getCenter(nextFinder).dx),
      );

      expect(
        find.descendant(of: prevFinder, matching: find.byType(AsbSvgIcon)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nextFinder, matching: find.byType(AsbSvgIcon)),
        findsOneWidget,
      );

      final prevFlips = find
          .descendant(of: prevFinder, matching: find.byType(Transform))
          .evaluate()
          .where((e) => (e.widget as Transform).transform.storage[0] < 0);
      expect(prevFlips, isNotEmpty);

      final outerSheet = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final d = w.decoration;
        return d is BoxDecoration &&
            d.borderRadius == const BorderRadius.vertical(top: Radius.circular(22));
      });
      expect(outerSheet, findsOneWidget);
      final sheetDeco = (tester.widget<Container>(outerSheet).decoration!) as BoxDecoration;
      expect(sheetDeco.border, isNull);
    });

    testWidgets('ReaderSettingsSheet omits side border on mobile', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderSettingsSheet(
              settings: const ReaderSettings(),
              onTheme: (_) {},
              onFont: (_) {},
              onDecreaseFont: () {},
              onIncreaseFont: () {},
              onLineHeight: (_) {},
            ),
          ),
        ),
      );

      final sheetFrame = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final d = w.decoration;
        return d is BoxDecoration &&
            d.borderRadius == const BorderRadius.vertical(top: Radius.circular(20));
      });
      expect(sheetFrame, findsOneWidget);
      final sheetDeco = (tester.widget<Container>(sheetFrame).decoration!) as BoxDecoration;
      expect(sheetDeco.border, isNull);
    });
  });
}
