import '../config/app_config.dart';
import 'landing_model.dart';
import 'work_detail.dart';
import 'work_summary.dart';

class PreorderCountdownParts {
  const PreorderCountdownParts({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
    required this.expired,
  });

  final int days;
  final int hours;
  final int minutes;
  final int seconds;
  final bool expired;
}

PreorderCountdownParts computePreorderCountdown(
  String releaseIso,
  DateTime now,
) {
  final target = DateTime.tryParse(releaseIso.trim());
  if (target == null) {
    return const PreorderCountdownParts(
      days: 0,
      hours: 0,
      minutes: 0,
      seconds: 0,
      expired: false,
    );
  }
  final diff = target.difference(now);
  if (diff.isNegative || diff.inSeconds <= 0) {
    return const PreorderCountdownParts(
      days: 0,
      hours: 0,
      minutes: 0,
      seconds: 0,
      expired: true,
    );
  }
  final totalSeconds = diff.inSeconds;
  final days = totalSeconds ~/ 86400;
  final hours = (totalSeconds % 86400) ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  return PreorderCountdownParts(
    days: days,
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    expired: false,
  );
}

class PreorderItem {
  const PreorderItem({
    required this.bookId,
    required this.slug,
    required this.title,
    required this.homeTitle,
    required this.author,
    required this.translator,
    required this.category,
    required this.categoryTitle,
    required this.url,
    required this.key,
    required this.cover,
    required this.originalCover,
    required this.releaseIso,
    required this.formattedRelease,
    required this.teaser,
    required this.hook,
    required this.summary,
    required this.price,
    required this.preorderPrice,
    required this.activePrice,
    required this.paypal,
    required this.paypalPrice,
    required this.priceEur,
    required this.landing,
    required this.excerpts,
    required this.quotes,
    required this.timeline,
    required this.accolades,
    required this.why,
    required this.faq,
    required this.theme,
    this.customLandingUrl = '',
    this.landingBlocks = const <AsbLandingBlock>[],
  });

  final String bookId;
  final String slug;
  final String title;
  final String homeTitle;
  final String author;
  final String translator;
  final String category;
  final String categoryTitle;
  final String url;
  final String key;
  final String cover;
  final String originalCover;
  final String releaseIso;
  final String formattedRelease;
  final String teaser;
  final String hook;
  final String summary;
  final int price;
  final int preorderPrice;
  final int activePrice;
  final bool paypal;
  final double? paypalPrice;
  final double? priceEur;
  final bool landing;
  final List<WorkExcerpt> excerpts;
  final List<Map<String, String>> quotes;
  final List<Map<String, String>> timeline;
  final List<String> accolades;
  final List<Map<String, String>> why;
  final List<Map<String, String>> faq;
  final Map<String, String> theme;
  final String customLandingUrl;
  final List<AsbLandingBlock> landingBlocks;

