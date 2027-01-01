import 'dart:ui' as ui;

import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/commerce/checkout_sheet.dart';
import 'package:asbpub_app/features/commerce/discount_code_field.dart';
import 'package:asbpub_app/features/commerce/payment_celebrations.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:asbpub_app/features/commerce/tip_sheet.dart';
import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/gift/gift_checkout_sheet.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/work/work_share_card.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestAdminAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState(
        user: User(
          id: 'u-admin',
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '',
        ),
      );
}

class _MockDiscountPaymentService extends PaymentService {
  _MockDiscountPaymentService() : super(AsbApiClient());

  final List<Map<String, dynamic>> previewCalls = [];
  final List<Map<String, dynamic>> initCalls = [];

  @override
  Future<GiftEligibilityResult> checkGiftEligibility(String slug) async =>
      const GiftEligibilityResult();

  @override
  Future<DiscountPreviewResult> previewDiscount({
    required String code,
    required String slug,
    String tier = 'standard',
    String lane = 'rial',
    bool isGift = false,
  }) async {
    previewCalls.add({
      'code': code,
      'slug': slug,
      'tier': tier,
      'lane': lane,
      'isGift': isGift,
    });
    if (code == 'FREE100') {
      return const DiscountPreviewResult(
        ok: true,
        code: 'FREE100',
        discountType: 'percent',
        discountValue: 100,
        originalAmount: 60000,
        discountAmount: 60000,
        finalAmount: 0,
        currency: 'toman',
        label: '۱۰۰٪ تخفیف',
      );
    }
    if (code == 'NO_SPECIAL') {
      if (tier == 'special') {
        return const DiscountPreviewResult(
          ok: false,
          error: 'این کد برای حمایت ویژه فعال نیست.',
        );
      }
      return const DiscountPreviewResult(
        ok: true,
        code: 'NO_SPECIAL',
        discountType: 'percent',
        discountValue: 25,
        originalAmount: 60000,
        discountAmount: 15000,
        finalAmount: 45000,
        currency: 'toman',
        label: '۲۵٪ تخفیف',
      );
    }
    return const DiscountPreviewResult(
      ok: false,
      error: 'کد تخفیف معتبر نیست.',
    );
  }

  @override
  Future<PaymentInitResult> initPayment({
    required String slug,
    required String type,
    String? tier,
    String? buyerName,
    String? returnTo,
    String? adoptOrderId,
    String? discountCode,
    bool isGift = false,
    String? senderName,
    String? recipientName,
    String? recipientEmail,
    String? giftMessage,
    String? cardTheme,
  }) async {
    initCalls.add({
      'slug': slug,
      'type': type,
      'tier': tier,
      'discountCode': discountCode,
      'isGift': isGift,
    });
    if (discountCode == 'FREE100') {
      return const PaymentInitResult(
        completedInstant: true,
        trackingCode: 'ORD-FREE-1',
        amount: 0,
        originalAmount: 60000,
        discountAmount: 60000,
        discountCode: 'FREE100',
      );
    }
    return const PaymentInitResult(trackingCode: 'ORD-PAID-1');
  }
}

