import 'package:flutter/foundation.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/persian_utils.dart';
import '../models/work.dart';
import '../services/asb_api_service.dart';

/// Central catalog state backing Home, Categories, Creators, Search, and Detail screens.
class CatalogProvider extends ChangeNotifier {
  CatalogProvider({AsbApiService? api}) : _api = api ?? AsbApiService();

  final AsbApiService _api;
  AsbApiService get api => _api;

  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isLoadingTop = true;
  String? _errorMessage;

  List<WorkItem> _allWorks = const [];
  List<CreatorItem> _creators = const [];
  List<RankedWork> _topViews = const [];
  List<RankedWork> _topLikes = const [];
  int _supportersCount = AsbConfig.darametSupportersBase + 4;

  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoadingTop => _isLoadingTop;
  String? get errorMessage => _errorMessage;

  List<WorkItem> get allWorks => _allWorks;
  List<CreatorItem> get creators => _creators;
  List<RankedWork> get topViews => _topViews;
  List<RankedWork> get topLikes => _topLikes;

  /// Literary works excluding magazine articles (matches build.py latest_stories).
  List<WorkItem> get literaryWorks =>
      _allWorks.where((w) => !w.isMagazine).toList(growable: false);

  /// Magazine articles (مجله‌ی اسب).
  List<WorkItem> get magazineWorks =>
      _allWorks.where((w) => w.isMagazine).toList(growable: false);

  /// Up to 5 featured works for the top hero carousel.
  List<WorkItem> get heroWorks {
    final pool = literaryWorks.where((w) => w.cover.isNotEmpty).toList();
    if (pool.length <= 5) return pool;
    return pool.take(5).toList(growable: false);
  }

  /// Latest 6 literary works for the homepage main column.
  List<WorkItem> get homeLatestWorks =>
      literaryWorks.take(6).toList(growable: false);

  /// Category shelves with at least 3 works (matching build.py HOME_SHELF_MINIMUM).
  List<HomeShelfData> get homeShelves {
    final result = <HomeShelfData>[];
    for (final def in AsbConfig.homeShelves) {
      final matching = _allWorks
          .where((w) => w.categoryGroup == def.id)
          .take(10)
          .toList(growable: false);
      if (matching.length >= 3) {
        result.add(
          HomeShelfData(
            id: def.id,
            title: def.title,
            subtitle: def.subtitle,
            works: matching,
          ),
        );
      }
    }
    return result;
  }

  /// Top 12 most frequent tags across all works (matches build.py HOME_TOP_TAGS).
  List<String> get topTags {
    final counts = <String, int>{};
    for (final w in _allWorks) {
      for (final tag in w.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(12).map((e) => e.key).toList(growable: false);
  }

  SiteStats get siteStats => SiteStats(
        worksCount: literaryWorks.length,
        creatorsCount: _creators.length,
        magazineCount: magazineWorks.length,
        supportersCount: _supportersCount,
      );

  /// Loads bundled JSON first for instant UI paint, then refreshes live from asbpub.ir.
  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final bundledWorks = await _api.loadBundledCatalog();
    final bundledCreators = await _api.loadBundledCreators();
    if (bundledWorks.isNotEmpty) {
      _allWorks = bundledWorks;
      _creators = bundledCreators;
      _isLoading = false;
      notifyListeners();
    }

    await refresh();
  }

  Future<void> refresh() async {
    _isRefreshing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final liveWorks = await _api.fetchLiveCatalog();
      if (liveWorks.isNotEmpty) {
        _allWorks = liveWorks;
      }
      if (_creators.isEmpty) {
        _creators = await _api.loadBundledCreators();
      }
    } catch (_) {
      if (_allWorks.isEmpty) {
        _errorMessage = 'خطا در دریافت فهرست آثار. لطفاً اتصال اینترنت را بررسی کنید.';
      }
    } finally {
      _isLoading = false;
      _isRefreshing = false;
      notifyListeners();
    }

    await Future.wait([
      _loadTopStats(),
      _loadSupporters(),
    ]);
  }

