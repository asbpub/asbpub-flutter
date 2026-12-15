import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/comments/comments_service.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/shared/widgets/asb_confirm_dialog.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_rounded_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('AsbRoundedFrame renders both fixed-size and passthrough modes cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbRoundedFrame(
                width: 78,
                height: 104,
                radius: 8,
                backgroundColor: const Color(0xFF151515),
                border: Border.all(color: AsbColors.ochre, width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
                child: const Text('fixed'),
              ),
              AsbRoundedFrame(
                radius: 12,
                border: Border.all(color: Colors.grey),
                child: const SizedBox(
                  width: 120,
                  height: 80,
                  child: Text('passthrough'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('fixed'), findsOneWidget);
    expect(find.text('passthrough'), findsOneWidget);
    expect(find.byType(ClipRRect), findsNWidgets(2));
  });

  testWidgets('showAsbConfirmDialog destructive tone returns true/false and renders close X',
      (tester) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                TextButton(
                  onPressed: () async {
                    result = await showAsbConfirmDialog(
                      ctx,
                      message: 'آیا از حذف این مورد مطمئن هستید؟',
                    );
                  },
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // 1. Cancel via خیر and verify RTL order: بله right, خیر left
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('confirm_dialog_close_btn')), findsOneWidget);
    expect(find.text('بله'), findsOneWidget);
    expect(find.text('خیر'), findsOneWidget);
    expect(find.text('لغو'), findsNothing);
    expect(
      tester.getCenter(find.text('بله')).dx,
      greaterThan(tester.getCenter(find.text('خیر')).dx),
    );
    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    // 2. Confirm via بله
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بله'));
    await tester.pumpAndSettle();
    expect(result, isTrue);

    // 3. Close via top X
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('confirm_dialog_close_btn')));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('showAsbConfirmDialog safeCancel tone emphasizes خیر and returns false/true',
      (tester) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                result = await showAsbConfirmDialog(
                  ctx,
                  message: 'آیا می‌خواهید برنامه را ببندید؟',
                  tone: AsbConfirmTone.safeCancel,
                );
              },
              child: const Text('exit'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('exit'));
    await tester.pumpAndSettle();
    expect(find.text('خیر'), findsOneWidget);
    expect(find.text('بله'), findsOneWidget);
    expect(
      tester.getCenter(find.text('بله')).dx,
      greaterThan(tester.getCenter(find.text('خیر')).dx),
    );
    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('exit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بله'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  test('EngagementService persists and clears liked comment IDs locally', () async {
    SharedPreferences.setMockInitialValues({});
    final svc = EngagementService(AsbApiClient());

    expect(await svc.loadLikedComments(), isEmpty);

    await svc.setCommentLikedLocally('c-101', true);
    await svc.setCommentLikedLocally('c-202', true);
    await svc.setCommentLikedLocally('c-101', true);
    expect(await svc.loadLikedComments(), {'c-101', 'c-202'});

    await svc.setCommentLikedLocally('c-101', false);
    expect(await svc.loadLikedComments(), {'c-202'});
  });

  testWidgets('AsbFadingText applies ShaderMask when overflowing and omits it when short',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              children: [
                SizedBox(
                  width: 300,
                  child: AsbFadingText(
                    'کوتاه',
                    maxLines: 2,
                    style: TextStyle(fontSize: 14),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: AsbFadingText(
                    'این یک متن طولانی آزمایشی است که قطعاً در عرض صد و بیست پیکسل بیش از دو سطر اشغال می‌کند و باید در انتها محو شود.',
                    maxLines: 2,
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ShaderMask), findsOneWidget);
  });

  test('footnoteSpanText glues isolated Persian digits to preceding word with Word Joiner',
      () {
    expect(footnoteSpanText(3), '\u2060\u2068۳\u2069');
    expect(footnoteSpanText(49), '\u2060\u2068۴۹\u2069');

    const block = ReaderBlock(
      id: 'p-1',
      type: ReaderBlockType.paragraph,
      plainText: 'سلام دنیا',
      indentFirstLine: true,
      footnoteRefs: [
        ReaderFootnoteRef(number: 3, id: 'fn-3', offset: 4),
      ],
    );
    final spanOff = plainOffsetToSpanOffset(block, 5);
    expect(spanOff, 1 + 5 + footnoteSpanText(3).length);
    expect(spanOffsetToPlainOffset(block, spanOff), 5);
  });

  test('AsbKeepAwakeGuard activates on touch, releases on idle timeout, and cleans up on dispose',
      () async {
    final events = <bool>[];
    final guard = AsbKeepAwakeGuard(
      idleTimeout: const Duration(milliseconds: 60),
      onToggle: (on) async => events.add(on),
    );

    guard.touch();
    expect(guard.isActive, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    guard.touch();
    expect(guard.isActive, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(guard.isActive, isFalse);
    expect(events, [true, false]);

    guard.touch();
    expect(guard.isActive, isTrue);
    guard.dispose();
    expect(guard.isActive, isFalse);
    expect(events, [true, false, true, false]);
  });

  test('Weighted reading progress helpers stay monotonic across 1000 variable-size blocks',
      () {
    final blocks = List<ReaderBlock>.generate(1000, (i) {
      if (i % 100 == 0) {
        return ReaderBlock(
          id: 'h-$i',
          type: ReaderBlockType.heading2,
          plainText: 'فصل',
        );
      }
      final len = i < 200 ? 40 : 600;
      return ReaderBlock(
        id: 'p-$i',
        type: ReaderBlockType.paragraph,
        plainText: 'ا' * len,
      );
    });
    final cum = buildCumulativeBlockWeights(blocks);
    expect(cum.length, 1001);

    var prevPct = -1.0;
    for (var i = 0; i < 1000; i += 50) {
      final p = computeWeightedReadingProgress(
        cumWeights: cum,
        topIdx: i,
        topIntra: 0.25,
        botIdx: (i + 3).clamp(0, 999),
        botIntra: 0.75,
      );
      expect(p, greaterThan(prevPct));
      prevPct = p;
    }

    // Seeking to 80% lands past short intro blocks (~index 810+), not linear 800
    final seek80 = blockIndexForProgressPercent(cum, 80.0);
    expect(seek80, greaterThan(780));
    expect(blockIndexForProgressPercent(cum, 0.0), 0);
    expect(blockIndexForProgressPercent(cum, 100.0), 999);
  });
}
