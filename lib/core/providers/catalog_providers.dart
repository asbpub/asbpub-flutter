import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/asb_image_cache.dart';
import '../../core/network/asb_work_detail_cache.dart';
import '../../features/auth/auth_provider.dart';
import '../config/app_config.dart';
import '../database/app_database.dart';
import '../models/creator_model.dart';
import '../models/preorder_model.dart';
import '../models/series_model.dart';
import '../models/work_summary.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';

const _homeTopCacheKey = 'asb_home_top_cache_v1';
const _booksJsonCacheKey = 'asb_books_full_cache_v1';
const _workSnippetsCacheKey = 'asb_work_snippets_v1';
const _preorderCacheKey = 'asb_preorder_cache_v1';
const _seriesCacheKey = 'asb_series_cache_v1';
const _creatorsCacheKey = 'asb_creators_cache_v1';
const _searchIndexCacheKey = 'asb_search_index_v1';
const _ownedSlugsPrefix = 'asb_owned_slugs_v1_';
const _ownedAccessTypesPrefix = 'asb_owned_access_types_v1_';
const _isAdminPrefix = 'asb_is_admin_v1_';
const _cloudProgressPrefix = 'asb_cloud_progress_v1_';
const _appInstallsCacheKey = 'asb_home_app_installs_v1';
const _supportersCacheKey = 'asb_home_supporters_v1';

class AppInstallStats {
  const AppInstallStats({
    this.total = 0,
    this.android = 0,
    this.pwa = 0,
    this.pwaAndroid = 0,
    this.pwaIos = 0,
    this.pwaDesktop = 0,
  });

  final int total;
  final int android;
  final int pwa;
  final int pwaAndroid;
  final int pwaIos;
  final int pwaDesktop;

  static const AppInstallStats empty = AppInstallStats();

  factory AppInstallStats.fromJson(Map<String, dynamic> json) {
    int numOrZero(Object? v) => v is num ? v.toInt().clamp(0, 100000000) : 0;
    final android = numOrZero(json['android']);
    final pwaAndroid = numOrZero(json['pwa_android']);
    final pwaIos = numOrZero(json['pwa_ios']);
    final pwaDesktop = numOrZero(json['pwa_desktop']);
    final pwaRaw = json['pwa'];
    final pwa = pwaRaw is num ? pwaRaw.toInt().clamp(0, 100000000) : (pwaAndroid + pwaIos + pwaDesktop);
    final totalRaw = json['total'];
    final total = totalRaw is num ? totalRaw.toInt().clamp(0, 100000000) : (android + pwa);
    return AppInstallStats(
      total: total,
      android: android,
      pwa: pwa,
      pwaAndroid: pwaAndroid,
      pwaIos: pwaIos,
      pwaDesktop: pwaDesktop,
    );
  }

  Map<String, dynamic> toJson() => {
        'total': total,
        'android': android,
        'pwa': pwa,
        'pwa_android': pwaAndroid,
        'pwa_ios': pwaIos,
        'pwa_desktop': pwaDesktop,
      };
}

class HomeCommunityStats {
  const HomeCommunityStats({
    this.supporters = 69,
    this.installs = AppInstallStats.empty,
  });

  final int supporters;
  final AppInstallStats installs;
}

