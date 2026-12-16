import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/search/search_overlay.dart';
import 'package:asbpub_app/shared/widgets/asb_confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalogNotifier extends CatalogNotifier {
  _FakeCatalogNotifier(this._initialState);
  final CatalogState _initialState;

  @override
  CatalogState build() => _initialState;
}

void main() {
  test('buildReaderSearchSnippet preserves whole words and ZWNJ without ellipsis', () {
    const prose =
        'او هر شب پیش از خواب کتاب می‌خواند. صدای ساعت دیوار در اتاق کوچک و ساکت می‌پیچید و سایه‌ها بلندتر می‌شدند تا صبح بدمد.';
    final idx = prose.indexOf('اتاق');
    final res = buildReaderSearchSnippet(prose, idx, idx + 'اتاق'.length);

    expect(res.snippet.contains('…'), isFalse);
    expect(res.snippet.contains('...'), isFalse);
    expect(res.snippet.substring(res.matchStart, res.matchEnd), 'اتاق');
    expect(res.snippet.startsWith('صدای ساعت'), isTrue);
    expect(res.snippet.contains('می‌پیچید'), isTrue);
  });

  test('ReaderHtmlParser places unlocked footnotes before sources and strips locked footnotes', () {
    const html = '''
      <h2 id="c1">فصل اول</h2>
      <p id="p1">متن با پانویس<sup id="fnref:1"><a href="#fn:1" class="footnote-ref">۱</a></sup>.</p>
      <div class="footnote">
        <h3>پانویس‌ها</h3>
        <ol><li id="fn:1">توضیح اول<a href="#fnref:1" class="footnote-backref">↩</a></li></ol>
      </div>
      <div class="sources-container">
        <h3 id="src1">سرچشمه‌ها</h3>
        <p id="p2">منبع نخست</p>
      </div>
    ''';

    final doc = ReaderHtmlParser.parse(
      html,
      lockedHeadings: const [
        LockedHeading(level: 'h2', text: 'فصل دوم'),
        LockedHeading(level: 'h3', text: 'پانویس‌ها'),
        LockedHeading(level: 'h3', text: 'سرچشمه‌ها'),
      ],
    );

    final titles = doc.toc.map((e) => e.title).toList();
    expect(titles, ['فصل اول', 'فصل دوم', 'پانویس', 'سرچشمه‌ها', 'سرچشمه‌ها']);
    expect(doc.sourcesStartBlockIndex, isNotNull);

    final fnEntry = doc.toc.firstWhere((e) => e.id == '__footnotes__');
    expect(fnEntry.isLocked, isFalse);
    expect(fnEntry.blockIndex, -2);
    expect(
      doc.toc.indexOf(fnEntry) <
          doc.toc.indexWhere((e) => e.title == 'سرچشمه‌ها'),
      isTrue,
    );
  });

  testWidgets('showAsbConfirmDialog keeps affirmative بله on RTL right and خیر on left', (tester) async {
    Future<void> launchDialog(AsbConfirmTone tone) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAsbConfirmDialog(
                        context,
                        message: 'مطمئن هستید؟',
                        tone: tone,
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await launchDialog(AsbConfirmTone.destructive);
    final yesRect = tester.getRect(find.text('بله'));
    final noRect = tester.getRect(find.text('خیر'));
    expect(yesRect.center.dx, greaterThan(noRect.center.dx));

    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();

    await launchDialog(AsbConfirmTone.positive);
    final posYesRect = tester.getRect(find.text('بله'));
    final posNoRect = tester.getRect(find.text('خیر'));
    expect(posYesRect.center.dx, greaterThan(posNoRect.center.dx));
  });

  testWidgets('AsbSlideDownSearch matches website stacked rows and empty string', (tester) async {
    const sampleWork = WorkSummary(
      bookId: '1',
      slug: 'exit-west',
      title: 'خروجی غربی',
      author: 'محسن حمید',
      translator: 'امیرمحمد شیرازیان',
      url: '/novel/exit-west/',
      key: 'novel/exit-west',
      cover: 'https://www.asbpub.ir/images/covers/exit-west.jpg',
      category: 'رمان',
      isPremium: true,
      price: 50000,
      isReaderEnabled: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(
            () => _FakeCatalogNotifier(
              const CatalogState(
                books: [sampleWork],
                series: [],
                creators: [],
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Stack(
                children: [
                  AsbSlideDownSearch(
                    visible: true,
                    onClose: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'خروجی');
    await tester.pump();
    expect(find.text('خروجی غربی'), findsOneWidget);
    expect(find.text('محسن حمید • رمان'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.enterText(find.byType(TextField), 'عبارت‌ناموجود');
    await tester.pump();
    expect(find.text('متأسفانه نتیجه‌ای یافت نشد.'), findsOneWidget);
  });
}
