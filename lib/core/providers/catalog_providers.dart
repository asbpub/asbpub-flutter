import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_provider.dart';
import '../config/app_config.dart';
import '../database/app_database.dart';
import '../models/creator_model.dart';
import '../models/series_model.dart';
import '../models/work_detail.dart';
import '../models/work_summary.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';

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
      if (cached.isNotEmpty) {
        state = state.copyWith(
          books: cached.map(_fromCachedRow).toList(growable: false),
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

      state = state.copyWith(
        series: series ?? state.series,
        creators: creators ?? state.creators,
        isInitialLoading: false,
        isRefreshing: false,
      );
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

  Future<void> _persistBooks(List<WorkSummary> books) async {
    try {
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
    required this.cover,
    required this.url,
    required this.slug,
  });

  final String title;
  final String author;
  final String cover;
  final String url;
  final String slug;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);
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
      final fallbackSlug =
          rawUrl.split('/').where((s) => s.isNotEmpty).lastOrNull ?? '';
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

  try {
    final res = await api.getApi('/top');
    return HomeTopStats(
      topViews: parseList(res['topViews']),
      topLikes: parseList(res['topLikes']),
    );
  } catch (_) {
    return const HomeTopStats();
  }
});

/// Fetches public work JSON (`data/works/<slug>.json`) on demand for rich
/// summary/hook snippets on Home without changing `data/books.json`.
final workSummarySnippetProvider =
    FutureProvider.family<WorkDetail?, String>((ref, slug) async {
  if (slug.isEmpty) return null;
  try {
    return await ref.read(apiClientProvider).fetchWorkDetail(slug);
  } catch (_) {
    return null;
  }
});

/// Unique Persian topic tags extracted from `/search.json`.
final searchIndexTagsProvider = FutureProvider<List<String>>((ref) async {
  try {
    final res = await ref.read(apiClientProvider).dio.get<dynamic>(
          AppConfig.searchJsonUrl,
        );
    final raw = res.data is String ? jsonDecode(res.data as String) : res.data;
    if (raw is! List) return const [];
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

/// Owned slugs for the currently authenticated user (for `✓ دسترسی فعال` pills).
final ownedSlugsProvider = FutureProvider<Set<String>>((ref) async {
  final auth = ref.watch(authProvider);
  final client = ref.watch(supabaseClientProvider);
  final user = auth.user;
  if (!auth.isLoggedIn || client == null || user == null) {
    return const <String>{};
  }
  try {
    final rows = await client
        .from('entitlements')
        .select('content_slug')
        .eq('user_id', user.id);
    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map((r) => (r['content_slug'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toSet();
  } catch (_) {
    return const <String>{};
  }
});

/// In-progress reading rows stored locally in Drift for "در حال مطالعه".
final continueReadingProvider = FutureProvider<List<LocalProgressData>>((ref) async {
  ref.watch(authProvider);
  try {
    final db = ref.read(appDatabaseProvider);
    final rows = await db.select(db.localProgress).get();
    final filtered = rows
        .where((r) => r.scrollPercent > 0 && r.scrollPercent < 99.5)
        .toList();
    filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return filtered;
  } catch (_) {
    return const [];
  }
});