/// Normalizes a website storage key, URL, or slug to its canonical bare slug.
String normalizeWorkSlug(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';
  s = s.split('#').first.split('?').first;
  s = s.replaceAll(RegExp(r'^https?://[^/]+'), '');
  s = s.replaceAll(RegExp(r'/index\.html?$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\.html?$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'^/+|/+$'), '');
  if (s.contains('/')) {
    s = s.split('/').where((part) => part.isNotEmpty).lastOrNull ?? '';
  }
  return s;
}

/// Stale-While-Revalidate catalog state: renders cached SQLite data immediately
/// (zero flicker/jump), then refreshes silently from `www.asbpub.ir`.
class CatalogState {
  const CatalogState({
    this.books = const [],
    this.series = const [],
    this.creators = const [],
    this.isInitialLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
  });

  final List<WorkSummary> books;
  final List<SeriesModel> series;
  final List<CreatorModel> creators;
  final bool isInitialLoading;
  final bool isRefreshing;
  final String? errorMessage;

  CatalogState copyWith({
    List<WorkSummary>? books,
    List<SeriesModel>? series,
    List<CreatorModel>? creators,
    bool? isInitialLoading,
    bool? isRefreshing,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CatalogState(
      books: books ?? this.books,
      series: series ?? this.series,
      creators: creators ?? this.creators,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class CatalogNotifier extends Notifier<CatalogState> {
  @override
  CatalogState build() {
    Future.microtask(_bootstrap);
    return const CatalogState(isInitialLoading: true);
  }

  AsbApiClient get _api => ref.read(apiClientProvider);
  AsbDatabase get _db => ref.read(appDatabaseProvider);

  Future<void> _bootstrap() async {
    // 1. Instant local cache load (zero network wait / zero jump)
    try {
      final cached = await _db.getAllCachedBooks();
      final prefs = await SharedPreferences.getInstance();
      List<WorkSummary> cachedBooks = const [];
      List<SeriesModel> cachedSeries = const [];
      List<CreatorModel> cachedCreators = const [];

      final booksRaw = prefs.getString(_booksJsonCacheKey);
      if (booksRaw != null && booksRaw.isNotEmpty) {
        final decoded = jsonDecode(booksRaw);
        if (decoded is List) {
          cachedBooks = decoded
              .whereType<Map<String, dynamic>>()
              .map(WorkSummary.fromJson)
              .toList(growable: false);
        }
      }
      if (cachedBooks.isEmpty && cached.isNotEmpty) {
        cachedBooks = cached.map(_fromCachedRow).toList(growable: false);
      }

      final seriesRaw = prefs.getString(_seriesCacheKey);
      if (seriesRaw != null && seriesRaw.isNotEmpty) {
        final decoded = jsonDecode(seriesRaw);
        if (decoded is List) {
          cachedSeries = decoded
              .whereType<Map<String, dynamic>>()
              .map(SeriesModel.fromJson)
              .toList(growable: false);
        }
      }

      final creatorsRaw = prefs.getString(_creatorsCacheKey);
      if (creatorsRaw != null && creatorsRaw.isNotEmpty) {
        final decoded = jsonDecode(creatorsRaw);
        if (decoded is List) {
          cachedCreators = decoded
              .whereType<Map<String, dynamic>>()
              .map(CreatorModel.fromJson)
              .toList(growable: false);
        }
      }

      if (cachedBooks.isNotEmpty ||
          cachedSeries.isNotEmpty ||
          cachedCreators.isNotEmpty) {
        state = state.copyWith(
          books: cachedBooks,
          series: cachedSeries,
          creators: cachedCreators,
          isInitialLoading: false,
        );
      }
    } catch (_) {
      // Proceed to network fetch if local DB unavailable in test env.
    }

    // 2. Background silent revalidation
    await refresh();
  }

  Future<void> refresh() async {
    state = state.copyWith(isRefreshing: true, clearError: true);
    try {
      final books = await _api.fetchBooks();
      if (books.isNotEmpty) {
        state = state.copyWith(
          books: books,
          isInitialLoading: false,
        );
        await _persistBooks(books);
      } else {
        state = state.copyWith(isInitialLoading: false);
      }

      // Fetch series & creators in parallel without failing the whole catalog.
      final extras = await Future.wait<Object?>([
        _api.fetchSeries().then<Object?>((v) => v).catchError((_) => null),
        _api.fetchCreators().then<Object?>((v) => v).catchError((_) => null),
      ]);

      final series = extras[0] as List<SeriesModel>?;
      final creators = extras[1] as List<CreatorModel>?;

      await _persistSeriesAndCreators(series, creators);

      state = state.copyWith(
        series: series ?? state.series,
        creators: creators ?? state.creators,
        isInitialLoading: false,
        isRefreshing: false,
      );

      // Warm persistent disk cover/portrait cache in background batches so
      // offline launches never render blank covers.
      final urlsToWarm = <String>[
        for (final b in (books.isNotEmpty ? books : state.books))
          b.fullCoverUrl,
        for (final c in (creators ?? state.creators)) c.fullImageUrl,
      ];
      unawaited(AsbImageCacheManager.prefetchUrls(urlsToWarm));
    } catch (e) {
      state = state.copyWith(
        isInitialLoading: false,
        isRefreshing: false,
        errorMessage: state.books.isEmpty
            ? 'دریافت فهرست آثار ناموفق بود. اتصال اینترنت را بررسی کنید.'
            : null,
      );
    }
  }

  Future<void> _persistSeriesAndCreators(
    List<SeriesModel>? series,
    List<CreatorModel>? creators,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (series != null && series.isNotEmpty) {
        await prefs.setString(
          _seriesCacheKey,
          jsonEncode([for (final s in series) s.toJson()]),
        );
      }
      if (creators != null && creators.isNotEmpty) {
        await prefs.setString(
          _creatorsCacheKey,
          jsonEncode([for (final c in creators) c.toJson()]),
        );
      }
    } catch (_) {}
  }

  Future<void> _persistBooks(List<WorkSummary> books) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _booksJsonCacheKey,
        jsonEncode([for (final b in books) b.toJson()]),
      );
      final rows = [
        for (var i = 0; i < books.length; i++)
          CachedBooksCompanion.insert(
            slug: books[i].slug,
            bookId: Value(books[i].bookId),
            title: books[i].title,
            author: Value(books[i].author),
            translator: Value(books[i].translator),
            url: books[i].url,
            storageKey: books[i].key,
            cover: Value(books[i].cover),
            category: Value(books[i].category),
            isPremium: Value(books[i].isPremium),
            price: Value(books[i].price),
            isReaderEnabled: Value(books[i].isReaderEnabled),
            sortIndex: Value(i),
          ),
      ];
      await _db.replaceCachedBooks(rows);
    } catch (_) {
      // Cache persistence is best-effort.
    }
  }

  WorkSummary _fromCachedRow(CachedBook row) {
    return WorkSummary(
      bookId: row.bookId,
      slug: row.slug,
      title: row.title,
      author: row.author,
      translator: row.translator,
      url: row.url,
      key: row.storageKey,
      cover: row.cover,
      category: row.category,
      isPremium: row.isPremium,
      price: row.price,
      isReaderEnabled: row.isReaderEnabled,
    );
  }
}

final catalogProvider = NotifierProvider<CatalogNotifier, CatalogState>(
  CatalogNotifier.new,
);

/// Ranked entry returned by `/api/top` and hydrated against `catalog.books`.
class TopRankedWork {
  const TopRankedWork({
    required this.title,
    required this.author,
    this.authorsPlain = '',
    required this.cover,
    required this.url,
    required this.slug,
  });

  final String title;
  final String author;
  final String authorsPlain;
  final String cover;
  final String url;
  final String slug;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  Map<String, dynamic> toJson() => {
        'title': title,
        'author': author,
        if (authorsPlain.isNotEmpty) 'authors_plain': authorsPlain,
        'cover': cover,
        'url': url,
        'slug': slug,
      };
}

class HomeTopStats {
  const HomeTopStats({
    this.topViews = const [],
    this.topLikes = const [],
  });

  final List<TopRankedWork> topViews;
  final List<TopRankedWork> topLikes;
}

final homeTopStatsProvider = FutureProvider<HomeTopStats>((ref) async {
  final api = ref.read(apiClientProvider);
  final books = ref.watch(catalogProvider.select((c) => c.books));

  final byKey = <String, WorkSummary>{};
  for (final b in books) {
    if (b.key.isNotEmpty) byKey[b.key] = b;
    if (b.url.isNotEmpty) byKey[b.url] = b;
    if (b.slug.isNotEmpty) byKey[b.slug] = b;
  }

  List<TopRankedWork> parseList(Object? raw) {
    if (raw is! List) return const [];
    final items = <TopRankedWork>[];
    for (final entry in raw.whereType<Map<String, dynamic>>().take(5)) {
      final rawUrl = (entry['url'] ?? '').toString();
      final fallbackSlug = (entry['slug'] ?? '').toString().isNotEmpty
          ? entry['slug'].toString()
          : (rawUrl.split('/').where((s) => s.isNotEmpty).lastOrNull ?? '');
      final book = byKey[rawUrl] ?? byKey[fallbackSlug];
      final title = (book?.title.isNotEmpty == true)
          ? book!.title
          : (entry['title'] ?? '').toString();
      if (title.isEmpty) continue;
      items.add(
        TopRankedWork(
          title: title,
          author: (book?.author.isNotEmpty == true)
              ? book!.author
              : (entry['author'] ?? '').toString(),
          authorsPlain: (book?.authorsPlain.isNotEmpty == true)
              ? book!.authorsPlain
              : (entry['authors_plain'] ?? book?.author ?? entry['author'] ?? '')
                  .toString(),
          cover: (book?.cover.isNotEmpty == true)
              ? book!.cover
              : (entry['cover'] ?? '').toString(),
          url: book?.url ?? rawUrl,
          slug: book?.slug ?? fallbackSlug,
        ),
      );
    }
    return items;
  }

  SharedPreferences? prefs;
  HomeTopStats? cachedStats;
  try {
    prefs = await SharedPreferences.getInstance();
    final cachedRaw = prefs.getString(_homeTopCacheKey);
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      final decoded = jsonDecode(cachedRaw);
      if (decoded is Map<String, dynamic>) {
        cachedStats = HomeTopStats(
          topViews: parseList(decoded['topViews']),
          topLikes: parseList(decoded['topLikes']),
        );
      }
    }
  } catch (_) {}

  try {
    final res = await api.getApi('/top');
    final parsed = HomeTopStats(
      topViews: parseList(res['topViews']),
      topLikes: parseList(res['topLikes']),
    );
    if (parsed.topViews.isNotEmpty || parsed.topLikes.isNotEmpty) {
      try {
        await prefs?.setString(
          _homeTopCacheKey,
          jsonEncode({
            'topViews': [for (final i in parsed.topViews) i.toJson()],
            'topLikes': [for (final i in parsed.topLikes) i.toJson()],
          }),
        );
      } catch (_) {}
      return parsed;
    }
    return cachedStats ?? parsed;
  } catch (_) {
    return cachedStats ?? const HomeTopStats();
  }
});

/// Lightweight cached summary/hook/image metadata for Home cards & Magazine.
class WorkSnippet {
  const WorkSnippet({
    this.summary = '',
    this.hook = '',
    this.section = '',
    this.image = '',
    this.tags = const [],
    this.readingTime = '',
  });

  final String summary;
  final String hook;
  final String section;
  final String image;
  final List<String> tags;
  final String readingTime;

  String get fullImageUrl => AppConfig.resolveSiteUrl(image);

  factory WorkSnippet.fromJson(Map<String, dynamic> json) => WorkSnippet(
        summary: (json['summary'] ?? '').toString(),
        hook: (json['hook'] ?? '').toString(),
        section: (json['section'] ?? '').toString(),
        image: (json['image'] ?? '').toString(),
        tags: (json['tags'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(growable: false),
        readingTime: (json['reading_time'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'hook': hook,
        'section': section,
        'image': image,
        'tags': tags,
        'reading_time': readingTime,
      };
}

/// Fetches & caches compact summary/hook metadata per work slug so Hero,
/// Latest, and Magazine cards display complete summaries even offline/on retry.
final workSnippetProvider =
    FutureProvider.family<WorkSnippet?, String>((ref, slug) async {
  if (slug.isEmpty) return null;

  SharedPreferences? prefs;
  Map<String, dynamic> cacheMap = {};
  WorkSnippet? cached;
  try {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_workSnippetsCacheKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        cacheMap = Map<String, dynamic>.from(decoded);
        final entry = cacheMap[slug];
        if (entry is Map<String, dynamic>) {
          cached = WorkSnippet.fromJson(entry);
        }
      }
    }
  } catch (_) {}

  try {
    final detail = await ref.read(apiClientProvider).fetchWorkDetail(slug);
    unawaited(AsbWorkDetailCache.put(slug, detail));
    final fresh = WorkSnippet(
      summary: detail.summary,
      hook: detail.hook,
      section: detail.section,
      image: detail.image.isNotEmpty ? detail.image : detail.cover,
      tags: detail.tags,
      readingTime: detail.formattedReadingTime,
    );
    if (fresh.fullImageUrl.isNotEmpty) {
      unawaited(AsbImageCacheManager.cacheSingleUrl(fresh.fullImageUrl));
    }
    try {
      cacheMap[slug] = fresh.toJson();
      await prefs?.setString(_workSnippetsCacheKey, jsonEncode(cacheMap));
    } catch (_) {}
    return fresh;
  } catch (_) {
    return cached;
  }
});

Future<List<dynamic>> _loadSearchIndexJson(Ref ref) async {
  SharedPreferences? prefs;
  List<dynamic>? cached;
  try {
    prefs = await SharedPreferences.getInstance();
    final cachedRaw = prefs.getString(_searchIndexCacheKey);
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      final decoded = jsonDecode(cachedRaw);
      if (decoded is List) {
        cached = decoded;
      }
    }
  } catch (_) {}

  try {
    final res = await ref.read(apiClientProvider).dio.get<dynamic>(
          AppConfig.searchJsonUrl,
        );
    final raw = res.data is String ? jsonDecode(res.data as String) : res.data;
    if (raw is List) {
      try {
        await prefs?.setString(_searchIndexCacheKey, jsonEncode(raw));
      } catch (_) {}
      return raw;
    }
  } catch (_) {}

  return cached ?? const [];
}

/// Unique Persian topic tags extracted from `/search.json` (with offline cache).
final searchIndexTagsProvider = FutureProvider<List<String>>((ref) async {
  try {
    final raw = await _loadSearchIndexJson(ref);
    final seen = <String>{};
    final ordered = <String>[];
    for (final entry in raw.whereType<Map<String, dynamic>>()) {
      final tags = entry['tags'];
      if (tags is List) {
        for (final t in tags) {
          final tag = t.toString().trim();
          if (tag.isNotEmpty && seen.add(tag)) {
            ordered.add(tag);
          }
        }
      }
    }
    return ordered.take(18).toList(growable: false);
  } catch (_) {
    return const [];
  }
});

/// Map of work slug -> list of normalized tags extracted from `/search.json` (with offline cache).
final searchIndexBySlugTagsProvider =
    FutureProvider<Map<String, List<String>>>((ref) async {
  try {
    final raw = await _loadSearchIndexJson(ref);
    final map = <String, List<String>>{};
    for (final entry in raw.whereType<Map<String, dynamic>>()) {
      final url = (entry['url'] ?? '').toString();
      final slug = (entry['slug'] ?? '').toString().trim().isNotEmpty
          ? (entry['slug'] ?? '').toString().trim()
          : (url
                  .split('/')
                  .where((s) => s.isNotEmpty)
                  .lastOrNull
                  ?.replaceAll('.html', '') ??
              '');
      if (slug.isEmpty) continue;
      final tagsRaw = entry['tags'];
      if (tagsRaw is List) {
        final tags = tagsRaw
            .map((t) => t.toString().trim())
            .where((t) => t.isNotEmpty)
            .toList(growable: false);
        if (tags.isNotEmpty) {
          map[slug] = tags;
        }
      }
    }
    return map;
  } catch (_) {
    return const {};
  }
});

/// Ownership map (`slug -> access_type`) for the authenticated user (`✓ خریده‌اید`
/// for `purchase`, `✓ دسترسی فعال` for creators, admins, gifts, and guest
/// readers), backed by Supabase `entitlements`, `GET /api/site/admin`, and cache.
final ownedAccessTypesProvider =
    FutureProvider<Map<String, String>>((ref) async {
  final auth = ref.watch(authProvider);
  final client = ref.watch(supabaseClientProvider);
  final books = ref.watch(catalogProvider.select((c) => c.books));
  final user = auth.user;
  if (!auth.isLoggedIn || user == null) {
    return const <String, String>{};
  }

  SharedPreferences? prefs;
  final cached = <String, String>{};
  var cachedAdmin = false;
  try {
    prefs = await SharedPreferences.getInstance();
    final rawMapStr = prefs.getString('$_ownedAccessTypesPrefix${user.id}');
    if (rawMapStr != null && rawMapStr.isNotEmpty) {
      final decoded = jsonDecode(rawMapStr);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          final slug = normalizeWorkSlug(k.toString());
          final type = v.toString().trim().toLowerCase();
          if (slug.isNotEmpty && type != 'saved') {
            cached[slug] = type.isEmpty ? 'purchase' : type;
          }
        });
      }
    }
    if (cached.isEmpty) {
      final legacy = prefs.getStringList('$_ownedSlugsPrefix${user.id}') ?? const [];
      for (final rawSlug in legacy) {
        final slug = normalizeWorkSlug(rawSlug);
        if (slug.isNotEmpty) cached[slug] = 'other';
      }
    }
    cachedAdmin = prefs.getBool('$_isAdminPrefix${user.id}') ?? false;
    if (cachedAdmin) {
      AsbRoleCache.setKnownAdmin(user.id, true);
    }
  } catch (_) {}

  if (client == null) {
    if (cachedAdmin) {
      for (final b in books) {
        if (b.isPremium) cached[b.slug] = 'admin';
      }
    }
    return cached;
  }

  try {
    final results = await Future.wait<Object?>([
      client
          .from('entitlements')
          .select('content_slug,access_type')
          .eq('user_id', user.id)
          .then<Object?>((v) => v)
          .catchError((_) => null),
      ref
          .read(apiClientProvider)
          .getApi('/site/admin')
          .then<Object?>((v) => v)
          .catchError((_) => null),
    ]).timeout(const Duration(seconds: 8));

    final rawRows = results[0] as List<dynamic>?;
    final accessMap =
        rawRows != null ? <String, String>{} : <String, String>{...cached};
    if (rawRows != null) {
      for (final row in rawRows.whereType<Map<String, dynamic>>()) {
        final type = (row['access_type'] ?? '').toString().trim().toLowerCase();
        if (type == 'saved') continue;
        final slug = normalizeWorkSlug((row['content_slug'] ?? '').toString());
        if (slug.isNotEmpty) {
          accessMap[slug] = type.isEmpty ? 'purchase' : type;
        }
      }
    }

    final adminRes = results[1] as Map<String, dynamic>?;
    final isAdmin =
        adminRes != null ? (adminRes['isAdmin'] == true) : cachedAdmin;
    AsbRoleCache.setKnownAdmin(user.id, isAdmin);
    if (isAdmin) {
      for (final b in books) {
        if (b.isPremium) accessMap[b.slug] = 'admin';
      }
    }

    try {
      if (rawRows != null || isAdmin) {
        await prefs?.setString(
          '$_ownedAccessTypesPrefix${user.id}',
          jsonEncode(accessMap),
        );
        await prefs?.setStringList(
          '$_ownedSlugsPrefix${user.id}',
          accessMap.keys.toList(growable: false),
        );
      }
      if (adminRes != null) {
        await prefs?.setBool('$_isAdminPrefix${user.id}', isAdmin);
      }
    } catch (_) {}

    return accessMap;
  } catch (_) {
    if (cachedAdmin) {
      for (final b in books) {
        if (b.isPremium) cached[b.slug] = 'admin';
      }
    }
    return cached;
  }
});

