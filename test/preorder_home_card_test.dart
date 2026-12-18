import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/providers/currency_preference.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/home/widgets/free_week_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PreorderItem _buildSampleItem({
  required String releaseIso,
}) =>
    PreorderItem(
      bookId: 'pre-exit-west',
      slug: 'exit-west',
      title: 'خروجی غربی',
      homeTitle: 'خروجی غربی',
      author: 'محسن حامد',
      translator: 'امیرمحمد شیرازیان',
      category: 'novel',
      categoryTitle: 'رمان',
      url: '/novel/mohsin-hamid/exit-west',
      key: '/novel/mohsin-hamid/exit-west',
      cover: '',
      originalCover: '',
      releaseIso: releaseIso,
      formattedRelease: '۲۰ دی ۱۴۰۵',
      teaser: '',
      hook: '',
      summary: '',
      price: 150000,
      preorderPrice: 120000,
      activePrice: 120000,
      paypal: true,
      paypalPrice: 3.99,
      priceEur: 4.99,
      landing: true,
      excerpts: const [],
      quotes: const [],
      timeline: const [],
      accolades: const [],
      why: const [],
      faq: const [],
      theme: const {},
    );

Widget _wrapCard({
  required ThemeData theme,
  required PreorderItem item,
  required int soldCount,
  VoidCallback? onTap,
}) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          child: AsbPreorderHomeCard(
            item: item,
            soldCount: soldCount,
            onTap: onTap ?? () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() {
    AsbCurrencyPreference.preferEuro.value = false;
  });

  testWidgets(
      'AsbPreorderHomeCard shows Toman inside Iran, Persian Euro abroad, and social proof threshold >= 10',
      (tester) async {
    final futureIso = DateTime.now()
        .toUtc()
        .add(const Duration(days: 6, hours: 4))
        .toIso8601String();
    final item = _buildSampleItem(releaseIso: futureIso);

    // Iran user + below threshold (9 buyers -> pill hidden)
    AsbCurrencyPreference.preferEuro.value = false;
    await tester.pumpWidget(
      _wrapCard(theme: AsbTheme.light(), item: item, soldCount: 9),
    );
    await tester.pump();

    expect(find.text('پیش‌خرید'), findsOneWidget);
    expect(find.text('خروجی غربی'), findsOneWidget);
    expect(find.text('اثر محسن حامد'), findsOneWidget);
    expect(find.text('ترجمه‌ی امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('پیش‌خرید کنید'), findsOneWidget);
    expect(find.text('۱۲۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.text('۱۵۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.textContaining('یورو'), findsNothing);
    expect(find.textContaining('نفر تا امروز پیش‌خرید کرده‌اند'), findsNothing);
    expect(find.text('زمان باقی‌مانده تا انتشار:'), findsOneWidget);
    expect(find.text('روز'), findsOneWidget);
    expect(find.text('ساعت'), findsOneWidget);
    expect(find.text('دقیقه'), findsOneWidget);
    expect(find.text('ثانیه'), findsOneWidget);

    // Switch live to Abroad -> ONLY Persian Euro appears (no € sign, no Toman)
    AsbCurrencyPreference.preferEuro.value = true;
    await tester.pump();
    expect(find.text('۳٫۹۹ یورو'), findsOneWidget);
    expect(find.text('۴٫۹۹ یورو'), findsOneWidget);
    expect(find.textContaining('تومان'), findsNothing);
    expect(find.textContaining('€'), findsNothing);

    // Dark theme + soldCount >= 10 shows beating heart proof pill
    await tester.pumpWidget(
      _wrapCard(theme: AsbTheme.dark(), item: item, soldCount: 24),
    );
    await tester.pump();
    expect(find.byType(AsbAnimatedBeatingHeartIcon), findsOneWidget);
    expect(find.text('۲۴ نفر تا امروز پیش‌خرید کرده‌اند'), findsOneWidget);

    // Dispose cleanly to stop countdown timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
