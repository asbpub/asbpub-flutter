import 'package:asbpub_app/core/config/app_config.dart';
import 'package:asbpub_app/core/models/creator_model.dart';
import 'package:asbpub_app/core/models/series_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppConfig resolves relative and absolute URLs cleanly', () {
    expect(
      AppConfig.resolveSiteUrl('/images/cover.webp'),
      'https://www.asbpub.org/images/cover.webp',
    );
    expect(
      AppConfig.resolveSiteUrl('images/cover.webp'),
      'https://www.asbpub.org/images/cover.webp',
    );
    expect(
      AppConfig.resolveSiteUrl('https://cdn.example.com/a.webp'),
      'https://cdn.example.com/a.webp',
    );
    expect(AppConfig.resolveSiteUrl(''), '');
  });

  test('WorkSummary parses books.json payload accurately', () {
    final work = WorkSummary.fromJson({
      'book_id': 'exit-west',
      'slug': 'exit-west',
      'title': 'خروجی غربی',
      'author': 'محسن حامد',
      'translator': 'امیرمحمد شیرازیان',
      'url': '/novel/mohsin-hamid/exit-west',
      'key': '/main/novel/mohsin-hamid/exit-west',
      'cover': '/images/covers/exit-west.webp',
      'category': 'novel',
      'is_premium': true,
      'price': 90000,
      'is_reader_enabled': true,
    });

    expect(work.slug, 'exit-west');
    expect(work.isPremium, isTrue);
    expect(work.price, 90000);
    expect(work.fullCoverUrl, 'https://www.asbpub.org/images/covers/exit-west.webp');
    expect(work.toJson()['key'], '/main/novel/mohsin-hamid/exit-west');
  });

  test('WorkDetail parses free and premium payloads cleanly', () {
    final detail = WorkDetail.fromJson({
      'book_id': 'b2',
      'slug': 'exit-west',
      'title': 'خروجی غربی',
      'author': 'محسن حامد',
      'author_list': ['محسن حامد'],
      'is_premium': true,
      'price': 90000,
      'active_price': 90000,
      'paypal': true,
      'paypal_price': 4.5,
      'is_reader_enabled': true,
      'teaser_html': '<p id="p-11112222">نمونه</p>',
      'content_html': '',
      'locked_headings': [
        {'level': 'h2', 'text': 'فصل دوم'},
      ],
    });

    expect(detail.isPremium, isTrue);
    expect(detail.contentHtml, isEmpty);
    expect(detail.teaserHtml, contains('p-11112222'));
    expect(detail.lockedHeadings, hasLength(1));
    expect(detail.lockedHeadings.first.text, 'فصل دوم');
    expect(detail.paypalPrice, 4.5);
  });

  test('SeriesModel and CreatorModel parse nested work lists', () {
    final series = SeriesModel.fromJson({
      'slug': 'nightmares',
      'name': 'کابوس‌ها',
      'author': 'فردریک براون',
      'author_slug': 'fredric-brown',
      'author_count': 1,
      'translator': 'امیرمحمد شیرازیان',
      'translator_slug': 'amirmohammad-shirazian',
      'translator_count': 1,
      'works': [
        {
          'book_id': '1',
          'slug': 'nightmare-in-gray',
          'order': 1,
          'title': 'کابوس خاکستری',
          'author': 'فردریک براون',
          'translator': 'امیرمحمد شیرازیان',
          'url': '/short-story/fredric-brown/nightmare-in-gray',
          'key': '/main/short-story/single/fredric-brown/nightmare-in-gray',
          'cover': '/images/1.webp',
          'category': 'short-story/single',
          'is_premium': false,
          'price': 0,
          'reading_time': 7,
        },
      ],
    });

    expect(series.slug, 'nightmares');
    expect(series.works.single.order, 1);

    final creator = CreatorModel.fromJson({
      'name': 'فردریک براون',
      'slug': 'fredric-brown',
      'image': '/images/creators/fredric-brown.jpg',
      'roles': ['نویسنده'],
      'socials': {'website': 'https://example.com'},
      'bio_html': '<p>زندگینامه</p>',
      'authored_works': [
        {
          'slug': 'nightmare-in-gray',
          'title': 'کابوس خاکستری',
          'url': '/short-story/fredric-brown/nightmare-in-gray',
          'cover': '/images/1.webp',
          'category': 'short-story/single',
          'is_premium': false,
          'price': 0,
        },
      ],
      'translated_works': const [],
      'edited_works': const [],
      'designed_works': const [],
    });

    expect(creator.totalWorksCount, 1);
    expect(
      creator.fullImageUrl,
      'https://www.asbpub.org/images/creators/fredric-brown.jpg',
    );
  });

  test('WorkDetail extracts clean excerpt/quote strings from Map entries', () {
    final detail = WorkDetail.fromJson({
      'slug': 'letter-to-a-phoenix',
      'title': 'نامه به ققنوس',
      'excerpts': [
        {
          'text': 'حرف‌های زیادی است که باید بگویم.{: #p-101 }\nشاید برای آخرین بار.[^fn1]',
          'source': 'راوی',
        },
        {
          'html': '<p>پاراگراف &laquo;اول&raquo;</p>',
        },
        'برش متنی ساده',
      ],
      'quotes': [
        {'quote': 'نقل قول اول'},
      ],
    });

    expect(detail.excerpts, hasLength(3));
    expect(detail.excerpts[0], 'حرف‌های زیادی است که باید بگویم.\nشاید برای آخرین بار.');
    expect(detail.excerpts[0], isNot(contains('{text:')));
    expect(detail.excerpts[1], 'پاراگراف «اول»');
    expect(detail.excerpts[2], 'برش متنی ساده');
    expect(detail.quotes, ['نقل قول اول']);
    expect(detail.excerptItems, hasLength(3));
    expect(detail.excerptItems[0].source, 'راوی');
    expect(detail.excerptItems[1].source, isEmpty);
  });
}