/// Owned slugs for the currently authenticated user, derived from
/// [ownedAccessTypesProvider].
final ownedSlugsProvider = FutureProvider<Set<String>>((ref) async {
  final map = await ref.watch(ownedAccessTypesProvider.future);
  return map.keys.toSet();
});

/// Preorder/upcoming books catalog from `data/preorder.json` with local cache.
final preorderProvider = FutureProvider<PreorderData>((ref) async {
  SharedPreferences? prefs;
  PreorderData? cached;
  try {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_preorderCacheKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        cached = PreorderData.fromJson(decoded);
      }
    }
  } catch (_) {}

  try {
    final fresh = await ref.read(apiClientProvider).fetchPreorder();
    try {
      await prefs?.setString(_preorderCacheKey, jsonEncode(fresh.toJson()));
    } catch (_) {}
    return fresh;
  } catch (_) {
    return cached ?? PreorderData.empty;
  }
});

/// Real paid-buyer count for a preorder slug via `/api/preorder/counts`.
final preorderCountProvider =
    FutureProvider.family<int, String>((ref, slug) async {
  final clean = slug.trim().toLowerCase();
  if (clean.isEmpty) return 0;
  try {
    final res = await ref.read(apiClientProvider).getApi(
      '/preorder/counts',
      queryParameters: {'slugs': clean},
    );
    final raw = res[clean] ??
        (res['counts'] is Map ? (res['counts'] as Map)[clean] : null);
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
  } catch (_) {}
  return 0;
});

