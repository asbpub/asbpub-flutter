import '../config/app_config.dart';
import 'landing_model.dart';

class SeriesWorkItem {
  const SeriesWorkItem({
    required this.bookId,
    required this.slug,
    required this.order,
    required this.title,
    required this.author,
    required this.translator,
    required this.url,
    required this.key,
    required this.cover,
    required this.category,
    required this.isPremium,
    required this.price,
    required this.readingTime,
  });

  final String bookId;
  final String slug;
  final int? order;
  final String title;
  final String author;
  final String translator;
  final String url;
  final String key;
  final String cover;
  final String category;
  final bool isPremium;
  final int price;
  final int readingTime;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'slug': slug,
        'order': order,
        'title': title,
        'author': author,
        'translator': translator,
        'url': url,
        'key': key,
        'cover': cover,
        'category': category,
        'is_premium': isPremium,
        'price': price,
        'reading_time': readingTime,
      };

  factory SeriesWorkItem.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString();
    return SeriesWorkItem(
      bookId: (json['book_id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      order: json['order'] is num ? (json['order'] as num).round() : null,
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      translator: (json['translator'] ?? '').toString(),
      url: url,
      key: (json['key'] ?? url).toString(),
      cover: (json['cover'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: json['price'] is num ? (json['price'] as num).round() : 0,
      readingTime:
          json['reading_time'] is num ? (json['reading_time'] as num).round() : 0,
    );
  }
}

class SeriesModel {
  const SeriesModel({
    required this.slug,
    required this.name,
    required this.author,
    required this.authorSlug,
    required this.authorCount,
    required this.translator,
    required this.translatorSlug,
    required this.translatorCount,
    required this.works,
    this.tagline = '',
    this.description = '',
    this.cover = '',
    this.theme = const <String, String>{},
    this.customLandingUrl = '',
    this.landingBlocks = const <AsbLandingBlock>[],
  });

  final String slug;
  final String name;
  final String author;
  final String authorSlug;
  final int authorCount;
  final String translator;
  final String translatorSlug;
  final int translatorCount;
  final List<SeriesWorkItem> works;
  final String tagline;
  final String description;
  final String cover;
  final Map<String, String> theme;
  final String customLandingUrl;
  final List<AsbLandingBlock> landingBlocks;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'author': author,
        'author_slug': authorSlug,
        'author_count': authorCount,
        'translator': translator,
        'translator_slug': translatorSlug,
        'translator_count': translatorCount,
        'works': [for (final w in works) w.toJson()],
        if (tagline.isNotEmpty) 'tagline': tagline,
        if (description.isNotEmpty) 'description': description,
        if (cover.isNotEmpty) 'cover': cover,
        if (theme.isNotEmpty) 'theme': theme,
        if (customLandingUrl.isNotEmpty) 'custom_landing_url': customLandingUrl,
        if (landingBlocks.isNotEmpty)
          'landing_blocks': [for (final b in landingBlocks) b.toJson()],
      };

  factory SeriesModel.fromJson(Map<String, dynamic> json) {
    final themeMap = <String, String>{};
    if (json['theme'] is Map) {
      (json['theme'] as Map).forEach((k, v) {
        final s = (v ?? '').toString().trim();
        if (s.isNotEmpty) themeMap[k.toString()] = s;
      });
    }
    return SeriesModel(
      slug: (json['slug'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      authorSlug: (json['author_slug'] ?? '').toString(),
      authorCount:
          json['author_count'] is num ? (json['author_count'] as num).round() : 0,
      translator: (json['translator'] ?? '').toString(),
      translatorSlug: (json['translator_slug'] ?? '').toString(),
      translatorCount: json['translator_count'] is num
          ? (json['translator_count'] as num).round()
          : 0,
      works: (json['works'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SeriesWorkItem.fromJson)
          .toList(growable: false),
      tagline: (json['tagline'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      cover: (json['cover'] ?? '').toString().trim(),
      theme: themeMap,
      customLandingUrl: (json['custom_landing_url'] ?? '').toString().trim(),
      landingBlocks: AsbLandingBlock.parseList(json['landing_blocks']),
    );
  }
}
