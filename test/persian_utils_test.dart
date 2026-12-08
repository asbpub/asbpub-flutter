import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:asbpub_app/features/search/search_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PersianUtils converts digits and formats toman cleanly', () {
    expect(PersianUtils.toPersianDigits('1405/08/29'), '۱۴۰۵/۰۸/۲۹');
    expect(PersianUtils.toLatinDigits('۰۹۱۲۳۴۵۶۷۸۹'), '09123456789');
    expect(PersianUtils.formatToman(0), 'رایگان');
    expect(PersianUtils.formatToman(90000), '۹۰٬۰۰۰ تومان');
    expect(PersianUtils.formatToman(1250000), '۱٬۲۵۰٬۰۰۰ تومان');
  });

  test('PersianUtils normalizes all valid Iranian mobile formats', () {
    expect(PersianUtils.normalizeIranPhone('09123456789'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('۰۹۱۲۳۴۵۶۷۸۹'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('9123456789'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('+989123456789'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('00989123456789'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('0912 345 6789'), '+989123456789');
    expect(PersianUtils.normalizeIranPhone('08123456789'), isNull);
    expect(PersianUtils.normalizeIranPhone('12345'), isNull);
  });

  test('filterWorksByQuery tolerates ZWNJ, spaces, and Arabic characters', () {
    const books = [
      WorkSummary(
        bookId: '1',
        slug: 'dont-look-behind-you',
        title: 'پشت‌سرت را نگاه نکن',
        author: 'فردریک براون',
        translator: 'امیرمحمد شیرازیان',
        url: '/short-story/fredric-brown/dont-look-behind-you',
        key: '/main/short-story/single/fredric-brown/dont-look-behind-you',
        cover: '',
        category: 'short-story/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: true,
      ),
      WorkSummary(
        bookId: '2',
        slug: 'exit-west',
        title: 'خروجی غربی',
        author: 'محسن حامد',
        translator: 'امیرمحمد شیرازیان',
        url: '/novel/mohsin-hamid/exit-west',
        key: '/main/novel/mohsin-hamid/exit-west',
        cover: '',
        category: 'novel',
        isPremium: true,
        price: 90000,
        isReaderEnabled: true,
      ),
    ];

    expect(filterWorksByQuery(books, 'پشت سرت'), hasLength(1));
    expect(filterWorksByQuery(books, 'پشتسرت'), hasLength(1));
    expect(filterWorksByQuery(books, 'فردريك'), hasLength(1));
    expect(filterWorksByQuery(books, 'رمان').single.slug, 'exit-west');
    expect(filterWorksByQuery(books, 'امیرمحمد'), hasLength(2));
  });
}