/// Persists merged cloud `reading_progress` rows per user for instant offline use.
Future<void> saveCloudProgressCache(
  String userId,
  List<Map<String, dynamic>> rows,
) async {
  if (userId.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_cloudProgressPrefix$userId', jsonEncode(rows));
  } catch (_) {}
}

/// Inserts or updates a single work's cached cloud `reading_progress` row.
Future<void> upsertCloudProgressCacheEntry(
  String userId,
  Map<String, dynamic> row,
) async {
  if (userId.isEmpty) return;
  final targetSlug = normalizeWorkSlug(
    (row['content_slug'] ?? row['slug'] ?? '').toString(),
  );
  if (targetSlug.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_cloudProgressPrefix$userId');
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final slug = normalizeWorkSlug(
              (item['content_slug'] ?? item['slug'] ?? '').toString(),
            );
            if (slug != targetSlug) list.add(item);
          }
        }
      }
    }
    list.add({
      ...row,
      'content_slug': targetSlug,
    });
    await prefs.setString('$_cloudProgressPrefix$userId', jsonEncode(list));
  } catch (_) {}
}

/// In-progress reading rows merged from cloud Supabase `reading_progress` (with
/// offline SharedPreferences cache) and local Drift `LocalProgress`.
final continueReadingProvider = FutureProvider<List<LocalProgressData>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isLoggedIn || auth.user == null) {
    return const <LocalProgressData>[];
  }
  final client = ref.watch(supabaseClientProvider);
  final books = ref.watch(catalogProvider.select((c) => c.books));
  final ownedSlugs =
      ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
  final bookBySlug = <String, WorkSummary>{
    for (final b in books) b.slug: b,
  };
  final db = ref.read(appDatabaseProvider);

  final bySlug = <String, LocalProgressData>{};
  final completedSlugs = <String>{};

  void mergeRow({
    required String rawSlug,
    required String paragraphId,
    required double scrollPercent,
    required int readingSeconds,
    required DateTime updatedAt,
    required bool synced,
    bool isCompleted = false,
  }) {
    final slug = normalizeWorkSlug(rawSlug);
    if (slug.isEmpty) return;
    if (isCompleted || scrollPercent >= 99.5) {
      completedSlugs.add(slug);
    }
    final existing = bySlug[slug];
    if (existing == null || !updatedAt.isBefore(existing.updatedAt)) {
      bySlug[slug] = LocalProgressData(
        contentSlug: slug,
        paragraphId: paragraphId,
        scrollPercent: isCompleted ? 100.0 : scrollPercent,
        readingSeconds: readingSeconds,
        updatedAt: updatedAt,
        synced: synced,
      );
    }
  }

  try {
    final localRows = await db.select(db.localProgress).get();
    for (final r in localRows) {
      mergeRow(
        rawSlug: r.contentSlug,
        paragraphId: r.paragraphId,
        scrollPercent: r.scrollPercent,
        readingSeconds: r.readingSeconds,
        updatedAt: r.updatedAt,
        synced: r.synced,
        isCompleted: r.scrollPercent >= 99.5,
      );
    }
  } catch (_) {}

  final user = auth.user;
  if (auth.isLoggedIn && user != null) {
    List<Map<String, dynamic>> cloudRows = const [];
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cloudProgressPrefix${user.id}');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          cloudRows = decoded.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (_) {}

    if (client != null) {
      try {
        final rows = await client
            .from('reading_progress')
            .select('*')
            .eq('user_id', user.id)
            .timeout(const Duration(seconds: 3));
        cloudRows = (rows as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        await saveCloudProgressCache(user.id, cloudRows);
      } catch (_) {
        // Offline fallback keeps cached cloudRows.
      }
    }

    for (final row in cloudRows) {
      final chunkKey = (row['chunk_key'] ?? '').toString();
      if (chunkKey == 'sample') continue;
      final isDone = row['is_completed'] == true;
      final pctRaw = row['percentage'] ?? row['scroll_percent'];
      final pct = pctRaw is num
          ? pctRaw.toDouble()
          : (double.tryParse((pctRaw ?? '').toString()) ?? (isDone ? 100.0 : 0.0));
      final updatedRaw = (row['updated_at'] ?? '').toString();
      final updated = DateTime.tryParse(updatedRaw) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      mergeRow(
        rawSlug: (row['content_slug'] ?? '').toString(),
        paragraphId: (row['paragraph_id'] ?? '').toString(),
        scrollPercent: isDone ? 100.0 : pct,
        readingSeconds: row['reading_seconds'] is num
            ? (row['reading_seconds'] as num).round()
            : 0,
        updatedAt: updated,
        synced: true,
        isCompleted: isDone || pct >= 99.5,
      );
    }
  }

  final filtered = bySlug.values.where((r) {
    if (completedSlugs.contains(r.contentSlug)) return false;
    if (!(r.scrollPercent > 0 && r.scrollPercent < 100)) return false;
    final book = bookBySlug[r.contentSlug];
    if (bookBySlug.isNotEmpty && (book == null || !book.isReaderEnabled)) {
      return false;
    }
    if (book != null && book.isPremium && !ownedSlugs.contains(r.contentSlug)) {
      return false;
    }
    return true;
  }).toList();
  filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return filtered;
});

