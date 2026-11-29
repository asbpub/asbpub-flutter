import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import '../models/work.dart';

class TopStatsResponse {
  const TopStatsResponse({
    required this.topViews,
    required this.topLikes,
  });

  final List<Map<String, dynamic>> topViews;
  final List<Map<String, dynamic>> topLikes;
}

class NewsletterResult {
  const NewsletterResult({required this.success, required this.message});

  final bool success;
  final String message;
}

/// Handles live HTTP communication with asbpub.ir and bundled offline fallbacks.
class AsbApiService {
  AsbApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const Duration _timeout = Duration(seconds: 12);

  Map<String, Map<String, dynamic>>? _richMetaCache;

  Future<Map<String, Map<String, dynamic>>> _loadRichMeta() async {
    if (_richMetaCache != null) return _richMetaCache!;
    try {
      final raw = await rootBundle.loadString('assets/data/catalog_rich.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final mapped = <String, Map<String, dynamic>>{};
        decoded.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            mapped[key] = value;
          }
        });
        _richMetaCache = mapped;
        return mapped;
      }
    } catch (_) {
      // Optional enrichment asset.
    }
    _richMetaCache = const {};
    return const {};
  }

  Future<List<WorkItem>> loadBundledCatalog() async {
    try {
      final booksRaw = await rootBundle.loadString('assets/data/books.json');
      final searchRaw = await rootBundle.loadString('assets/data/search.json');
      final richMeta = await _loadRichMeta();
      return _parseAndMergeCatalog(booksRaw, searchRaw, richMeta);
    } catch (_) {
      return const [];
    }
  }

  Future<List<CreatorItem>> loadBundledCreators() async {
    try {
      final raw = await rootBundle.loadString('assets/data/authors.json');
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(CreatorItem.fromJson)
            .toList(growable: false);
      }
    } catch (_) {
      // Ignore asset load failure.
    }
    return const [];
  }

  /// Fetches live books.json and search.json from https://www.asbpub.ir.
  Future<List<WorkItem>> fetchLiveCatalog() async {
    final results = await Future.wait<http.Response>([
      _client.get(Uri.parse(AsbConfig.booksCatalogUrl)).timeout(_timeout),
      _client.get(Uri.parse(AsbConfig.searchIndexUrl)).timeout(_timeout),
    ]);

    final booksResp = results[0];
    final searchResp = results[1];

    if (booksResp.statusCode != 200) {
      throw Exception('HTTP ${booksResp.statusCode} loading books.json');
    }

    final booksBody = utf8.decode(booksResp.bodyBytes);
    final searchBody = searchResp.statusCode == 200
        ? utf8.decode(searchResp.bodyBytes)
        : '[]';
    final richMeta = await _loadRichMeta();

    return _parseAndMergeCatalog(booksBody, searchBody, richMeta);
  }

  List<WorkItem> _parseAndMergeCatalog(
    String booksRaw,
    String searchRaw,
    Map<String, Map<String, dynamic>> richMeta,
  ) {
    final booksJson = jsonDecode(booksRaw);
    final searchJson = jsonDecode(searchRaw);

    final tagsByUrl = <String, List<String>>{};
    if (searchJson is List) {
      for (final item in searchJson) {
        if (item is Map<String, dynamic>) {
          final url = (item['url'] ?? '').toString();
          final rawTags = item['tags'];
          if (url.isNotEmpty && rawTags is List) {
            tagsByUrl[url] = rawTags
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList(growable: false);
          }
        }
      }
    }

    if (booksJson is! List) return const [];
    final items = <WorkItem>[];
    for (final raw in booksJson) {
      if (raw is Map<String, dynamic>) {
        final work = WorkItem.fromBookJson(raw);
        final tags = tagsByUrl[work.url] ?? const <String>[];
        final rich = richMeta[work.url];
        final richSummary = (rich?['summary'] ?? '').toString();
        final richSection = (rich?['section'] ?? '').toString();
        final richAuthorsPlain = (rich?['authors_plain'] ?? '').toString();
        final richDate = (rich?['date'] ?? '').toString();
        final richSale = rich?['sale_percent'] is num
            ? (rich?['sale_percent'] as num).toInt()
            : 0;
        final richUpcoming = rich?['is_upcoming'] == true;

        items.add(
          work.copyWith(
            tags: tags,
            summary: work.summary.isNotEmpty ? work.summary : richSummary,
            section: work.section.isNotEmpty ? work.section : richSection,
            authorsPlain: work.authorsPlain.isNotEmpty
                ? work.authorsPlain
                : richAuthorsPlain,
            date: work.date.isNotEmpty ? work.date : richDate,
            salePercent: richSale,
            isUpcoming: richUpcoming,
          ),
        );
      }
    }
    return items;
  }

  Future<TopStatsResponse> fetchTopStats() async {
    final response = await _client
        .get(Uri.parse(AsbConfig.topStatsUrl))
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} loading /api/top');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      return const TopStatsResponse(topViews: [], topLikes: []);
    }

    List<Map<String, dynamic>> extract(String key) {
      final list = decoded[key];
      if (list is! List) return const [];
      return list.whereType<Map<String, dynamic>>().toList(growable: false);
    }

    return TopStatsResponse(
      topViews: extract('topViews'),
      topLikes: extract('topLikes'),
    );
  }

  Future<int?> fetchSupportersCount() async {
    try {
      final response = await _client
          .get(Uri.parse(AsbConfig.supportersUrl))
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        final count = decoded['count'] ?? decoded['supporters'];
        if (count is num) {
          return AsbConfig.darametSupportersBase + count.toInt();
        }
      }
    } catch (_) {
      // Fallback to baseline count.
    }
    return null;
  }

  Future<String> _getOrCreateVisitorId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('asb_visitor_id');
    if (id == null || id.isEmpty) {
      final rand = Random();
      final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
      id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('asb_visitor_id', id);
    }
    return id;
  }

  /// Registers a view (once per work) or fetches stats matching 07-story-interactions.js.
  Future<WorkStats> fetchOrRegisterWorkStats(WorkItem work) async {
    final prefs = await SharedPreferences.getInstance();
    final viewKey = 'viewed_${work.key}';
    final likeKey = 'liked_${work.key}';
    final hasViewed = prefs.getBool(viewKey) ?? false;
    final hasLiked = prefs.getBool(likeKey) ?? false;
    final visitorId = await _getOrCreateVisitorId();

    final action = hasViewed ? 'get_stats' : 'add_view';
    final response = await _client
        .post(
          Uri.parse(AsbConfig.viewStatsUrl),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'url': work.key,
            'title': work.title,
            'author': work.author,
            'cover': work.coverUrl,
            'action': action,
            'visitorId': visitorId,
          }),
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      return WorkStats(views: 0, likes: hasLiked ? 1 : 0, hasLiked: hasLiked);
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    var views = 0;
    var likes = 0;
    if (decoded is Map<String, dynamic>) {
      views = int.tryParse(decoded['views']?.toString() ?? '') ?? 0;
      likes = int.tryParse(decoded['likes']?.toString() ?? '') ?? 0;
    }
    if (hasLiked && likes == 0) likes = 1;
    if (action == 'add_view') {
      await prefs.setBool(viewKey, true);
    }

    return WorkStats(views: views, likes: likes, hasLiked: hasLiked);
  }

  /// Toggles like/unlike on /api/like matching 07-story-interactions.js.
  Future<WorkStats> toggleLike(WorkItem work, WorkStats current) async {
    final prefs = await SharedPreferences.getInstance();
    final likeKey = 'liked_${work.key}';
    final visitorId = await _getOrCreateVisitorId();
    final nextLiked = !current.hasLiked;
    final action = nextLiked ? 'like' : 'unlike';

    await prefs.setBool(likeKey, nextLiked);
    final optimisticLikes =
        nextLiked ? current.likes + 1 : max(0, current.likes - 1);

    try {
      final response = await _client
          .post(
            Uri.parse(AsbConfig.likeUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'url': work.key,
              'title': work.title,
              'author': work.author,
              'cover': work.coverUrl,
              'action': action,
              'visitorId': visitorId,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final serverLikes =
              int.tryParse(decoded['likes']?.toString() ?? '') ?? 0;
          return WorkStats(
            views: current.views,
            likes: serverLikes > 0 ? serverLikes : optimisticLikes,
            hasLiked: nextLiked,
          );
        }
      }
    } catch (_) {
      // Keep optimistic count if offline.
    }

    return WorkStats(
      views: current.views,
      likes: optimisticLikes,
      hasLiked: nextLiked,
    );
  }

  /// Subscribes an email to the live newsletter endpoint (/api/newsletter).
  Future<NewsletterResult> subscribeNewsletter(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      return const NewsletterResult(
        success: false,
        message: 'نشانی ایمیلتان را وارد کنید.',
      );
    }
    final emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
    if (!emailRegex.hasMatch(trimmed)) {
      return const NewsletterResult(
        success: false,
        message: 'این نشانی ایمیل درست به نظر نمی‌رسد.',
      );
    }

    try {
      final response = await _client
          .post(
            Uri.parse(AsbConfig.newsletterUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'email': trimmed}),
          )
          .timeout(_timeout);

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map<String, dynamic> &&
          decoded['success'] == true) {
        return NewsletterResult(
          success: true,
          message: (decoded['message'] ??
                  'شما عضو خبرنامه‌ی اسب شدید. سپاسگزاریم.')
              .toString(),
        );
      }
      final errMsg = decoded is Map<String, dynamic>
          ? (decoded['error'] ?? 'خطا در ثبت عضویت.').toString()
          : 'خطا در ثبت عضویت.';
      return NewsletterResult(success: false, message: errMsg);
    } catch (_) {
      return const NewsletterResult(
        success: false,
        message: 'ارتباط با سرور برقرار نشد.',
      );
    }
  }
}
