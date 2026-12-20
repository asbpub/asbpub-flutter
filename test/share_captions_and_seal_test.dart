import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asbpub_app/features/gift/gift_card_widget.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/work/work_share_card.dart';
import 'package:asbpub_app/shared/widgets/asb_reading_lamp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('buildQuoteShareCaption', () {
    test('formats free work caption with credits and reading time', () {
      final caption = buildQuoteShareCaption(
        title: 'تکلیف آدم: قصه‌ی لغت‌نامه',
        author: 'آلبرتو مانگِل',
        translator: 'نیما م. اشرفی',
        editor: 'دلبر یزدان‌پناه',
        canonicalUrl:
            'https://www.asbpub.org/non-fiction/alberto-manguel/adams-task-a-dictionary-story',
        isPremium: false,
        readingTimeMinutes: 23,
      );
      expect(
        caption,
        'گزیده‌ای از «تکلیف آدم: قصه‌ی لغت‌نامه» نوشته‌ی آلبرتو مانگِل\n'
        '▪\n'
        'ترجمه‌ی نیما م. اشرفی | ویراسته‌ی دلبر یزدان‌پناه\n'
        '▪\n'
        'در نشر اسب رایگان بخوانید:\n'
        'https://www.asbpub.org/non-fiction/alberto-manguel/adams-task-a-dictionary-story\n'
        'زمان مطالعه: ۲۳ دقیقه',
      );
    });

    test('formats paid work caption with می‌توانید and handles upcoming/missing credits', () {
      final paid = buildQuoteShareCaption(
        title: 'برخی جنبه‌های داستان کوتاه',
        author: 'خولیو کورتاسار',
        translator: 'نیما م. اشرفی',
        editor: 'امیرمحمد شیرازیان',
        canonicalUrl:
            'https://www.asbpub.org/non-fiction/julio-cortazar/some-aspects-of-the-short-story',
        isPremium: true,
        readingTimeText: 'زمان مطالعه: ۱۲ دقیقه',
      );
      expect(
        paid,
        contains('بخشی از این اثر را می‌توانید رایگان در نشر اسب بخوانید:'),
      );
      expect(paid, endsWith('زمان مطالعه: ۱۲ دقیقه'));

      final upcoming = buildQuoteShareCaption(
        title: 'اثری در راه',
        canonicalUrl: 'https://www.asbpub.org/fiction/soon',
        isUpcoming: true,
      );
      expect(
        upcoming,
        'گزیده‌ای از «اثری در راه»\n'
        '▪\n'
        'در نشر اسب بخوانید:\n'
        'https://www.asbpub.org/fiction/soon',
      );
    });
  });

  group('buildGiftShareCaption', () {
    test('formats gift caption 1:1 with website giftText', () {
      final full = buildGiftShareCaption(
        code: 'gift-esqg-26hk',
        recipientName: 'پویا',
        senderName: 'از طرف نشر اسب',
      );
      expect(
        full,
        '🎁 تقدیم به پویا، از طرف نشر اسب.\n\n'
        '🔑 کد هدیه: GIFT-ESQG-26HK\n\n'
        '🔗 دریافت:\n'
        'asbpub.org/library?gift=GIFT-ESQG-26HK\n\n'
        '💬 اگر مشکلی پیش آمد پشتیبانی اسب همیشه همراه شماست:\n'
        't.me/asb_pub_billing',
      );

      final anon = buildGiftShareCaption(code: 'GIFT-ABCD-1234');
      expect(anon, startsWith('🎁 تقدیم به شما، از طرف یک دوست.'));
    });
  });

  group('sealProgressForStreak', () {
    test('maps streak days cleanly into circular sweep ratio', () {
      expect(sealProgressForStreak(0), 0.0);
      expect(sealProgressForStreak(1), closeTo(1 / 7, 1e-6));
      expect(sealProgressForStreak(3), closeTo(3 / 7, 1e-6));
      expect(sealProgressForStreak(7), 1.0);
      expect(sealProgressForStreak(15), 1.0);
    });
  });

  group('QuoteCardRenderer & WorkShareCardRenderer', () {
    test('QuoteCardRenderer outputs exact 1200x1680 PNG for short and long quotes', () async {
      final longBytes = await QuoteCardRenderer.renderPng(
        quote:
            'در مدرسه کنجکاوی را در ما می‌پروراندند. کافی بود از معلمی معنای واژه‌ای را بپرسیم تا بشنویم: «خودت در لغت‌نامه پیدایش کن!» هیچ‌وقت این پاسخ را به‌حساب تنبیه نمی‌گذاشتیم.',
        bookTitle: 'تکلیف آدم: قصه‌ی لغت‌نامه',
        author: 'آلبرتو مانگِل',
        theme: QuoteCardThemeSpec.byId('dark'),
      );
      expect(longBytes, isNotNull);
      final codec1 = await ui.instantiateImageCodec(Uint8List.fromList(longBytes!));
      final frame1 = await codec1.getNextFrame();
      expect(frame1.image.width, 1200);
      expect(frame1.image.height, 1680);
      frame1.image.dispose();

      final shortBytes = await QuoteCardRenderer.renderPng(
        quote: 'یک سطر کوتاه برای آزمون تراز راست.',
        bookTitle: 'اثری کوتاه',
        author: 'نویسنده',
        theme: QuoteCardThemeSpec.byId('light'),
      );
      expect(shortBytes, isNotNull);
      final codec2 = await ui.instantiateImageCodec(Uint8List.fromList(shortBytes!));
      final frame2 = await codec2.getNextFrame();
      expect(frame2.image.width, 1200);
      expect(frame2.image.height, 1680);
      frame2.image.dispose();
    });

    test('WorkShareCardRenderer preserves 1080x1080 dimensions with new cardUi weights', () async {
      final bytes = await WorkShareCardRenderer.renderPng(
        title: 'تکلیف آدم: قصه‌ی لغت‌نامه',
        author: 'آلبرتو مانگِل',
        translator: 'نیما م. اشرفی',
        isMagazine: true,
      );
      expect(bytes, isNotNull);
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes!));
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1080);
      expect(frame.image.height, 1080);
      frame.image.dispose();
    });
  });
}
