import '../config/app_config.dart';

/// Compact work metadata matching `data/books.json`.
class WorkSummary {
  const WorkSummary({
    required this.bookId,
    required this.slug,
    required this.title,
    required this.author,
    this.authorsPlain = '',
    this.authorList = const [],
    required this.translator,
    required this.url,
    required this.key,
    required this.cover,
    required this.category,
    required this.isPremium,
    required this.price,
    required this.isReaderEnabled,
    this.isUpcoming = false,
    this.preorderPrice = 0,
    this.releaseIso = '',
    this.formattedRelease = '',
    this.landing = false,
    this.customLandingUrl = '',
    this.hasLandingBlocks = false,
    this.homeTitle = '',
    this.teaser = '',
    this.paypal = false,
    this.paypalPrice,
    this.readingTime = '',
  });

  final String bookId;
  final String slug;
  final String title;
  final String author;
  final String authorsPlain;
  final List<String> authorList;
  final String translator;
  final String url;
  final String key;
  final String cover;
  final String category;
  final bool isPremium;
  final int price;
  final bool isReaderEnabled;
  final bool isUpcoming;
  final int preorderPrice;
  final String releaseIso;
  final String formattedRelease;
  final bool landing;
  final String customLandingUrl;
  final bool hasLandingBlocks;
  final String homeTitle;
  final String teaser;
  final bool paypal;
  final double? paypalPrice;
  final String readingTime;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);
  String get fullUrl => AppConfig.resolveSiteUrl(url);

  factory WorkSummary.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? '').toString();
    final ppRaw = json['paypal_price'];
    final paypalPrice = ppRaw is num
        ? ppRaw.toDouble()
        : double.tryParse(ppRaw?.toString() ?? '');
    final rawAuthorsList = json['author_list'] is List
        ? (json['author_list'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    final authorStr = (json['author'] ?? '').toString();
    final authorsPlainStr = (json['authors_plain'] ?? authorStr).toString();
    return WorkSummary(
      bookId: (json['book_id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: authorStr,
      authorsPlain: authorsPlainStr,
      authorList: rawAuthorsList,
      translator: (json['translator'] ?? '').toString(),
      url: url,
      key: (json['key'] ?? url).toString(),
      cover: (json['cover'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: _asInt(json['price']),
      isReaderEnabled: json['is_reader_enabled'] == true,
      isUpcoming: json['is_upcoming'] == true,
      preorderPrice: _asInt(json['preorder_price']),
      releaseIso: (json['release_iso'] ?? '').toString(),
      formattedRelease: (json['formatted_release'] ?? '').toString(),
      landing: json['landing'] == true,
      customLandingUrl: (json['custom_landing_url'] ?? '').toString().trim(),
      hasLandingBlocks: json['has_landing_blocks'] == true,
      homeTitle: (json['home_title'] ?? '').toString(),
      teaser: (json['teaser'] ?? '').toString(),
      paypal: json['paypal'] == true,
      paypalPrice: paypalPrice,
      readingTime: (json['reading_time'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'slug': slug,
        'title': title,
        'author': author,
        if (authorsPlain.isNotEmpty) 'authors_plain': authorsPlain,
        if (authorList.isNotEmpty) 'author_list': authorList,
        'translator': translator,
        'url': url,
        'key': key,
        'cover': cover,
        'category': category,
        'is_premium': isPremium,
        'price': price,
        'is_reader_enabled': isReaderEnabled,
        if (isUpcoming) 'is_upcoming': true,
        if (preorderPrice > 0) 'preorder_price': preorderPrice,
        if (releaseIso.isNotEmpty) 'release_iso': releaseIso,
        if (formattedRelease.isNotEmpty) 'formatted_release': formattedRelease,
        if (landing) 'landing': true,
        if (customLandingUrl.isNotEmpty) 'custom_landing_url': customLandingUrl,
        if (hasLandingBlocks) 'has_landing_blocks': true,
        if (homeTitle.isNotEmpty) 'home_title': homeTitle,
        if (teaser.isNotEmpty) 'teaser': teaser,
        if (paypal) 'paypal': true,
        if (paypalPrice != null) 'paypal_price': paypalPrice,
        if (readingTime.isNotEmpty) 'reading_time': readingTime,
      };
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
