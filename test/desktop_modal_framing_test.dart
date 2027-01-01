import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/features/comments/comments_sheet.dart';
import 'package:asbpub_app/features/commerce/checkout_sheet.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:asbpub_app/features/commerce/tip_sheet.dart';
import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/gift/gift_checkout_sheet.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_books_view.dart';
import 'package:asbpub_app/features/work/excerpt_deck.dart';
import 'package:asbpub_app/shared/widgets/asb_adaptive_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_close_button.dart';
import 'package:asbpub_app/shared/widgets/asb_feedback_sheet.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Finder findDragHandles() => find.byWidgetPredicate((w) {
      if (w is! Container) return false;
      final c = w.constraints;
      if (c == null) return false;
      return c.minHeight == 4 &&
          c.maxHeight == 4 &&
          c.minWidth >= 30 &&
          c.maxWidth <= 50;
    });

Finder findDesktopSurfaceContainer(Color surfaceColor) =>
    find.byWidgetPredicate((w) {
      if (w is! Container) return false;
      final dec = w.decoration;
      if (dec is! BoxDecoration) return false;
      return dec.color == surfaceColor && dec.borderRadius != null;
    });

void main() {
  testWidgets(
    'Desktop GiftCheckoutSheet hides drag handle and uses 20px rounded border',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
              paymentServiceProvider.overrideWithValue(_FakePaymentService()),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: const Scaffold(
                body: GiftCheckoutSheet(
                  slug: 'epicac',
                  title: 'اپیکاک',
                  price: 50000,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(findDragHandles(), findsNothing);

        final mat = tester.widget<Material>(
          find.descendant(
            of: find.byType(GiftCheckoutSheet),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.color == AsbPalette.dark.surface,
            ),
          ),
        );
        expect(mat.shape, isA<RoundedRectangleBorder>());
        final shape = mat.shape! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(20));
        expect(shape.side.color, AsbPalette.dark.border);
        expect(shape.side.width, greaterThan(0));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Desktop LibraryBooksGridView work menu (اپیکاک) hides drag handle, shows AsbCloseButton, and uses 20px rounded border',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const work = WorkSummary(
        bookId: '1',
        slug: 'epicac',
        title: 'اپیکاک',
        author: 'کورت ونه‌گات',
        translator: '',
        url: '/stories/epicac/',
        key: '/stories/epicac/',
        cover: '',
        category: 'story',
        isPremium: false,
        price: 0,
        isReaderEnabled: true,
      );
      const snapshot = LibrarySnapshot(
        ownedSlugs: ['epicac'],
        savedSlugs: ['epicac'],
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
              librarySnapshotProvider.overrideWith(() => _StaticLibNotifier(snapshot)),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: LibraryBooksGridView(
                    snapshot: snapshot,
                    bookBySlug: const {'epicac': work},
                    headingTitle: 'همه',
                    slugs: const ['epicac'],
                    onBackToHome: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();

        expect(find.text('اپیکاک'), findsWidgets);
        expect(findDragHandles(), findsNothing);
        expect(find.byType(AsbCloseButton), findsOneWidget);

        final modalContainer = tester.widget<Container>(
          findDesktopSurfaceContainer(AsbPalette.dark.surface).last,
        );
        final dec = modalContainer.decoration! as BoxDecoration;
        expect(dec.borderRadius, BorderRadius.circular(20));
        expect(dec.border, isNotNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Desktop CommentsSheet renders without DraggableScrollableSheet, hides drag handle, uses 20px rounded border and AsbCloseButton',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => showAsbAdaptiveSheet<void>(
                      context: ctx,
                      desktopMaxWidth: 560.0,
                      builder: (_) => const CommentsSheet(
                        workKey: 'epicac',
                        workTitle: 'اپیکاک',
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(DraggableScrollableSheet), findsNothing);
        expect(findDragHandles(), findsNothing);
        expect(
          find.descendant(
            of: find.byType(CommentsSheet),
            matching: find.byType(AsbCloseButton),
          ),
          findsOneWidget,
        );

        final surface = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(CommentsSheet),
                matching: findDesktopSurfaceContainer(AsbPalette.dark.surface),
              )
              .first,
        );
        final dec = surface.decoration! as BoxDecoration;
        expect(dec.borderRadius, BorderRadius.circular(20));
        expect(dec.border, isNotNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Desktop CheckoutSheet, TipSheet, AsbFeedbackSheet, GiftCardPreviewSheet, and ExcerptSheet hide drag handles and have rounded borders without assertions',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        // 1. CheckoutSheet
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: const Scaffold(
                body: CheckoutSheet(
                  slug: 'epicac',
                  title: 'اپیکاک',
                  price: 50000,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(findDragHandles(), findsNothing);
        final checkoutMat = tester.widget<Material>(
          find.descendant(
            of: find.byType(CheckoutSheet),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.color == AsbPalette.dark.surface,
            ),
          ),
        );
        expect(checkoutMat.shape, isA<RoundedRectangleBorder>());
        final checkoutShape = checkoutMat.shape! as RoundedRectangleBorder;
        expect(checkoutShape.borderRadius, BorderRadius.circular(20));
        expect(checkoutShape.side.color, AsbPalette.dark.border);

        // 2. TipSheet
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: const Scaffold(
                body: TipSheet(
                  slug: 'epicac',
                  creatorName: 'کورت ونه‌گات',
                  workTitle: 'اپیکاک',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(findDragHandles(), findsNothing);
        final tipContainer = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(TipSheet),
                matching: findDesktopSurfaceContainer(AsbPalette.dark.surface),
              )
              .first,
        );
        final tipDec = tipContainer.decoration! as BoxDecoration;
        expect(tipDec.borderRadius, BorderRadius.circular(20));
        expect(tipDec.border, isNotNull);

        // 3. AsbFeedbackSheet
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: const Scaffold(
                body: AsbFeedbackSheet(currentRoute: '/profile'),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(findDragHandles(), findsNothing);
        final fbMat = tester.widget<Material>(
          find.descendant(
            of: find.byType(AsbFeedbackSheet),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.color == AsbPalette.dark.surface,
            ),
          ),
        );
        expect(fbMat.shape, isA<RoundedRectangleBorder>());
        final fbShape = fbMat.shape! as RoundedRectangleBorder;
        expect(fbShape.borderRadius, BorderRadius.circular(20));
        expect(fbShape.side.color, AsbPalette.dark.border);

        // 4. showAsbGiftCardPreviewSheet
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => showAsbGiftCardPreviewSheet(
                      ctx,
                      gift: const LibraryGiftItem(
                        code: 'ASB-TEST-1234',
                        status: 'pending',
                        contentSlug: 'epicac',
                        workTitle: 'اپیکاک',
                        senderName: 'امیر',
                        recipientName: 'سارا',
                        isSent: true,
                        canEdit: true,
                      ),
                    ),
                    child: const Text('open_gift'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open_gift'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(findDragHandles(), findsNothing);
        final giftContainer = tester.widget<Container>(
          findDesktopSurfaceContainer(AsbPalette.dark.surface).last,
        );
        final giftDec = giftContainer.decoration! as BoxDecoration;
        expect(giftDec.borderRadius, BorderRadius.circular(20));
        expect(giftDec.border, isNotNull);

        // 5. showAsbExcerptSheet
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              availableUpdateProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              key: UniqueKey(),
              theme: AsbTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => showAsbExcerptSheet(
                      ctx,
                      workTitle: 'اپیکاک',
                      excerpt: const WorkExcerpt(
                        text: 'این یک بریده‌ی کوتاه برای آزمایش قاب دسکتاپ است.',
                        source: 'بخش نخست',
                      ),
                    ),
                    child: const Text('open_excerpt'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open_excerpt'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(findDragHandles(), findsNothing);
        final excerptContainer = tester.widget<Container>(
          findDesktopSurfaceContainer(const Color(0xFF2A2A2A)).last,
        );
        final excerptDec = excerptContainer.decoration! as BoxDecoration;
        expect(excerptDec.borderRadius, BorderRadius.circular(20));
        expect(excerptDec.border, isA<Border>());
        expect((excerptDec.border! as Border).isUniform, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'Mobile regression: GiftCheckoutSheet and CheckoutSheet keep drag handle and top-only radius on Android',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            availableUpdateProvider.overrideWith((ref) async => null),
            paymentServiceProvider.overrideWithValue(_FakePaymentService()),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const Scaffold(
              body: GiftCheckoutSheet(
                slug: 'epicac',
                title: 'اپیکاک',
                price: 50000,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(findDragHandles(), findsOneWidget);
      final giftMat = tester.widget<Material>(
        find.descendant(
          of: find.byType(GiftCheckoutSheet),
          matching: find.byWidgetPredicate(
            (w) => w is Material && w.color == AsbPalette.dark.surface,
          ),
        ),
      );
      if (giftMat.shape is RoundedRectangleBorder) {
        final s = giftMat.shape! as RoundedRectangleBorder;
        expect(s.borderRadius, const BorderRadius.vertical(top: Radius.circular(24)));
        expect(s.side, BorderSide.none);
      } else {
        expect(giftMat.borderRadius, const BorderRadius.vertical(top: Radius.circular(24)));
      }

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            availableUpdateProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const Scaffold(
              body: CheckoutSheet(
                slug: 'epicac',
                title: 'اپیکاک',
                price: 50000,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(findDragHandles(), findsOneWidget);
      final checkoutMat = tester.widget<Material>(
        find.descendant(
          of: find.byType(CheckoutSheet),
          matching: find.byWidgetPredicate(
            (w) => w is Material && w.color == AsbPalette.dark.surface,
          ),
        ),
      );
      if (checkoutMat.shape is RoundedRectangleBorder) {
        final s = checkoutMat.shape! as RoundedRectangleBorder;
        expect(s.borderRadius, const BorderRadius.vertical(top: Radius.circular(24)));
        expect(s.side, BorderSide.none);
      } else {
        expect(checkoutMat.borderRadius, const BorderRadius.vertical(top: Radius.circular(24)));
      }
    },
  );
}

class _StaticLibNotifier extends LibrarySnapshotNotifier {
  _StaticLibNotifier(this._snap);
  final LibrarySnapshot _snap;

  @override
  Future<LibrarySnapshot> build() async => _snap;
}

class _FakePaymentService implements PaymentService {
  @override
  Future<GiftEligibilityResult> checkGiftEligibility(String slug) async =>
      const GiftEligibilityResult();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