final homeCommunityStatsProvider =
    StreamProvider<HomeCommunityStats>((ref) async* {
  final api = ref.read(apiClientProvider);
  var supporters = 69;
  var installs = AppInstallStats.empty;

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    final savedSupporters = prefs.getInt(_supportersCacheKey);
    if (savedSupporters != null && savedSupporters >= 5) {
      supporters = savedSupporters;
    }
    final savedInstallsRaw = prefs.getString(_appInstallsCacheKey);
    if (savedInstallsRaw != null && savedInstallsRaw.isNotEmpty) {
      final decoded = jsonDecode(savedInstallsRaw);
      if (decoded is Map<String, dynamic>) {
        installs = AppInstallStats.fromJson(decoded);
      }
    }
  } catch (_) {}

  yield HomeCommunityStats(supporters: supporters, installs: installs);

  var updatedSupporters = supporters;
  var updatedInstalls = installs;
  var changed = false;

  try {
    final results = await Future.wait<Object?>([
      api
          .getApi('/app-installs')
          .timeout(const Duration(seconds: 6))
          .then<Object?>((v) => v)
          .catchError((_) => null),
      api
          .getApi('/supporters')
          .timeout(const Duration(seconds: 6))
          .then<Object?>((v) => v)
          .catchError((_) => null),
    ]);

    final instRaw = results[0];
    if (instRaw is Map<String, dynamic> && instRaw['total'] is num) {
      final parsed = AppInstallStats.fromJson(instRaw);
      if (parsed.total > 0) {
        updatedInstalls = parsed;
        changed = true;
        await prefs?.setString(
          _appInstallsCacheKey,
          jsonEncode(parsed.toJson()),
        );
      }
    }

    final supRaw = results[1];
    if (supRaw is Map<String, dynamic> && supRaw['daramet'] is num) {
      final d = (supRaw['daramet'] as num).toInt();
      final g = supRaw['gateway'] is num ? (supRaw['gateway'] as num).toInt() : 0;
      final sum = d + g;
      if (sum >= 5) {
        updatedSupporters = sum;
        changed = true;
        await prefs?.setInt(_supportersCacheKey, sum);
      }
    }
  } catch (_) {}

  if (changed) {
    yield HomeCommunityStats(
      supporters: updatedSupporters,
      installs: updatedInstalls,
    );
  }
});
