import '../config/app_config.dart';

/// Compact work metadata matching `data/books.json`.
class WorkSummary {
  const WorkSummary({
    required this.bookId,
    required this.slug,
    required this.title,
    required this.author,
    required this.translator,
    required this.url,
    required this.key,
    required this.cover,
    required this.category,
    required this.isPremium,
    required this.price,
    required this.isReaderEnabled,
  });

  final String bookId;
  final String slug;
  final String title;
  final String author;
  final String translator;
  final String url;
  final String key;
  final String cover;
  final String category;
  final bool isPremium;
  final int price;
  final bool isReaderEnabled;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);
  String get fullUrl => AppConfig.resolveSiteUrl(url);

  factory WorkSummary.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString();
    return WorkSummary(
      bookId: (json['book_id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      translator: (json['translator'] ?? '').toString(),
      url: url,
      key: (json['key'] ?? url).toString(),
      cover: (json['cover'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: _asInt(json['price']),
      isReaderEnabled: json['is_reader_enabled'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'slug': slug,
        'title': title,
        'author': author,
        'translator': translator,
        'url': url,
        'key': key,
        'cover': cover,
        'category': category,
        'is_premium': isPremium,
        'price': price,
        'is_reader_enabled': isReaderEnabled,
      };
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