  Future<void> _loadTopStats() async {
    _isLoadingTop = true;
    notifyListeners();

    try {
      final stats = await _api.fetchTopStats();
      final byKey = <String, WorkItem>{};
      for (final w in _allWorks) {
        if (w.key.isNotEmpty) byKey[w.key] = w;
        if (w.url.isNotEmpty) byKey[w.url] = w;
      }

      List<RankedWork> mapList(List<Map<String, dynamic>> rawList) {
        return rawList.take(5).map((item) {
          final rawUrl = (item['url'] ?? '').toString();
          final matched = byKey[rawUrl];
          return RankedWork(
            title: matched?.title ?? (item['title'] ?? 'بدون عنوان').toString(),
            author: matched?.author ?? (item['author'] ?? '').toString(),
            url: matched?.url ?? rawUrl,
            cover: matched?.cover ?? (item['cover'] ?? '').toString(),
            work: matched,
          );
        }).toList(growable: false);
      }

      _topViews = mapList(stats.topViews);
      _topLikes = mapList(stats.topLikes);
    } catch (_) {
      // Fall back gracefully when offline.
    } finally {
      _isLoadingTop = false;
      notifyListeners();
    }
  }

  Future<void> _loadSupporters() async {
    final liveSupporters = await _api.fetchSupportersCount();
    if (liveSupporters != null && liveSupporters >= 5) {
      _supportersCount = liveSupporters;
      notifyListeners();
    }
  }

  List<WorkItem> worksForCategory(String categoryId) {
    if (categoryId == 'latest' || categoryId == 'all') {
      return literaryWorks;
    }
    return _allWorks
        .where((w) => w.categoryGroup == categoryId)
        .toList(growable: false);
  }

  List<WorkItem> worksForTag(String tag) {
    final target = PersianUtils.normalizePersian(tag);
    return _allWorks
        .where((w) =>
            w.tags.any((t) => PersianUtils.normalizePersian(t) == target))
        .toList(growable: false);
  }

  List<WorkItem> worksForCreator(CreatorItem creator) {
    final target = PersianUtils.normalizePersian(creator.name);
    return _allWorks.where((w) {
      final matchAuthor = PersianUtils.normalizePersian(w.author) == target;
      final matchTranslator =
          PersianUtils.normalizePersian(w.translator) == target;
      return matchAuthor || matchTranslator;
    }).toList(growable: false);
  }

  CreatorItem? findCreatorByName(String name) {
    final target = PersianUtils.normalizePersian(name);
    if (target.isEmpty) return null;
    for (final c in _creators) {
      if (PersianUtils.normalizePersian(c.name) == target) {
        return c;
      }
    }
    return null;
  }

  /// Mirrors js/src/06-inline-smart-search-system.js matching title, author,
  /// translator, category title, and tags with Persian normalization.
  List<WorkItem> searchWorks(String rawQuery) {
    final query = PersianUtils.normalizePersian(rawQuery.trim());
    if (query.isEmpty) return const [];

    return _allWorks.where((w) {
      if (PersianUtils.normalizePersian(w.title).contains(query)) return true;
      if (PersianUtils.normalizePersian(w.author).contains(query)) return true;
      if (PersianUtils.normalizePersian(w.translator).contains(query)) {
        return true;
      }
      if (PersianUtils.normalizePersian(w.categoryTitle).contains(query)) {
        return true;
      }
      if (w.tags.any((t) => PersianUtils.normalizePersian(t).contains(query))) {
        return true;
      }
      return false;
    }).toList(growable: false);
  }

  /// Applies access filter and sort order matching 24-archive-sort-controls.js.
  static List<WorkItem> filterAndSort(
    List<WorkItem> source, {
    WorkAccessFilter accessFilter = WorkAccessFilter.all,
    WorkSortOrder sortOrder = WorkSortOrder.newest,
  }) {
    final filtered = source.where((w) {
      switch (accessFilter) {
        case WorkAccessFilter.all:
          return true;
        case WorkAccessFilter.free:
          return !w.isPremium;
        case WorkAccessFilter.paid:
          return w.isPremium;
      }
    }).toList();

    switch (sortOrder) {
      case WorkSortOrder.newest:
        break; // Catalog JSON is already ordered newest-first.
      case WorkSortOrder.titleAsc:
        filtered.sort((a, b) => a.title.compareTo(b.title));
        break;
      case WorkSortOrder.priceAsc:
        filtered.sort((a, b) => a.price.compareTo(b.price));
        break;
    }

    return filtered;
  }
}
