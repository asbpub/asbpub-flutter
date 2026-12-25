import 'dart:io';

import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/utils/topic_taxonomy.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/shared/widgets/asb_feedback_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WorkSummary _makeWork({
  required String slug,
  String title = 'اثر آزمایشی',
  String author = 'نویسنده‌ی آزمایشی',
  String authorsPlain = '',
  String translator = '',
  String category = 'short-story/single',
}) {
  final url = '/$category/$slug';
  return WorkSummary(
    bookId: slug,
    slug: slug,
    title: title,
    author: author,
    authorsPlain: authorsPlain.isEmpty ? author : authorsPlain,
    translator: translator,
    category: category,
    url: url,
    key: url,
    cover: '/images/covers/$slug.webp',
    isPremium: false,
    price: 0,
    isReaderEnabled: true,
  );
}

void main() {
  group('topic_taxonomy', () {
    test('separates literary geography from thematic topics and excludes creators', () {
      final books = [
        _makeWork(slug: 'w1', author: 'فیلیپ کی. دیک', category: 'short-story/single'),
        _makeWork(slug: 'w2', author: 'محسن حامد', category: 'novel'),
        _makeWork(slug: 'm1', author: 'گرگ ریکمن', category: 'magazine'),
        _makeWork(slug: 'm2', author: 'کن گلدر', category: 'magazine'),
      ];
      final tagsBySlug = {
        'w1': ['علمی‌تخیلی', 'ادبیات آمریکا', 'فیلیپ کی. دیک', 'ادبیات داستانی', 'تک‌برچسب'],
        'w2': ['علمی‌تخیلی', 'ادبیات پاکستان', 'ادبیات اقلیمی', 'ادبیات عامه‌پسند'],
        'm1': ['نویسندگی', 'ادبیات آمریکا', 'فیلیپ کی. دیک', 'ارنست همینگوی'],
        'm2': ['علمی‌تخیلی', 'نویسندگی', 'کتاب‌خوانی'],
      };

      expect(isLiteraryGeographyTag('ادبیات آمریکا'), isTrue);
      expect(isLiteraryGeographyTag('ادبیات فارسی'), isTrue);
      expect(isLiteraryGeographyTag('ادبیات داستانی'), isFalse);
      expect(isLiteraryGeographyTag('ادبیات اقلیمی'), isFalse);
      expect(isLiteraryGeographyTag('ادبیات عامه‌پسند'), isFalse);

      final home = buildHomeTopicBuckets(books, tagsBySlug);
      expect(home.geography.map((e) => e.name), ['ادبیات آمریکا', 'ادبیات پاکستان']);
      expect(home.topics.map((e) => e.name), isNot(contains('فیلیپ کی. دیک')));
      expect(home.topics.map((e) => e.name), isNot(contains('ارنست همینگوی')));
      expect(home.topics.first.name, 'علمی‌تخیلی');
      expect(home.topics.first.count, 3);

      final creators = collectCreatorTagNames(books);
      final magTopics = buildMagazineTopics(
        books.where((b) => b.category == 'magazine').toList(),
        tagsBySlug,
        creators,
      );
      expect(magTopics.map((e) => e.name), ['نویسندگی', 'علمی‌تخیلی', 'کتاب‌خوانی']);

      final magSections = buildMagazineSections(
        books.where((b) => b.category == 'magazine').toList(),
        {'m1': 'گفت‌وگو', 'm2': 'مقاله'},
      );
      expect(magSections.length, 2);
      expect(magSections.map((e) => e.name).toSet(), {'گفت‌وگو', 'مقاله'});

      final dir = buildAllTagDirectory(books, tagsBySlug);
      expect(dir.topics.map((e) => e.name), ['علمی‌تخیلی', 'نویسندگی']);
      expect(dir.geography.map((e) => e.name), ['ادبیات آمریکا', 'ادبیات پاکستان']);
      expect(dir.other.map((e) => e.name), isNot(contains('فیلیپ کی. دیک')));
      expect(dir.other.map((e) => e.name), isNot(contains('ارنست همینگوی')));
      expect(dir.other.map((e) => e.name), contains('تک‌برچسب'));
    });
  });

  group('checkout & scrollbar contracts', () {
    test('CheckoutSheet removes درگاه بانکی شتاب and باز کردن دوباره درگاه', () {
      final src = File('lib/features/commerce/checkout_sheet.dart').readAsStringSync();
      expect(src.contains('درگاه بانکی شتاب'), isFalse);
      expect(src.contains('باز کردن دوباره درگاه'), isFalse);
      expect(src.contains('پرداخت آنلاین'), isTrue);
      expect(src.contains('پرداخت تازه'), isTrue);
      expect(src.contains('asbUnlockedOrderSlugNotifier'), isTrue);
      expect(src.contains('checkOwnership'), isTrue);
    });

    test('AsbScrollBehavior anchors vertical scrollbars to right on mobile and desktop', () {
      final src = File('lib/core/theme/asb_scroll_behavior.dart').readAsStringSync();
      expect(
        RegExp(r'ScrollbarOrientation\.right').allMatches(src).length,
        greaterThanOrEqualTo(2),
      );
    });
  });

  group('AsbFeedbackSheet', () {
    testWidgets('renders approved title, subtitle, chip order, and guest contact field', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_FakeLoggedOutAuthNotifier.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AsbFeedbackSheet(currentRoute: '/profile')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('پیشنهاد شما و گزارش مشکل'), findsOneWidget);
      expect(
        find.text(
          'اگر در برنامه یا وبگاه خطایی دیده‌اید یا پیشنهادی برای بهتر شدن آن دارید، با ما در میان بگذارید.',
        ),
        findsOneWidget,
      );
      expect(find.text('پیشنهاد و بهبود'), findsOneWidget);
      expect(find.text('گزارش مشکل'), findsOneWidget);
      expect(find.text('غلط املایی یا تایپی'), findsOneWidget);
      expect(find.text('ایمیل یا شناسه‌ی تلگرام (اختیاری، برای پاسخ)'), findsOneWidget);
      expect(find.textContaining('ارسال خودکار مشخصات فنی'), findsNothing);
    });
  });
}

class _FakeLoggedOutAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}
