import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/network/asb_work_detail_cache.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);
  final _AdapterHandler handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Object data, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );

Map<String, dynamic> _premiumWorkJson(String slug) => {
      'id': 'id-$slug',
      'slug': slug,
      'title': 'رمان آزمایشی',
      'author': 'نویسنده',
      'translator': '',
      'category': 'novel',
      'category_title': 'رمان',
      'url': '/novel/$slug',
      'key': '/novel/$slug',
      'cover': '',
      'image': '',
      'is_premium': true,
      'price': 50000,
      'is_reader_enabled': true,
      'teaser_html': '<p id="p-teaser">تیزر آزمایشی</p>',
      'content_html': '',
      'locked_headings': [
        {'level': 'h2', 'text': 'فصل دوم'},
      ],
    };

void main() {
  test(
      'AsbApiClient refreshes expired JWT before calling /api/content/chunk',
      () async {
    var currentToken = 'expired-token';
    var expired = true;
    var refreshCalls = 0;
    final sentAuths = <String?>[];

    final dio = Dio(BaseOptions(headers: const {'Accept': 'application/json'}));
    dio.httpClientAdapter = _FakeHttpAdapter((options) async {
      sentAuths.add(options.headers['Authorization']?.toString());
      return _jsonBody({'chunk': '<p id="p-1">بند</p>', 'total': 1, 'isLast': true});
    });

    final client = AsbApiClient(
      dio: dio,
      accessTokenProvider: () => currentToken,
      isTokenExpired: () => expired,
      refreshAccessToken: () async {
        refreshCalls += 1;
        currentToken = 'fresh-token';
        expired = false;
        return currentToken;
      },
    );

    final res = await client.getApi(
      '/content/chunk',
      queryParameters: {'slug': 'exit-west', 'index': 0},
    );

    expect(res['isLast'], isTrue);
    expect(refreshCalls, 1);
    expect(sentAuths, ['Bearer fresh-token']);
  });

  test(
      'AsbApiClient deduplicates parallel 401 token refreshes and retries once',
      () async {
    var currentToken = 'stale-token';
    var refreshCalls = 0;

    final dio = Dio(BaseOptions(headers: const {'Accept': 'application/json'}));
    dio.httpClientAdapter = _FakeHttpAdapter((options) async {
      final auth = options.headers['Authorization']?.toString();
      if (auth != 'Bearer renewed-token') {
        return _jsonBody({'error': 'Unauthorized'}, status: 401);
      }
      final idx = options.queryParameters['index'];
      return _jsonBody({'chunk': '<p id="p-$idx">chunk-$idx</p>', 'total': 2, 'isLast': idx == 1});
    });

    final client = AsbApiClient(
      dio: dio,
      accessTokenProvider: () => currentToken,
      isTokenExpired: () => false,
      refreshAccessToken: () async {
        refreshCalls += 1;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        currentToken = 'renewed-token';
        return currentToken;
      },
    );

    final results = await Future.wait([
      client.getApi('/content/chunk', queryParameters: {'slug': 'exit-west', 'index': 0}),
      client.getApi('/content/chunk', queryParameters: {'slug': 'exit-west', 'index': 1}),
    ]);

    expect(refreshCalls, 1);
    expect(results[0]['chunk'], contains('chunk-0'));
    expect(results[1]['chunk'], contains('chunk-1'));
  });

  test(
      'ReaderSyncService fetches remaining chunks in concurrent batches and keeps exact 0..N order',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('asb_chunks_test_');
    AsbWorkDetailCache.overrideDirForTest = tempDir;
    addTearDown(() async {
      AsbWorkDetailCache.overrideDirForTest = null;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    var inFlight = 0;
    var maxInFlight = 0;
    final dio = Dio(BaseOptions(headers: const {'Accept': 'application/json'}));
    dio.httpClientAdapter = _FakeHttpAdapter((options) async {
      if (options.path.contains('/data/works/')) {
        return _jsonBody(_premiumWorkJson('exit-west'));
      }
      inFlight += 1;
      if (inFlight > maxInFlight) maxInFlight = inFlight;
      await Future<void>.delayed(const Duration(milliseconds: 25));
      inFlight -= 1;
      final idx = int.parse(options.queryParameters['index'].toString());
      return _jsonBody({
        'chunk': '<p id="p-c-$idx">CHUNK_$idx</p>',
        'total': 6,
        'isLast': idx == 5,
      });
    });

    final api = AsbApiClient(
      dio: dio,
      accessTokenProvider: () => 'valid-token',
    );
    final sync = ReaderSyncService(api: api, db: db, supabase: null);

    final loaded = await sync.loadWorkHtml('exit-west');

    expect(loaded.isPaywallLocked, isFalse);
    expect(loaded.isIncomplete, isFalse);
    expect(maxInFlight, greaterThan(1));
    final order = [for (var i = 0; i < 6; i++) loaded.html.indexOf('CHUNK_$i')];
    expect(order, everyElement(greaterThan(0)));
    for (var i = 1; i < order.length; i++) {
      expect(order[i], greaterThan(order[i - 1]));
    }
  });

  test(
      'ReaderSyncService throws network error on logged-in chunk 0 timeout instead of fake paywall lock, while 403 stays locked',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('asb_net_err_test_');
    AsbWorkDetailCache.overrideDirForTest = tempDir;
    addTearDown(() async {
      AsbWorkDetailCache.overrideDirForTest = null;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    var mode = 'timeout';
    var chunk0Attempts = 0;
    final dio = Dio(BaseOptions(headers: const {'Accept': 'application/json'}));
    dio.httpClientAdapter = _FakeHttpAdapter((options) async {
      if (options.path.contains('/data/works/')) {
        return _jsonBody(_premiumWorkJson('exit-west'));
      }
      chunk0Attempts += 1;
      if (mode == 'timeout') {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
          message: 'Simulated timeout',
        );
      }
      return _jsonBody({'error': 'Purchase required'}, status: 403);
    });

    final api = AsbApiClient(
      dio: dio,
      accessTokenProvider: () => 'valid-token',
    );
    final sync = ReaderSyncService(api: api, db: db, supabase: null);

    await expectLater(
      sync.loadWorkHtml('exit-west'),
      throwsA(isA<OfflineWorkNotDownloadedException>()),
    );
    expect(chunk0Attempts, 2);

    mode = '403';
    final locked = await sync.loadWorkHtml('exit-west');
    expect(locked.isPaywallLocked, isTrue);
  });

  test('ReaderHtmlParser.parseAsync parses >24KB Persian HTML in Isolate and caches in RAM',
      () async {
    ReaderHtmlParser.clearCacheForTest();
    final longHtml = List.generate(
      400,
      (i) => '<p id="p-$i">بند شماره‌ی $i از رمان بلند برای آزمایش پارس موازی خارج از رشته‌ی اصلی.</p>',
    ).join('\n');
    expect(longHtml.length, greaterThan(24000));

    final key = ReaderHtmlParser.buildCacheKey(
      slug: 'exit-west',
      html: longHtml,
      isSampleLocked: false,
      stopAtSoftPaywall: false,
    );
    expect(ReaderHtmlParser.getCached(key), isNull);

    final doc = await ReaderHtmlParser.parseAsync(longHtml, cacheKey: key);
    expect(doc.blocks.length, 400);
    expect(identical(ReaderHtmlParser.getCached(key), doc), isTrue);
  });

  test('ReaderSyncService.loadWorkHtml deduplicates concurrent in-flight loads',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('asb_singleflight_test_');
    AsbWorkDetailCache.overrideDirForTest = tempDir;
    AsbWorkDetailCache.clearMemoryCacheForTest();
    addTearDown(() async {
      AsbWorkDetailCache.overrideDirForTest = null;
      AsbWorkDetailCache.clearMemoryCacheForTest();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    var chunk0Requests = 0;
    final dio = Dio(BaseOptions(headers: const {'Accept': 'application/json'}));
    dio.httpClientAdapter = _FakeHttpAdapter((options) async {
      if (options.path.contains('/data/works/')) {
        return _jsonBody(_premiumWorkJson('exit-west'));
      }
      chunk0Requests += 1;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      return _jsonBody({
        'chunk': '<p id="p-0">متن یکپارچه</p>',
        'total': 1,
        'isLast': true,
      });
    });

    final api = AsbApiClient(
      dio: dio,
      accessTokenProvider: () => 'valid-token',
    );
    final sync = ReaderSyncService(api: api, db: db, supabase: null);

    final results = await Future.wait([
      sync.loadWorkHtml('exit-west'),
      sync.loadWorkHtml('exit-west'),
    ]);

    expect(chunk0Requests, 1);
    expect(results[0].html, results[1].html);
    expect(results[0].html, contains('متن یکپارچه'));
  });
}
