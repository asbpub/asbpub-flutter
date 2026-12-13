import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/network/asb_paid_content_cache.dart';
import 'package:asbpub_app/core/network/asb_work_detail_cache.dart';
import 'package:asbpub_app/core/providers/currency_preference.dart';
import 'package:asbpub_app/core/security/offline_vault_cipher.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final testKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  setUp(() {
    OfflineVaultCipher.resetCacheForTest();
    OfflineVaultCipher.overrideKeyForTest = testKey;
    AsbWorkDetailCache.clearMemoryCacheForTest();
    AsbCurrencyPreference.preferEuro.value = false;
  });

  tearDown(() {
    OfflineVaultCipher.overrideKeyForTest = null;
    OfflineVaultCipher.resetCacheForTest();
    AsbWorkDetailCache.overrideDirForTest = null;
    AsbWorkDetailCache.clearMemoryCacheForTest();
    AsbPaidContentCache.overrideDirForTest = null;
    AsbPaidContentCache.clearMemoryCacheForTest();
    AsbCurrencyPreference.preferEuro.value = false;
  });

  test('OfflineVaultCipher encrypts with ASBENC1 prefix, rejects tamper, passes legacy plaintext', () async {
    const html = '<p id="p-1">متن داستانِ محرمانه در نشر اسب</p>';
    final enc = await OfflineVaultCipher.encryptString(html);

    expect(enc.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(enc.contains('داستان'), isFalse);
    expect(await OfflineVaultCipher.decryptString(enc), html);

    final corrupted = '${enc.substring(0, enc.length - 4)}AAAA';
    expect(await OfflineVaultCipher.decryptString(corrupted), isNull);

    expect(await OfflineVaultCipher.decryptString(html), html);
  });

  test('AsbDatabase stores OfflineWorks content encrypted and decrypts on read', () async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    const secretHtml = '<p id="p-1">پاراگراف پولی ذخیره شده برای آفلاین</p>';
    const secretMeta = '{"slug":"exit-west","title":"خروجی غربی"}';

    await db.saveOfflineWork(
      OfflineWorksCompanion.insert(
        slug: 'exit-west',
        title: 'خروجی غربی',
        contentHtml: secretHtml,
      ).copyWith(metadataJson: const Value(secretMeta)),
    );

    final rawRow = await db
        .customSelect(
          'SELECT content_html, metadata_json FROM offline_works WHERE slug = ?',
          variables: [Variable.withString('exit-west')],
        )
        .getSingle();
    final rawHtml = rawRow.read<String>('content_html');
    final rawMeta = rawRow.read<String>('metadata_json');

    expect(rawHtml.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(rawHtml.contains('پاراگراف'), isFalse);
    expect(rawMeta.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(rawMeta.contains('exit-west'), isFalse);

    final fetched = await db.getOfflineWork('exit-west');
    expect(fetched != null, isTrue);
    expect(fetched!.contentHtml, secretHtml);
    expect(fetched.metadataJson, secretMeta);
  });

  test('AsbWorkDetailCache writes encrypted files to disk and decrypts cleanly', () async {
    final tempDir = await Directory.systemTemp.createTemp('asb_cache_vault_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    AsbWorkDetailCache.overrideDirForTest = tempDir;

    final detail = WorkDetail.fromJson({
      'book_id': 'b1',
      'slug': 'sample-book',
      'title': 'کتاب نمونه',
      'author': 'نویسنده',
      'url': '/sample-book',
      'key': '/sample-book',
      'cover': '/images/sample.jpg',
      'category': 'قصه‌ها/رمان',
      'is_premium': true,
      'price': 50000,
      'paypal_price': 2.5,
      'is_reader_enabled': true,
      'content_html': '<p>متن نمونه محفوظ</p>',
      'teaser_html': '<p>پیش‌نمایش</p>',
    });

    await AsbWorkDetailCache.put('sample-book', detail);

    final diskFile = File('${tempDir.path}/asb_work_detail_cache/sample-book.json');
    expect(diskFile.existsSync(), isTrue);
    final rawDisk = await diskFile.readAsString();
    expect(rawDisk.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(rawDisk.contains('متن نمونه محفوظ'), isFalse);

    AsbWorkDetailCache.clearMemoryCacheForTest();
    final restored = await AsbWorkDetailCache.get('sample-book');
    expect(restored != null, isTrue);
    expect(restored!.contentHtml, detail.contentHtml);
    expect(restored.paypalPrice, 2.5);
  });

  test('AsbCurrencyPreference enforces Iran timezone VPN guard and Toman fallback', () {
    expect(
      AsbCurrencyPreference.shouldPreferEuro(
        tzOffset: const Duration(hours: 3, minutes: 30),
        countryCode: 'DE',
      ),
      isFalse,
    );

    expect(
      AsbCurrencyPreference.shouldPreferEuro(
        tzOffset: const Duration(hours: 1),
        countryCode: 'IR',
      ),
      isFalse,
    );

    expect(
      AsbCurrencyPreference.shouldPreferEuro(
        tzOffset: const Duration(hours: 1),
        countryCode: 'DE',
      ),
      isTrue,
    );

    const withEur = WorkSummary(
      bookId: '1',
      slug: 'with-eur',
      title: 'خروجی غربی',
      author: 'محسن حامد',
      translator: '',
      url: '/with-eur',
      key: '/with-eur',
      cover: '',
      category: 'قصه‌ها',
      isPremium: true,
      price: 50000,
      paypalPrice: 2.5,
      isReaderEnabled: true,
    );
    const tomanOnly = WorkSummary(
      bookId: '2',
      slug: 'toman-only',
      title: 'اثر داخلی',
      author: 'نویسنده',
      translator: '',
      url: '/toman-only',
      key: '/toman-only',
      cover: '',
      category: 'قصه‌ها',
      isPremium: true,
      price: 40000,
      isReaderEnabled: true,
    );

    expect(
      AsbCurrencyPreference.formatAccessPillPrice(withEur, preferEuro: true),
      '2.50€',
    );
    expect(
      AsbCurrencyPreference.formatAccessPillPrice(tomanOnly, preferEuro: true),
      '۴۰٬۰۰۰ تومان',
    );
  });

  test('OfflineVaultCipher encrypts/decrypts >16KB Persian HTML via Isolate.run and detects tamper', () async {
    final chunk = '<p>این متن طولانی برای آزمایش رمزنگاری جدا از رشته‌ی اصلی رابط کاربری است.</p>\n';
    final largeHtml = List.filled(400, chunk).join();
    expect(largeHtml.length, greaterThan(16384));

    final enc = await OfflineVaultCipher.encryptString(largeHtml);
    expect(enc.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(enc.contains('رابط کاربری'), isFalse);

    final dec = await OfflineVaultCipher.decryptString(enc);
    expect(dec, largeHtml);

    final tampered = '${enc.substring(0, enc.length - 4)}ZZZZ';
    expect(await OfflineVaultCipher.decryptString(tampered), isNull);
  });

  test('AsbPaidContentCache enforces per-user encrypted isolation and clearAll wipe', () async {
    final tempDir = await Directory.systemTemp.createTemp('asb_paid_vault_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    AsbPaidContentCache.overrideDirForTest = tempDir;

    const secretHtml = '<p id="p-1">متن کامل کتاب خروجی غربی</p>';
    await AsbPaidContentCache.put('user-a', 'exit-west', secretHtml);

    expect(AsbPaidContentCache.getSync('user-a', 'exit-west'), secretHtml);
    expect(AsbPaidContentCache.getSync('user-b', 'exit-west'), isNull);
    expect(await AsbPaidContentCache.get('user-b', 'exit-west'), isNull);

    final diskFile = File('${tempDir.path}/asb_paid_content_cache/user-a/exit-west.enc');
    expect(diskFile.existsSync(), isTrue);
    final rawDisk = await diskFile.readAsString();
    expect(rawDisk.startsWith(OfflineVaultCipher.prefix), isTrue);
    expect(rawDisk.contains('خروجی غربی'), isFalse);

    AsbPaidContentCache.clearMemoryCacheForTest();
    expect(await AsbPaidContentCache.get('user-a', 'exit-west'), secretHtml);

    await AsbPaidContentCache.remove('user-a', 'exit-west');
    expect(diskFile.existsSync(), isFalse);
    expect(await AsbPaidContentCache.get('user-a', 'exit-west'), isNull);

    await AsbPaidContentCache.put('user-a', 'exit-west', secretHtml);
    await AsbPaidContentCache.clearAll();
    expect(await AsbPaidContentCache.get('user-a', 'exit-west'), isNull);
  });

  test('clearLocalAccountCaches wipes encrypted paid cache and all user-scoped prefs keys', () async {
    final tempDir = await Directory.systemTemp.createTemp('asb_logout_wipe_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    AsbPaidContentCache.overrideDirForTest = tempDir;

    SharedPreferences.setMockInitialValues({
      'asb_owned_slugs_v1_u1': '["exit-west"]',
      'asb_is_admin_v1_u1': true,
      'asb_cloud_progress_v1_u1': '{"exit-west":{"percentage":44}}',
      'asb_push_view': 'notifications',
      'asb_notifications_enabled': true,
      'asb_app_push_auto': true,
      'asb_reader_font_size': 18.0, // device reading preference, not user-owned
    });
    await AsbPaidContentCache.put('u1', 'exit-west', '<p>محتوای خصوصی</p>');

    await clearLocalAccountCaches(null);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('asb_owned_slugs_v1_u1'), isFalse);
    expect(prefs.containsKey('asb_is_admin_v1_u1'), isFalse);
    expect(prefs.containsKey('asb_cloud_progress_v1_u1'), isFalse);
    expect(prefs.containsKey('asb_push_view'), isFalse);
    expect(prefs.containsKey('asb_notifications_enabled'), isFalse);
    expect(prefs.containsKey('asb_app_push_auto'), isFalse);
    expect(prefs.getDouble('asb_reader_font_size'), 18.0);
    expect(await AsbPaidContentCache.get('u1', 'exit-west'), isNull);
  });
}
