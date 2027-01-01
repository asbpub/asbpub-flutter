import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_selectable_paragraph.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WorkDetail _magazineDetail() => WorkDetail.fromJson(const {
      'slug': 'test-mag-inline',
      'title': 'یادداشت آزمایشی مجله',
      'author': 'نویسنده‌ی آزمایشی',
      'category': 'magazine',
      'url': '/main/magazine/test/test-mag-inline/',
      'is_reader_enabled': false,
      'content_html': '''
<p id="p-mag00001">این یک بند نمونه از مجله‌ی نشر اسب برای آزمایش انتخاب متن و کارت نقل‌قول است.</p>
<blockquote id="p-mag00002">نقل‌قول کوتاه برای بررسی برجسته‌سازی و یادداشت در بیرون کتاب‌خوان.</blockquote>
''',
    });

WorkDetail _flashDetail() => WorkDetail.fromJson(const {
      'slug': 'test-flash-inline',
      'title': 'داستان برق‌آسای آزمایشی',
      'author': 'نویسنده‌ی آزمایشی',
      'category': 'flash-fiction/single',
      'url': '/main/flash-fiction/single/test/test-flash-inline/',
      'is_reader_enabled': false,
      'content_html': '''
<p id="p-fls00001">در شب آخر باران، چراغ کوچک کتاب‌خانه هنوز روشن مانده بود.</p>
''',
    });

Widget _wrapWorkDetail(WorkDetail detail, {Size size = const Size(412, 915)}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AsbTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: WorkDetailScreen(
            slug: detail.slug,
            initialDetailOverride: detail,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
      'Inline magazine uses ReaderSelectableParagraph (no SelectionArea) and opens QuoteCardSheet on long-press',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapWorkDetail(_magazineDetail()));
    await tester.pumpAndSettle();

    expect(find.byType(SelectionArea), findsNothing);
    expect(find.byType(ReaderSelectableParagraph), findsNWidgets(2));

    final proseFinder = find.textContaining('کارت نقل‌قول', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSelectionPill), findsOneWidget);
    expect(find.byType(AsbSelectionHandle), findsNWidgets(2));

    await tester.tap(find.byTooltip('اشتراک‌گذاری نقل‌قول'));
    await tester.pumpAndSettle();

    expect(find.text('اشتراک‌گذاری گزیده'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('chooser_image_quote')));
    await tester.pumpAndSettle();

    expect(find.byType(QuoteCardSheet), findsOneWidget);
  });

  testWidgets(
      'Inline flash-fiction supports highlight, bookmark, and note editor + floating note card with edit/delete',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapWorkDetail(_flashDetail()));
    await tester.pumpAndSettle();

    final proseFinder = find.textContaining('چراغ کوچک', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();

    // 1. Long-press and bookmark
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSelectionPill), findsOneWidget);

    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSelectionPill), findsNothing);

    // 2. Long-press and add a personal note
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderNoteEditorDialog), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderNoteEditorDialog),
        matching: find.byType(TextField),
      ),
      'یادداشت تست روی داستان برق‌آسا',
    );
    await tester.tap(find.text('ثبت یادداشت'));
    await tester.pumpAndSettle();

    // Flush the toast timer cleanly
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // 3. Tapping the noted prose opens ReaderNoteFloatingCard with edit AND delete
    await tester.tap(proseFinder);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteFloatingCard), findsOneWidget);
    expect(find.text('یادداشت تست روی داستان برق‌آسا'), findsOneWidget);
    expect(find.byTooltip('ویرایش یادداشت'), findsOneWidget);
    expect(find.byTooltip('حذف یادداشت'), findsOneWidget);

    // 4. Delete the note via confirmation dialog
    await tester.tap(find.byTooltip('حذف یادداشت'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بله'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteFloatingCard), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
      'Desktop mouse drag on inline magazine prose opens custom ReaderSelectionPill',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrapWorkDetail(_magazineDetail(), size: const Size(1280, 800)),
    );
    await tester.pumpAndSettle();

    final proseFinder =
        find.textContaining('این یک بند نمونه', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();

    final box = tester.getRect(proseFinder);
    final start = Offset(box.right - 20, box.top + 14);
    final end = Offset(box.left + 80, box.top + 14);

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryMouseButton,
    );
    await gesture.down(start);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSelectionPill), findsOneWidget);
  });

  testWidgets(
      'Locked paid magazine puts free-sample footnotes below paywall box and allows selecting free preview',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final paidMag = WorkDetail.fromJson(const {
      'slug': 'test-paid-mag',
      'title': 'یادداشت پولی با پانویس',
      'author': 'نویسنده‌ی آزمایشی',
      'category': 'magazine',
      'url': '/main/magazine/test/test-paid-mag/',
      'is_reader_enabled': false,
      'is_premium': true,
      'price': 50000,
      'teaser_html': '''
<p id="p-paid0001">بخش رایگان این جستار برای آزمایش انتخاب متن با ترک‌پد و ماوس و جایگاه پانویس است.<sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup></p>
<div class="footnote"><h3>پانویس</h3><ol><li id="fn-1"><p>توضیح پانویس نمونه‌ی رایگان.</p></li></ol></div>
''',
    });

    await tester.pumpWidget(
      _wrapWorkDetail(paidMag, size: const Size(1280, 900)),
    );
    await tester.pumpAndSettle();

    final paywallFinder = find.text('پایان بخش رایگان');
    final footnoteFinder =
        find.textContaining('توضیح پانویس نمونه‌ی رایگان', findRichText: true);
    expect(paywallFinder, findsOneWidget);
    expect(footnoteFinder, findsOneWidget);

    final paywallRect = tester.getRect(paywallFinder);
    final footnoteRect = tester.getRect(footnoteFinder);
    expect(paywallRect.top, lessThan(footnoteRect.top));

    // Primary-button mouse drag (including laptop trackpad click-drag) selects
    // the free sample of the paid work.
    final proseFinder =
        find.textContaining('بخش رایگان این جستار', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();

    final box = tester.getRect(proseFinder);
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryMouseButton,
    );
    await gesture.down(Offset(box.right - 24, box.top + 14));
    await tester.pump();
    await gesture.moveTo(Offset(box.left + 90, box.top + 14));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSelectionPill), findsOneWidget);
    await tester.tap(find.byTooltip('اشتراک‌گذاری نقل‌قول'));
    await tester.pumpAndSettle();
    expect(find.text('اشتراک‌گذاری گزیده'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('chooser_image_quote')));
    await tester.pumpAndSettle();
    expect(find.byType(QuoteCardSheet), findsOneWidget);
  });
}
