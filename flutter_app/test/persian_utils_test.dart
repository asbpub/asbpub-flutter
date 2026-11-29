import 'package:asbpub_flutter/core/utils/persian_utils.dart';
import 'package:asbpub_flutter/data/models/work.dart';
import 'package:asbpub_flutter/data/providers/catalog_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PersianUtils', () {
    test('toPersianDigits converts ASCII digits while keeping text intact', () {
      expect(PersianUtils.toPersianDigits(1405), '۱۴۰۵');
      expect(PersianUtils.toPersianDigits('50,000 تومان'), '۵۰,۰۰۰ تومان');
    });

    test('formatToman inserts Persian thousands separators', () {
      expect(PersianUtils.formatToman(0), '۰');
      expect(PersianUtils.formatToman(50000), '۵۰٬۰۰۰');
      expect(PersianUtils.formatToman(120000), '۱۲۰٬۰۰۰');
      expect(PersianUtils.formatToman(1250000), '۱٬۲۵۰٬۰۰۰');
    });

    test('formatRank pads single digits with Persian leading zero', () {
      expect(PersianUtils.formatRank(1), '۰۱');
      expect(PersianUtils.formatRank(5), '۰۵');
      expect(PersianUtils.formatRank(12), '۱۲');
    });

    test('normalizePersian unifies Arabic forms, Alef, ZWNJ, and diacritics', () {
      expect(
        PersianUtils.normalizePersian('كورت وانه‌گات'),
        PersianUtils.normalizePersian('کورت وانه گات'),
      );
      expect(
        PersianUtils.normalizePersian('دانِلد بارتلمی'),
        PersianUtils.normalizePersian('دانلد بارتلمي'),
      );
      expect(
        PersianUtils.normalizePersian('آیا جغرافیا'),
        PersianUtils.normalizePersian('ايا جغرافيا'),
      );
    });

    test('resolveMediaUrl builds full asbpub.ir URLs from relative paths', () {
      expect(
        PersianUtils.resolveMediaUrl('/main/novel/cover.webp'),
        'https://www.asbpub.ir/main/novel/cover.webp',
      );
      expect(
        PersianUtils.resolveMediaUrl('https://cdn.example.com/a.webp'),
        'https://cdn.example.com/a.webp',
      );
      expect(PersianUtils.resolveMediaUrl(''), '');
    });

    test('formatByline omits stray separators when author or translator is empty', () {
      expect(
        PersianUtils.formatByline(author: 'فردریک براون', translator: 'حسین رحمانی'),
        'فردریک براون، ترجمه‌ی حسین رحمانی',
      );
      expect(
        PersianUtils.formatByline(author: '', translator: 'امیرمحمد شیرازیان'),
        'ترجمه‌ی امیرمحمد شیرازیان',
      );
      expect(
        PersianUtils.formatByline(author: 'سبحان ثنائی', translator: ''),
        'سبحان ثنائی',
      );
    });
  });

  group('CatalogProvider.filterAndSort', () {
    const sample = [
      WorkItem(
        bookId: '1',
        slug: 'b',
        title: 'ب',
        author: 'نویسنده',
        translator: '',
        url: '/short-story/a/b',
        key: '/main/short-story/single/a/b',
        cover: '',
        category: 'short-story/single',
        isPremium: true,
        price: 50000,
        isReaderEnabled: true,
      ),
      WorkItem(
        bookId: '2',
        slug: 'a',
        title: 'الف',
        author: 'نویسنده',
        translator: '',
        url: '/short-story/a/a',
        key: '/main/short-story/single/a/a',
        cover: '',
        category: 'short-story/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: true,
      ),
    ];

    test('filters free and paid works accurately', () {
      final freeOnly = CatalogProvider.filterAndSort(
        sample,
        accessFilter: WorkAccessFilter.free,
      );
      expect(freeOnly.length, 1);
      expect(freeOnly.first.slug, 'a');

      final paidOnly = CatalogProvider.filterAndSort(
        sample,
        accessFilter: WorkAccessFilter.paid,
      );
      expect(paidOnly.length, 1);
      expect(paidOnly.first.slug, 'b');
    });

    test('sorts alphabetically by title when requested', () {
      final sorted = CatalogProvider.filterAndSort(
        sample,
        sortOrder: WorkSortOrder.titleAsc,
      );
      expect(sorted.map((w) => w.slug).toList(), ['a', 'b']);
    });
  });
}
