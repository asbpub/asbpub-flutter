import '../config/app_config.dart';
import '../utils/persian_utils.dart';
import 'landing_model.dart';
import 'work_summary.dart';

class WorkExcerpt {
  const WorkExcerpt({required this.text, this.source = ''});

  final String text;
  final String source;
}

class LockedHeading {
  const LockedHeading({required this.level, required this.text});

  final String level;
  final String text;

  factory LockedHeading.fromJson(Map<String, dynamic> json) {
    return LockedHeading(
      level: (json['level'] ?? 'h2').toString(),
      text: (json['text'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'level': level, 'text': text};
}

/// Full work payload matching `data/works/<slug>.json`.
///
/// For premium works, `contentHtml` is always empty in the public JSON and
/// full chunks are fetched authenticated via `/api/content/chunk`.
class WorkDetail {
  const WorkDetail({
    required this.bookId,
    required this.slug,
    required this.title,
    required this.homeTitle,
    required this.titleNote,
    required this.author,
    required this.authorList,
    required this.authorsPlain,
    required this.authorSlug,
    required this.translator,
    required this.translatorSlug,
    required this.editor,
    required this.editorSlug,
    required this.designer,
    required this.designerSlug,
    required this.proofreader,
    required this.category,
    required this.categoryTitle,
    required this.section,
    required this.issue,
    required this.language,
    required this.date,
    required this.dateIso,
    required this.formattedDate,
    required this.readingTime,
    this.readingTimeText = '',
    required this.cover,
    this.coverCaption = '',
    required this.image,
    required this.url,
    required this.key,
    required this.canonicalUrl,
    required this.summary,
    required this.summaryEn,
    required this.hook,
    required this.teaser,
    required this.tags,
    required this.tagsFa,
    required this.tagsEn,
    required this.excerpts,
    required this.quotes,
    this.excerptItems = const [],
    required this.creatorNote,
    required this.series,
    required this.seriesSlug,
    required this.seriesOrder,
    required this.seriesUrl,
    required this.isPremium,
    required this.isUpcoming,
    required this.releaseIso,
    required this.formattedRelease,
    required this.price,
    required this.preorderPrice,
    required this.activePrice,
    required this.specialPrice,
    required this.salePrice,
    required this.isOnSale,
    required this.salePercent,
    required this.formattedSaleUntil,
    required this.paypal,
    required this.paypalPrice,
    required this.priceEur,
    required this.specialPaypalPrice,
    required this.creatorShare,
    required this.isReaderEnabled,
    required this.hasSoftPaywall,
    required this.landing,
    this.customLandingUrl = '',
    this.landingBlocks = const <AsbLandingBlock>[],
    this.themeMap = const <String, String>{},
    required this.theme,
    required this.introHtml,
    required this.excerptHtml,
    required this.teaserHtml,
    required this.contentHtml,
    required this.lockedHeadings,
  });

  final String bookId;
  final String slug;
  final String title;
  final String homeTitle;
  final String titleNote;
  final String author;
  final List<String> authorList;
  final String authorsPlain;
  final String authorSlug;
  final String translator;
  final String translatorSlug;
  final String editor;
  final String editorSlug;
  final String designer;
  final String designerSlug;
  final String proofreader;
  final String category;
  final String categoryTitle;
  final String section;
  final String issue;
  final String language;
  final String date;
  final String dateIso;
  final String formattedDate;
  final int readingTime;
  final String readingTimeText;
  final String cover;
  final String coverCaption;
  final String image;
  final String url;
  final String key;
  final String canonicalUrl;
  final String summary;
  final String summaryEn;
  final String hook;
  final String teaser;
  final List<String> tags;
  final List<String> tagsFa;
  final List<String> tagsEn;
  final List<String> excerpts;
  final List<String> quotes;
  final List<WorkExcerpt> excerptItems;
  final String creatorNote;
  final String series;
  final String seriesSlug;
  final int? seriesOrder;
  final String seriesUrl;
  final bool isPremium;
  final bool isUpcoming;
  final String releaseIso;
  final String formattedRelease;
  final int price;
  final int preorderPrice;
  final int activePrice;
  final int specialPrice;
  final int salePrice;
  final bool isOnSale;
  final int salePercent;
  final String formattedSaleUntil;
  final bool paypal;
  final double? paypalPrice;
  final double? priceEur;
  final double? specialPaypalPrice;
  final int? creatorShare;
  final bool isReaderEnabled;
  final bool hasSoftPaywall;
  final bool landing;
  final String customLandingUrl;
  final List<AsbLandingBlock> landingBlocks;
  final Map<String, String> themeMap;
  final String theme;
  final String introHtml;
  final String excerptHtml;
  final String teaserHtml;
  final String contentHtml;
  final List<LockedHeading> lockedHeadings;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  String get formattedReadingTime {
    if (readingTimeText.isNotEmpty) return readingTimeText;
    if (readingTime > 0) {
      return '${PersianUtils.toPersianDigits(readingTime)} دقیقه';
    }
    return '';
  }

  factory WorkDetail.fromJson(Map<String, dynamic> json) {
    final parsedExcerpts = _parseExcerptItems(json['excerpts']);
    final parsedQuotes = _parseExcerptItems(json['quotes']);
    final rawRt = json['reading_time'];
    var rtText = '';
    if (rawRt is String) {
      rtText = rawRt
          .replaceFirst(RegExp(r'^زمان مطالعه\s*[:：]?\s*'), '')
          .trim();
    }
    final rtInt = rawRt is String
        ? (int.tryParse(PersianUtils.toLatinDigits(rtText).trim()) ?? 0)
        : _int(rawRt);
    return WorkDetail(
      bookId: _str(json['book_id']),
      slug: _str(json['slug']),
      title: _str(json['title']),
      homeTitle: _str(json['home_title']),
      titleNote: _str(json['title_note']),
      author: _str(json['author']),
      authorList: _strList(json['author_list']),
      authorsPlain: _str(json['authors_plain']),
      authorSlug: _str(json['author_slug']),
      translator: _str(json['translator']),
      translatorSlug: _str(json['translator_slug']),
      editor: _str(json['editor']),
      editorSlug: _str(json['editor_slug']),
      designer: _str(json['designer']),
      designerSlug: _str(json['designer_slug']),
      proofreader: _str(json['proofreader']),
      category: _str(json['category']),
      categoryTitle: _str(json['category_title']),
      section: _str(json['section']),
      issue: _str(json['issue']),
      language: _str(json['language']),
      date: _str(json['date']),
      dateIso: _str(json['date_iso']),
      formattedDate: _str(json['formatted_date']),
      readingTime: rtInt,
      readingTimeText: rtText,
      cover: _str(json['cover']),
      coverCaption: _str(json['cover_caption']),
      image: _str(json['image']),
      url: _str(json['url']),
      key: _str(json['key']),
      canonicalUrl: _str(json['canonical_url']),
      summary: _str(json['summary']),
      summaryEn: _str(json['summary_en']),
      hook: _str(json['hook']),
      teaser: _str(json['teaser']),
      tags: _strList(json['tags']),
      tagsFa: _strList(json['tags_fa']),
      tagsEn: _strList(json['tags_en']),
      excerpts: parsedExcerpts.map((e) => e.text).toList(growable: false),
      quotes: parsedQuotes.map((e) => e.text).toList(growable: false),
      excerptItems: parsedExcerpts.isNotEmpty ? parsedExcerpts : parsedQuotes,
      creatorNote: _str(json['creator_note']),
      series: _str(json['series']),
      seriesSlug: _str(json['series_slug']),
      seriesOrder: _nullableInt(json['series_order']),
      seriesUrl: _str(json['series_url']),
      isPremium: json['is_premium'] == true,
      isUpcoming: json['is_upcoming'] == true,
      releaseIso: _str(json['release_iso']),
      formattedRelease: _str(json['formatted_release']),
      price: _int(json['price']),
      preorderPrice: _int(json['preorder_price']),
      activePrice: _int(json['active_price']),
      specialPrice: _int(json['special_price']),
      salePrice: _int(json['sale_price']),
      isOnSale: json['is_on_sale'] == true,
      salePercent: _int(json['sale_percent']),
      formattedSaleUntil: _str(json['formatted_sale_until']),
      paypal: json['paypal'] == true,
      paypalPrice: _nullableDouble(json['paypal_price']),
      priceEur: _nullableDouble(json['price_eur']),
      specialPaypalPrice: _nullableDouble(json['special_paypal_price']),
      creatorShare: _nullableInt(json['creator_share']),
      isReaderEnabled: json['is_reader_enabled'] == true,
      hasSoftPaywall: json['has_soft_paywall'] == true,
      landing: json['landing'] == true,
      customLandingUrl: _str(json['custom_landing_url']).trim(),
      landingBlocks: AsbLandingBlock.parseList(json['landing_blocks']),
      themeMap: _strMap(json['theme_map']),
      theme: _str(json['theme']),
      introHtml: _str(json['intro_html']),
      excerptHtml: _str(json['excerpt_html']),
      teaserHtml: _str(json['teaser_html']),
      contentHtml: _str(json['content_html']),
      lockedHeadings: (json['locked_headings'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LockedHeading.fromJson)
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'slug': slug,
        'title': title,
        'home_title': homeTitle,
        'title_note': titleNote,
        'author': author,
        'author_list': authorList,
        'authors_plain': authorsPlain,
        'author_slug': authorSlug,
        'translator': translator,
        'translator_slug': translatorSlug,
        'editor': editor,
        'editor_slug': editorSlug,
        'designer': designer,
        'designer_slug': designerSlug,
        'proofreader': proofreader,
        'category': category,
        'category_title': categoryTitle,
        'section': section,
        'issue': issue,
        'language': language,
        'date': date,
        'date_iso': dateIso,
        'formatted_date': formattedDate,
        'reading_time': readingTime,
        'cover': cover,
        'cover_caption': coverCaption,
        'image': image,
        'url': url,
        'key': key,
        'canonical_url': canonicalUrl,
        'summary': summary,
        'summary_en': summaryEn,
        'hook': hook,
        'teaser': teaser,
        'tags': tags,
        'tags_fa': tagsFa,
        'tags_en': tagsEn,
        'excerpts': [
          for (final e in excerptItems) {'text': e.text, 'source': e.source},
        ],
        'creator_note': creatorNote,
        'series': series,
        'series_slug': seriesSlug,
        'series_order': seriesOrder,
        'series_url': seriesUrl,
        'is_premium': isPremium,
        'is_upcoming': isUpcoming,
        'release_iso': releaseIso,
        'formatted_release': formattedRelease,
        'price': price,
        'preorder_price': preorderPrice,
        'active_price': activePrice,
        'special_price': specialPrice,
        'sale_price': salePrice,
        'is_on_sale': isOnSale,
        'sale_percent': salePercent,
        'formatted_sale_until': formattedSaleUntil,
        'paypal': paypal,
        'paypal_price': paypalPrice,
        'price_eur': priceEur,
        'special_paypal_price': specialPaypalPrice,
        'creator_share': creatorShare,
        'is_reader_enabled': isReaderEnabled,
        'has_soft_paywall': hasSoftPaywall,
        'landing': landing,
        if (customLandingUrl.isNotEmpty) 'custom_landing_url': customLandingUrl,
        if (landingBlocks.isNotEmpty)
          'landing_blocks': [for (final b in landingBlocks) b.toJson()],
        if (themeMap.isNotEmpty) 'theme_map': themeMap,
        'theme': theme,
        'intro_html': introHtml,
        'excerpt_html': excerptHtml,
        'teaser_html': teaserHtml,
        'content_html': contentHtml,
        'locked_headings': [for (final h in lockedHeadings) h.toJson()],
      };

  /// Synthesizes an offline-capable [WorkDetail] from a cached [WorkSummary].
  factory WorkDetail.fromSummaryFallback(
    WorkSummary summary, {
    String contentHtml = '',
  }) =>
      WorkDetail(
        bookId: summary.bookId,
        slug: summary.slug,
        title: summary.title,
        homeTitle: summary.title,
        titleNote: '',
        author: summary.author,
        authorList: summary.author.isNotEmpty ? [summary.author] : const [],
        authorsPlain: summary.author,
        authorSlug: '',
        translator: summary.translator,
        translatorSlug: '',
        editor: '',
        editorSlug: '',
        designer: '',
        designerSlug: '',
        proofreader: '',
        category: summary.category,
        categoryTitle: PersianUtils.categoryLabel(summary.category),
        section: '',
        issue: '',
        language: 'fa',
        date: '',
        dateIso: '',
        formattedDate: '',
        readingTime: 0,
        cover: summary.cover,
        image: summary.cover,
        url: summary.url,
        key: summary.key,
        canonicalUrl: AppConfig.resolveSiteUrl(summary.url),
        summary: '',
        summaryEn: '',
        hook: '',
        teaser: '',
        tags: const [],
        tagsFa: const [],
        tagsEn: const [],
        excerpts: const [],
        quotes: const [],
        creatorNote: '',
        series: '',
        seriesSlug: '',
        seriesOrder: null,
        seriesUrl: '',
        isPremium: summary.isPremium,
        isUpcoming: summary.isUpcoming,
        releaseIso: summary.releaseIso,
        formattedRelease: summary.formattedRelease,
        price: summary.price,
        preorderPrice: 0,
        activePrice: summary.price,
        specialPrice: 0,
        salePrice: 0,
        isOnSale: false,
        salePercent: 0,
        formattedSaleUntil: '',
        paypal: false,
        paypalPrice: null,
        priceEur: null,
        specialPaypalPrice: null,
        creatorShare: null,
        isReaderEnabled: summary.isReaderEnabled,
        hasSoftPaywall: false,
        landing: summary.landing,
        customLandingUrl: summary.customLandingUrl,
        landingBlocks: const <AsbLandingBlock>[],
        themeMap: const <String, String>{},
        theme: '',
        introHtml: '',
        excerptHtml: '',
        teaserHtml: '',
        contentHtml: contentHtml,
        lockedHeadings: const [],
      );
}

String _str(Object? v) => v == null ? '' : v.toString();

List<String> _strList(Object? v) {
  if (v is List) {
    return v.map((e) => e.toString()).toList(growable: false);
  }
  return const [];
}

Map<String, String> _strMap(Object? v) {
  if (v is! Map) return const <String, String>{};
  final out = <String, String>{};
  v.forEach((k, val) {
    final s = (val ?? '').toString().trim();
    if (s.isNotEmpty) out[k.toString()] = s;
  });
  return out;
}

final _attrBlockRe = RegExp(r'\{:\s*[^}]*\}');
final _footnoteMarkerRe = RegExp(r'\[\^[^\]]+\]');
final _htmlTagRe = RegExp(r'<[^>]+>');

/// Normalizes excerpt/quote entries that may arrive as plain strings or maps
/// (`{'text': ..., 'html': ..., 'quote': ..., 'source': ...}`) in works JSON.
List<WorkExcerpt> _parseExcerptItems(Object? v) {
  if (v is! List) return const [];
  final out = <WorkExcerpt>[];
  for (final item in v) {
    var raw = '';
    var source = '';
    if (item is String) {
      raw = item;
    } else if (item is Map) {
      final candidate = item['text'] ??
          item['quote'] ??
          item['body'] ??
          item['content'] ??
          item['html'];
      if (candidate != null) {
        raw = candidate.toString();
      }
      final rawSource = item['source'] ?? item['attribution'];
      if (rawSource != null) {
        source = rawSource.toString().trim();
      }
    }
    var cleaned = raw
        .replaceAll(_htmlTagRe, ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&zwnj;', '\u200C')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&amp;', '&')
        .replaceAll(_attrBlockRe, '')
        .replaceAll(_footnoteMarkerRe, '');
    final lines = cleaned
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    cleaned = lines.join('\n').trim();
    if (cleaned.isNotEmpty) {
      out.add(WorkExcerpt(text: cleaned, source: source));
    }
  }
  return out;
}

int _int(Object? v) => _nullableInt(v) ?? 0;

int? _nullableInt(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v);
  return null;
}

double? _nullableDouble(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}
