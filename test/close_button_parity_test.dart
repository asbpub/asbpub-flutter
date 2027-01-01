import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/gift/gift_checkout_sheet.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/video_quote_engine.dart';
import 'package:asbpub_app/features/reader/video_quote_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_close_button.dart';
import 'package:asbpub_app/shared/widgets/asb_confirm_dialog.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AsbCloseButton renders 36x36 rounded-square InkWell', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Center(
            child: AsbCloseButton(onPressed: () => tapped++),
          ),
        ),
      ),
    );

    expect(find.byType(IconButton), findsNothing);
    final inkFinder = find.byType(InkWell);
    expect(inkFinder, findsOneWidget);
    final ink = tester.widget<InkWell>(inkFinder);
    expect(ink.customBorder, isNot(isA<CircleBorder>()));
    expect(ink.borderRadius, equals(BorderRadius.circular(9)));
    expect(tester.getSize(inkFinder), equals(const Size(36, 36)));
    expect(
      find.byWidgetPredicate((w) => w is AsbSvgIcon && w.svg == AsbIcons.close),
      findsOneWidget,
    );

    await tester.tap(inkFinder);
    expect(tapped, 1);
  });

  testWidgets('AsbCloseButton.fieldClear stays inside bordered TextField', (tester) async {
    final ctrl = TextEditingController(text: 'آزمایش');
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: 320,
                child: TextField(
                  controller: ctrl,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    suffixIcon: AsbCloseButton.fieldClear(
                      buttonKey: const ValueKey<String>('clear_test_btn'),
                      onPressed: ctrl.clear,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final fieldRect = tester.getRect(find.byType(TextField));
    final btnRect = tester.getRect(find.byKey(const ValueKey<String>('clear_test_btn')));
    expect(btnRect.top - fieldRect.top, greaterThanOrEqualTo(4.0));
    expect(fieldRect.bottom - btnRect.bottom, greaterThanOrEqualTo(4.0));
    expect(btnRect.left - fieldRect.left, greaterThanOrEqualTo(4.0));
    expect(fieldRect.right - btnRect.right, greaterThanOrEqualTo(4.0));

    final ink = tester.widget<InkWell>(find.byKey(const ValueKey<String>('clear_test_btn')));
    expect(ink.borderRadius, equals(BorderRadius.circular(7)));
  });

  testWidgets('ReaderTopBarPill uses rounded-square hover instead of CircleBorder', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: ReaderTopBarPill(
            theme: ReaderThemeKind.dark,
            onClose: () {},
            onSettings: () {},
            onToc: () {},
            onSearch: () {},
            onNotebook: () {},
          ),
        ),
      ),
    );

    final inks = tester.widgetList<InkWell>(find.byType(InkWell));
    expect(inks, isNotEmpty);
    for (final ink in inks) {
      expect(ink.customBorder, isNot(isA<CircleBorder>()));
      expect(ink.borderRadius, equals(BorderRadius.circular(9)));
    }
  });

  testWidgets('ReaderSearchSheet clear button uses AsbCloseButton.fieldClear with safe clearance', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: ReaderSearchSheet(
            theme: ReaderThemeKind.dark,
            blocks: const [],
            onJumpToMatch: (blockIndex, plainStart, plainEnd) {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'آسمان');
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(IconButton), findsNothing);
    expect(find.byType(AsbCloseButton), findsOneWidget);

    final fieldRect = tester.getRect(find.byType(TextField));
    final btnRect = tester.getRect(find.byType(AsbCloseButton));
    expect(btnRect.top - fieldRect.top, greaterThanOrEqualTo(4.0));
    expect(fieldRect.bottom - btnRect.bottom, greaterThanOrEqualTo(4.0));
    expect(btnRect.left - fieldRect.left, greaterThanOrEqualTo(4.0));
    expect(fieldRect.right - btnRect.right, greaterThanOrEqualTo(4.0));
  });

  testWidgets('GiftCheckoutSheet, VideoQuoteSheet, and confirm dialog use AsbCloseButton', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Scaffold(
            body: GiftCheckoutSheet(
              slug: 'epicac',
              title: 'اپیکاک',
              price: 0,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(IconButton), findsNothing);
    expect(find.byType(AsbCloseButton), findsOneWidget);

    final plan = splitVideoQuoteIntoSlides('متن تستی کوتاه برای بررسی دکمه‌ی بستن.');
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: VideoQuoteSheet(
              quote: 'متن تستی کوتاه برای بررسی دکمه‌ی بستن.',
              plan: plan,
              bookTitle: 'اپیکاک',
            ),
          ),
        ),
      ),
    );
    expect(find.byType(IconButton), findsNothing);
    expect(find.byType(AsbCloseButton), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showAsbConfirmDialog(ctx, message: 'مطمئن هستید؟'),
              child: const Text('OPEN_CONFIRM'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OPEN_CONFIRM'));
    await tester.pumpAndSettle();
    expect(find.byType(AsbCloseButton), findsOneWidget);
    final closeInk = tester.widget<InkWell>(
      find.byKey(const ValueKey<String>('confirm_dialog_close_btn')),
    );
    expect(closeInk.borderRadius, equals(BorderRadius.circular(9)));
  });
}
