import '../../core/utils/persian_utils.dart';

/// Represents a literary work or magazine article from books.json + search.json + catalog_rich.json.
class WorkItem {
  const WorkItem({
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
    this.tags = const [],
    this.summary = '',
    this.section = '',
    this.authorsPlain = '',
    this.date = '',
    this.salePercent = 0,
    this.isUpcoming = false,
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
  final List<String> tags;
  final String summary;
  final String section;
  final String authorsPlain;
  final String date;
  final int salePercent;
  final bool isUpcoming;

  String get categoryTitle => PersianUtils.categoryTitleFor(category);
  String get categoryGroup => PersianUtils.categoryGroupFor(category);
  bool get isMagazine => categoryGroup == 'magazine';
  String get coverUrl => PersianUtils.resolveMediaUrl(cover);
  String get webUrl => PersianUtils.resolveMediaUrl(url);

  /// Preferred author string (preserves multi-author formatting like «محسن حامد، تامس مالِن»).
  String get displayAuthor =>
      authorsPlain.trim().isNotEmpty ? authorsPlain.trim() : author;

  /// Magazine kicker (e.g. «مقاله», «گفت‌وگو», «کارگاه») or category title.
  String get displayKicker =>
      section.trim().isNotEmpty ? section.trim() : categoryTitle;

  String get byline =>
      PersianUtils.formatByline(author: displayAuthor, translator: translator);

  WorkItem copyWith({
    List<String>? tags,
    String? summary,
    String? section,
    String? authorsPlain,
    String? date,
    int? salePercent,
    bool? isUpcoming,
  }) {
    return WorkItem(
      bookId: bookId,
      slug: slug,
      title: title,
      author: author,
      translator: translator,
      url: url,
      key: key,
      cover: cover,
      category: category,
      isPremium: isPremium,
      price: price,
      isReaderEnabled: isReaderEnabled,
      tags: tags ?? this.tags,
      summary: summary ?? this.summary,
      section: section ?? this.section,
      authorsPlain: authorsPlain ?? this.authorsPlain,
      date: date ?? this.date,
      salePercent: salePercent ?? this.salePercent,
      isUpcoming: isUpcoming ?? this.isUpcoming,
    );
  }

  factory WorkItem.fromBookJson(Map<String, dynamic> json) {
    final rawPrice = json['price'];
    final parsedPrice = rawPrice is num
        ? rawPrice.toInt()
        : int.tryParse(rawPrice?.toString() ?? '') ?? 0;

    return WorkItem(
      bookId: (json['book_id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      translator: (json['translator'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      key: (json['key'] ?? json['url'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: parsedPrice,
      isReaderEnabled: json['is_reader_enabled'] == true,
      summary: (json['summary'] ?? '').toString(),
      section: (json['section'] ?? '').toString(),
      authorsPlain: (json['authors_plain'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
    );
  }
}

/// Entry returned by /api/top (topViews / topLikes), enriched via books.json.
class RankedWork {
  const RankedWork({
    required this.title,
    required this.author,
    required this.url,
    required this.cover,
    this.work,
  });

  final String title;
  final String author;
  final String url;
  final String cover;
  final WorkItem? work;

  String get coverUrl => PersianUtils.resolveMediaUrl(cover);
}

/// Creator entry from data/authors.json.
class CreatorItem {
  const CreatorItem({
    required this.name,
    required this.slug,
    required this.image,
  });

  final String name;
  final String slug;
  final String image;

  String get imageUrl => PersianUtils.resolveMediaUrl(image);

  factory CreatorItem.fromJson(Map<String, dynamic> json) {
    return CreatorItem(
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      image: (json['image'] ?? '').toString(),
    );
  }
}

/// Live per-work view and like stats from /api/view and /api/like.
class WorkStats {
  const WorkStats({
    required this.views,
    required this.likes,
    required this.hasLiked,
  });

  final int views;
  final int likes;
  final bool hasLiked;
}

/// Aggregated publisher numbers displayed in the manifesto band.
class SiteStats {
  const SiteStats({
    required this.worksCount,
    required this.creatorsCount,
    required this.magazineCount,
    required this.supportersCount,
  });

  final int worksCount;
  final int creatorsCount;
  final int magazineCount;
  final int supportersCount;
}

/// A horizontal category shelf rendered on the Home screen.
class HomeShelfData {
  const HomeShelfData({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.works,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<WorkItem> works;
}

enum WorkAccessFilter { all, free, paid }

enum WorkSortOrder { newest, titleAsc, priceAsc }
