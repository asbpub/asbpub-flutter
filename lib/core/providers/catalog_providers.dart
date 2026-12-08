import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../models/creator_model.dart';
import '../models/series_model.dart';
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

      // Fetch series & creators in parallel without failing the whole catalog
      // if the new endpoints are not deployed on Vercel yet.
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