  String get displayTitle => homeTitle.isNotEmpty ? homeTitle : title;
  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);
  String get fullOriginalCoverUrl => AppConfig.resolveSiteUrl(originalCover);
  int get effectivePreorderPrice =>
      preorderPrice > 0 ? preorderPrice : (activePrice > 0 ? activePrice : price);

  bool isStillUpcoming([DateTime? now]) {
    if (releaseIso.trim().isEmpty) return true;
    final target = DateTime.tryParse(releaseIso.trim());
    if (target == null) return true;
    return (now ?? DateTime.now()).isBefore(target);
  }

  WorkSummary toWorkSummary() => WorkSummary(
        bookId: bookId,
        slug: slug,
        title: title,
        author: author,
        translator: translator,
        url: url,
        key: key,
        cover: cover,
        category: category,
        isPremium: true,
        price: effectivePreorderPrice,
        isReaderEnabled: false,
        isUpcoming: true,
        preorderPrice: preorderPrice,
        releaseIso: releaseIso,
        formattedRelease: formattedRelease,
        landing: landing,
        customLandingUrl: customLandingUrl,
        hasLandingBlocks: landingBlocks.isNotEmpty,
        homeTitle: homeTitle,
        teaser: teaser,
        paypal: paypal,
        paypalPrice: paypalPrice,
      );

  factory PreorderItem.fromWorkSummary(WorkSummary work) => PreorderItem(
        bookId: work.bookId,
        slug: work.slug,
        title: work.title,
        homeTitle: work.homeTitle.isNotEmpty ? work.homeTitle : work.title,
        author: work.author,
        translator: work.translator,
        category: work.category,
        categoryTitle: work.category,
        url: work.url,
        key: work.key,
        cover: work.cover,
        originalCover: '',
        releaseIso: work.releaseIso,
        formattedRelease: work.formattedRelease,
        teaser: work.teaser,
        hook: '',
        summary: '',
        price: work.price,
        preorderPrice: work.preorderPrice,
        activePrice:
            work.preorderPrice > 0 ? work.preorderPrice : work.price,
        paypal: work.paypal,
        paypalPrice: work.paypalPrice,
        priceEur: work.paypalPrice,
        landing: work.landing,
        excerpts: const [],
        quotes: const [],
        timeline: const [],
        accolades: const [],
        why: const [],
        faq: const [],
        theme: const {},
        customLandingUrl: work.customLandingUrl,
        landingBlocks: const <AsbLandingBlock>[],
      );

  factory PreorderItem.fromJson(Map<String, dynamic> json) {
    final excerptsList = <WorkExcerpt>[];
    final rawExcerpts = json['excerpts'];
    if (rawExcerpts is List) {
      for (final e in rawExcerpts) {
        if (e is Map<String, dynamic>) {
          final text = (e['text'] ?? '').toString().trim();
          if (text.isNotEmpty) {
            excerptsList.add(
              WorkExcerpt(text: text, source: (e['source'] ?? '').toString()),
            );
          }
        }
      }
    }

    List<Map<String, String>> mapList(Object? raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k, (v ?? '').toString())))
          .toList(growable: false);
    }

    final accoladesList = <String>[];
    if (json['accolades'] is List) {
      for (final a in json['accolades'] as List) {
        if (a is Map<String, dynamic> && (a['label'] ?? '').toString().isNotEmpty) {
          accoladesList.add(a['label'].toString());
        } else if (a is String && a.trim().isNotEmpty) {
          accoladesList.add(a.trim());
        }
      }
    }

    final themeMap = <String, String>{};
    if (json['theme'] is Map) {
      (json['theme'] as Map).forEach((k, v) {
        final s = (v ?? '').toString().trim();
        if (s.isNotEmpty) themeMap[k.toString()] = s;
      });
    }

    int asInt(Object? v) {
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    double? asDouble(Object? v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v);
      return null;
    }

    return PreorderItem(
      bookId: (json['book_id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      homeTitle: (json['home_title'] ?? json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      translator: (json['translator'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      categoryTitle: (json['category_title'] ?? json['category'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      key: (json['key'] ?? json['url'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      originalCover: (json['original_cover'] ?? '').toString(),
      releaseIso: (json['release_iso'] ?? '').toString(),
      formattedRelease: (json['formatted_release'] ?? '').toString(),
      teaser: (json['teaser'] ?? '').toString(),
      hook: (json['hook'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      price: asInt(json['price']),
      preorderPrice: asInt(json['preorder_price']),
      activePrice: asInt(json['active_price']),
      paypal: json['paypal'] == true,
      paypalPrice: asDouble(json['paypal_price']),
      priceEur: asDouble(json['price_eur']),
      landing: json['landing'] == true,
      excerpts: excerptsList,
      quotes: mapList(json['quotes']),
      timeline: mapList(json['timeline']),
      accolades: accoladesList,
      why: mapList(json['why']),
      faq: mapList(json['faq']),
      theme: themeMap,
      customLandingUrl: (json['custom_landing_url'] ?? '').toString().trim(),
      landingBlocks: AsbLandingBlock.parseList(json['landing_blocks']),
    );
  }

  Map<String, dynamic> toJson() => {
        'book_id': bookId,
        'slug': slug,
        'title': title,
        'home_title': homeTitle,
        'author': author,
        'translator': translator,
        'category': category,
        'category_title': categoryTitle,
        'url': url,
        'key': key,
        'cover': cover,
        'original_cover': originalCover,
        'release_iso': releaseIso,
        'formatted_release': formattedRelease,
        'teaser': teaser,
        'hook': hook,
        'summary': summary,
        'price': price,
        'preorder_price': preorderPrice,
        'active_price': activePrice,
        'paypal': paypal,
        if (paypalPrice != null) 'paypal_price': paypalPrice,
        if (priceEur != null) 'price_eur': priceEur,
        'landing': landing,
        'excerpts': [
          for (final e in excerpts) {'text': e.text, 'source': e.source},
        ],
        'quotes': quotes,
        'timeline': timeline,
        'accolades': [for (final a in accolades) {'label': a}],
        'why': why,
        'faq': faq,
        'theme': theme,
        if (customLandingUrl.isNotEmpty) 'custom_landing_url': customLandingUrl,
        if (landingBlocks.isNotEmpty)
          'landing_blocks': [for (final b in landingBlocks) b.toJson()],
      };
}

class PreorderData {
  const PreorderData({
    this.landingPost,
    this.upcomingPosts = const [],
  });

  static const PreorderData empty = PreorderData();

  final PreorderItem? landingPost;
  final List<PreorderItem> upcomingPosts;

  PreorderItem? activeLanding([DateTime? now]) {
    final t = now ?? DateTime.now();
    if (landingPost != null && landingPost!.isStillUpcoming(t)) {
      return landingPost;
    }
    for (final p in upcomingPosts) {
      if (p.landing && p.isStillUpcoming(t)) return p;
    }
    return null;
  }

  List<PreorderItem> activeUpcoming([DateTime? now]) {
    final t = now ?? DateTime.now();
    return upcomingPosts
        .where((p) => p.isStillUpcoming(t))
        .toList(growable: false);
  }

  PreorderItem? bySlug(String slug) {
    if (landingPost != null && landingPost!.slug == slug) return landingPost;
    for (final p in upcomingPosts) {
      if (p.slug == slug) return p;
    }
    return null;
  }

  factory PreorderData.fromJson(Map<String, dynamic> json) {
    final rawLanding = json['landing_post'];
    final landing = rawLanding is Map<String, dynamic>
        ? PreorderItem.fromJson(rawLanding)
        : null;
    final rawUpcoming = json['upcoming_posts'];
    final upcoming = rawUpcoming is List
        ? rawUpcoming
            .whereType<Map<String, dynamic>>()
            .map(PreorderItem.fromJson)
            .toList(growable: false)
        : const <PreorderItem>[];
    return PreorderData(landingPost: landing, upcomingPosts: upcoming);
  }

  Map<String, dynamic> toJson() => {
        'landing_post': landingPost?.toJson(),
        'upcoming_posts': [for (final u in upcomingPosts) u.toJson()],
      };
}