void main() {
  test('GiftCardPalette matches the 5 exact Website themes and hex colors', () {
    expect(GiftCardPalette.all.map((e) => e.id).toList(), [
      'night',
      'paper',
      'ochre',
      'blue',
      'red',
    ]);
    expect(GiftCardPalette.all.map((e) => e.label).toList(), [
      'شب',
      'کاغذ',
      'اخرایی',
      'آبی',
      'سرخ',
    ]);
    expect(GiftCardPalette.night.background, const Color(0xFF151515));
    expect(GiftCardPalette.night.accent, const Color(0xFFD49A00));
    expect(GiftCardPalette.paper.background, const Color(0xFFF3EFE3));
    expect(GiftCardPalette.paper.accentText, const Color(0xFF8A6400));
    expect(GiftCardPalette.ochre.background, const Color(0xFFD49A00));
    expect(GiftCardPalette.ochre.accent, const Color(0xFF1A1A1A));
    expect(GiftCardPalette.blue.background, const Color(0xFF121212));
    expect(GiftCardPalette.blue.accent, const Color(0xFF34AAE1));
    expect(GiftCardPalette.red.background, const Color(0xFFFBF8F0));
    expect(GiftCardPalette.red.accent, const Color(0xFFD94848));
    expect(GiftCardPalette.normalizeId('ink'), 'night');
    expect(GiftCardPalette.normalizeId('cream'), 'paper');
    expect(GiftCardPalette.normalizeId('anything'), 'night');
  });

  test('Gift text helpers normalize greeting, translator, filenames, and captions', () {
    expect(
      giftGreetingOf(recipientName: 'دانا', senderName: 'از طرف امیر'),
      'تقدیم به دانا، از طرف امیر.',
    );
    expect(
      giftGreetingOf(recipientName: '', senderName: ''),
      'تقدیم به شما، از طرف یک دوست.',
    );
    expect(normalizeGiftTranslator('نیما م. اشرفی'), 'ترجمه‌ی نیما م. اشرفی');
    expect(
      normalizeGiftTranslator('ترجمه‌ی نیما م. اشرفی'),
      'ترجمه‌ی نیما م. اشرفی',
    );
    expect(
      giftDownloadFilename(slug: 'exit-west', code: 'gift-1234-abcd'),
      'asb-gift-exit-west-GIFT-1234-ABCD.png',
    );
    expect(
      buildGiftReadOnlyShareCaption(
        bookTitle: 'خروجی غربی',
        recipientName: 'دانا',
        senderName: 'امیر',
      ),
      '🎁 تقدیم به دانا، از طرف امیر.\n«خروجی غربی» | نشر اسب\nasbpub.org/library',
    );
  });

  test('GiftCardRenderer.renderPng renders exact 1760x1120 PNG', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bytes = await GiftCardRenderer.renderPng(
      bookTitle: 'تکلیف آدم: قصه‌ی لغت‌نامه',
      author: 'آلبرتو مانگل',
      translator: 'نیما م. اشرفی',
      recipientName: 'مهتاب',
      senderName: 'امیر',
      message: 'بهترین آرزوها برای خواندن این اثر.',
      giftCode: 'GIFT-7788-KLMN',
      themeId: 'paper',
    );
    expect(bytes, isNotNull);
    expect(bytes!.lengthInBytes, greaterThan(1000));

    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 1760);
    expect(frame.image.height, 1120);
    frame.image.dispose();
  });

  test('buildQuoteShareCaption and buildWorkShareCaption strip query and fragment params', () {
    final quoteCaption = buildQuoteShareCaption(
      title: 'خروجی غربی',
      author: 'محسن حامد',
      canonicalUrl:
          'https://www.asbpub.org/novel/mohsin-hamid/exit-west?payment=gift_success#ch2',
    );
    expect(
      quoteCaption,
      contains('https://www.asbpub.org/novel/mohsin-hamid/exit-west'),
    );
    expect(quoteCaption.contains('payment='), isFalse);
    expect(quoteCaption.contains('#ch2'), isFalse);

    final workCaption = buildWorkShareCaption(
      title: 'خروجی غربی',
      isPremium: true,
      canonicalUrl: 'https://www.asbpub.org/novel/mohsin-hamid/exit-west?foo=bar',
      author: 'محسن حامد',
      translator: 'مهدی یزدانی',
    );
    expect(
      workCaption,
      '«خروجی غربی» را در نشر اسب بخوانید:\n'
      'https://www.asbpub.org/novel/mohsin-hamid/exit-west\n'
      'نوشته‌ی محسن حامد\n'
      'ترجمه‌ی مهدی یزدانی',
    );
  });

  testWidgets('AsbDiscountCodeField re-validates on tier switch and shows errors',
      (tester) async {
    final fakePayment = _MockDiscountPaymentService();
    String tier = 'standard';
    DiscountPreviewResult? currentDiscount;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePayment)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: Column(
                children: [
                  AsbDiscountCodeField(
                    slug: 'exit-west',
                    tier: tier,
                    lane: 'rial',
                    onChanged: (d) => currentDiscount = d,
                  ),
                  TextButton(
                    onPressed: () => setState(() => tier = 'special'),
                    child: const Text('تغییر به ویژه'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('کد تخفیف دارید؟'));
    await tester.pumpAndSettle();

    expect(find.text('کد تخفیف خود را بنویسید…'), findsOneWidget);
    expect(find.text('مثلاً: NOROOZ30'), findsNothing);

    await tester.enterText(find.byType(TextField), 'no_special');
    await tester.tap(find.text('اعمال'));
    await tester.pumpAndSettle();

    expect(currentDiscount?.code, 'NO_SPECIAL');
    expect(find.textContaining('اعمال شد'), findsOneWidget);
    expect(find.textContaining('—'), findsNothing);
    final arrowIcon = tester.widget<Icon>(find.byIcon(Icons.west_rounded));
    expect(arrowIcon.textDirection, TextDirection.ltr);
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);

    await tester.tap(find.text('تغییر به ویژه'));
    await tester.pumpAndSettle();

    expect(currentDiscount, isNull);
    expect(find.text('این کد برای حمایت ویژه فعال نیست.'), findsOneWidget);
  });

  testWidgets('CheckoutSheet unlocks immediately on 100% discount code',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final fakePayment = _MockDiscountPaymentService();
    var unlockedCalled = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePayment)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => CheckoutSheet(
                      slug: 'exit-west',
                      title: 'خروجی غربی',
                      price: 60000,
                      specialPrice: 120000,
                      onUnlocked: () => unlockedCalled = true,
                    ),
                  ),
                  child: const Text('باز کردن پرداخت'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کردن پرداخت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final toggle = find.text('کد تخفیف دارید؟');
    final vpnNote = find.text('لطفاً قبل از پرداخت فیلترشکن خود را خاموش کنید. 💛');
    expect(vpnNote, findsOneWidget);
    expect(
      tester.getTopLeft(vpnNote).dy,
      greaterThan(tester.getTopLeft(toggle).dy),
    );
    await tester.ensureVisible(toggle);
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byType(TextField), 'FREE100');
    await tester.tap(find.text('اعمال'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(vpnNote, findsNothing);
    expect(find.text('دریافت رایگان با کد تخفیف'), findsOneWidget);
    final freeBtn = find.text('دریافت رایگان با کد تخفیف');
    await tester.ensureVisible(freeBtn);
    await tester.pump();
    await tester.tap(freeBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(unlockedCalled, isTrue);
    expect(fakePayment.initCalls.single['discountCode'], 'FREE100');
  });

  testWidgets('GiftCheckoutSheet shows tier cards, 140-char counter, and discount field',
      (tester) async {
    final fakePayment = _MockDiscountPaymentService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePayment)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: GiftCheckoutSheet(
              slug: 'exit-west',
              title: 'خروجی غربی',
              price: 60000,
              specialPrice: 120000,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('قیمت پایه'), findsOneWidget);
    expect(find.text('حمایت ویژه'), findsOneWidget);
    expect(
      find.text('پس از پرداخت، کارت و کد هدیه در همین پنجره آماده می‌شود تا برای گیرنده بفرستید.'),
      findsNothing,
    );
    expect(find.textContaining('—'), findsNothing);
    expect(find.text('ایمیل یا شماره‌ی گیرنده (اختیاری)'), findsOneWidget);
    final noteLabel = find.text('یادداشت برای گیرنده (اختیاری)');
    final senderLabel = find.text('نام شما (فرستنده)');
    expect(noteLabel, findsOneWidget);
    expect(senderLabel, findsOneWidget);
    expect(
      tester.getTopLeft(noteLabel).dy,
      lessThan(tester.getTopLeft(senderLabel).dy),
    );
    expect(find.text('۱۴۰ نویسه باقی‌مانده'), findsOneWidget);
    expect(find.text('کد تخفیف دارید؟'), findsOneWidget);
    expect(find.byType(AsbGiftCard), findsNothing);
  });

  testWidgets('Sender gift preview renders 5 two-tone swatches and 3 action buttons',
      (tester) async {
    const pendingSent = LibraryGiftItem(
      code: 'GIFT-7777-8888',
      status: 'pending',
      contentSlug: 'exit-west',
      workTitle: 'خروجی غربی',
      workCreator: 'محسن حامد',
      workTranslator: 'امیرمحمد شیرازیان',
      senderName: 'امیر',
      recipientName: 'دانا',
      message: 'تقدیم به تو.',
      cardTheme: 'night',
      isSent: true,
      canEdit: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showAsbGiftCardPreviewSheet(
                    ctx,
                    gift: pendingSent,
                    readOnly: false,
                  ),
                  child: const Text('باز کردن کارت'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('باز کردن کارت'));
    await tester.pumpAndSettle();

    expect(find.text('کارت هدیه‌ی شما آماده است'), findsOneWidget);
    expect(
      find.text('تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.'),
      findsOneWidget,
    );
    expect(find.byType(AsbGiftThemeSwatches), findsOneWidget);
    expect(find.text('فرستادن کارت و متن هدیه'), findsOneWidget);
    expect(find.text('بارگیری تصویر کارت'), findsOneWidget);
    expect(find.text('کپی متن و لینک'), findsOneWidget);
  });

  testWidgets(
      'AsbGiftThemeSwatches arranges all 5 swatches on one horizontal row',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: AsbGiftThemeSwatches(
              selectedId: 'night',
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final ys = [
      for (final p in GiftCardPalette.all)
        tester.getCenter(find.byTooltip(p.label)).dy,
    ];
    for (final y in ys) {
      expect((y - ys.first).abs(), lessThan(2.0));
    }
  });

  testWidgets(
      'showAsbPurchaseThanksDialog renders thank-you message with beating heart and closes cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showAsbPurchaseThanksDialog(
                ctx,
                autoCloseDelay: const Duration(seconds: 5),
              ),
              child: const Text('تشکر'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('تشکر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.textContaining('امیدواریم از خواندن این اثر لذت ببرید.'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.heartFilled,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('بستن'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.textContaining('امیدواریم از خواندن این اثر لذت ببرید.'),
      findsNothing,
    );
  });

  test('AsbAppLinkHandler resolves /library?gift=CODE on apex and www domains',
      () {
    final apex = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://asbpub.org/library?gift=GIFT-1234-ABCD'),
    );
    final www = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/library?gift=GIFT-1234-ABCD'),
    );
    expect(apex?.routePath, '/gift/GIFT-1234-ABCD');
    expect(www?.routePath, '/gift/GIFT-1234-ABCD');
  });

  testWidgets(
      'TipSheet formats translator role, uses close icon, omits duplicate chips, and honors sepia theme',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.sepia(),
          home: const Scaffold(
            body: TipSheet(
              slug: 'the-skull',
              creatorName: 'امیرمحمد شیرازیان',
              workTitle: 'جمجمه',
              isTranslator: true,
              initialAmount: 40000,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('امیرمحمد شیرازیان، مترجم «جمجمه»'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is AsbSvgIcon && w.svg == AsbIcons.close),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AsbSvgIcon && w.svg == AsbIcons.chevronDown,
      ),
      findsNothing,
    );
    final sheetContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(TipSheet),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).color ==
                      AsbColors.sepiaSurface,
            ),
          )
          .first,
    );
    expect(
      (sheetContainer.decoration! as BoxDecoration).color,
      AsbColors.sepiaSurface,
    );
  });

  testWidgets('GiftCheckoutSheet renders admin instant card on frame 0 when cached',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AsbRoleCache.clear();
    AsbRoleCache.setKnownAdmin('u-admin', true);
    addTearDown(AsbRoleCache.clear);
    final fakePayment = _MockDiscountPaymentService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_TestAdminAuthNotifier.new),
          paymentServiceProvider.overrideWithValue(fakePayment),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Scaffold(
            body: GiftCheckoutSheet(
              slug: 'the-phoenix',
              title: 'نامه به ققنوس',
              price: 60000,
              specialPrice: 120000,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('صدور آنی کارت هدیه (مدیر)'), findsOneWidget);
    expect(find.text('قیمت پایه'), findsNothing);
  });
}
