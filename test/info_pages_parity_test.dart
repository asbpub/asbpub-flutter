import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/pages/info_pages_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapScreen(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: AsbTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

Future<void> _pumpFramed(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(_wrapScreen(child));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('Collab page renders 1:1 header, 5 sections, and form CTA',
      (tester) async {
    await _pumpFramed(
      tester,
      const AsbInfoPageScreen(kind: AsbInfoPageKind.collab),
    );

    expect(find.text('همکاری با ما'), findsOneWidget);
    for (final heading in const [
      '۱. ساختار انتشار اثر',
      '۲. معیارهای ویرایشی و آماده‌سازی متن',
      '۳. اطلاعات و مشخصات موردنیاز',
      '۴. زمان‌بندی بررسی آثار',
      '۵. قرارداد و حقوق مادی',
    ]) {
      await tester.scrollUntilVisible(
        find.text(heading),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(heading), findsOneWidget);
    }

    await tester.scrollUntilVisible(
      find.text('ورود به فرم ارسال اثر'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('ورود به فرم ارسال اثر'), findsOneWidget);
  });

  testWidgets('Privacy page renders 1:1 header and all 9 numbered sections',
      (tester) async {
    await _pumpFramed(
      tester,
      const AsbInfoPageScreen(kind: AsbInfoPageKind.privacy),
    );

    expect(find.text('حریم خصوصی'), findsOneWidget);
    for (final sectionTitle in const [
      '۱. چه اطلاعاتی از شما نگه می‌داریم',
      '۲. چرا این اطلاعات را نگه می‌داریم',
      '۳. چه کسانی به این اطلاعات دسترسی دارند',
      '۴. این اطلاعات را چه مدت نگه می‌داریم',
      '۵. خرید، پرداخت و سابقه‌ی مالی',
      '۶. دیدگاه‌ها، کارت‌های هدیه و خبرنامه',
      '۷. حذف حساب کاربری',
      '۸. کوکی‌ها و حافظه‌ی محلی',
      '۹. تماس با ما',
    ]) {
      await tester.scrollUntilVisible(
        find.text(sectionTitle),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(sectionTitle), findsOneWidget);
    }
  });

  testWidgets('About page renders 1:1 title and signature', (tester) async {
    await _pumpFramed(
      tester,
      const AsbInfoPageScreen(kind: AsbInfoPageKind.about),
    );

    expect(find.text('من رؤیایی دارم'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('امیرمحمد شیرازیان'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('۱۰ تیرماه ۱۴۰۵'), findsOneWidget);
  });

  testWidgets('Contact page renders Telegram CTA, logged-out email hint, and validation toast',
      (tester) async {
    await _pumpFramed(
      tester,
      const ContactPageScreen(),
    );

    expect(find.text('ارتباط با ما'), findsOneWidget);
    expect(find.text('ورود به تلگرام'), findsOneWidget);
    expect(
      find.text('این بخش پس از ورود | ثبت‌نام خودکار پُر می‌شود.'),
      findsOneWidget,
    );

    final submitBtn = find.widgetWithText(InkWell, 'ارسال ایمیل');
    await tester.scrollUntilVisible(
      submitBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('لطفاً این بخش را پُر کنید.'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('اطلاعات تماس رسمی'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('اطلاعات تماس رسمی'), findsOneWidget);
    expect(find.text('امیرمحمد شیرازیان (نشر اسب)'), findsOneWidget);
    expect(find.text('۰۹۳۰۶۴۷۷۷۴۱'), findsOneWidget);
    expect(find.text('۳۷۳۱۷۵۳۶۶۱'), findsOneWidget);
    expect(find.text('همه‌روزه از ساعت ۹ تا ۲۱'), findsOneWidget);
  });

  testWidgets('Terms page renders 1:1 header, all 7 legal sections, and official Enamad details',
      (tester) async {
    await _pumpFramed(
      tester,
      const AsbInfoPageScreen(kind: AsbInfoPageKind.terms),
    );

    expect(find.text('قوانین و مقررات'), findsOneWidget);
    for (final heading in const [
      '۱. مشخصات ارائه‌دهنده‌ی خدمات (ماده‌ی ۳۳ قانون تجارت الکترونیکی)',
      '۲. مشخصات آثار دیجیتال و اطلاعات پیش از خرید (ماده‌ی ۳۳ قانون تجارت الکترونیکی)',
      '۳. پرداخت و تحویل آنی',
      '۴. حق انصراف، لغو سفارش و بازگشت وجه (ماده‌ی ۳۷ و ۳۸ قانون تجارت الکترونیکی)',
      '۵. حساب کاربری و کارت‌های هدیه',
      '۶. حقوق مالکیت فکری و استفاده‌ی مجاز',
      '۷. پشتیبانی، پیگیری و ثبت شکایات',
    ]) {
      await tester.scrollUntilVisible(
        find.text(heading),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(heading), findsOneWidget);
    }
    expect(find.textContaining('۰۹۳۰۶۴۷۷۷۴۱'), findsWidgets);
    expect(find.textContaining('۳۷۳۱۷۵۳۶۶۱'), findsWidgets);
    expect(find.textContaining('asbpub.official@gmail.com'), findsWidgets);
  });
}
