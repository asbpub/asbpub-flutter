import '../config/app_config.dart';

class CreatorWorkRef {
  const CreatorWorkRef({
    required this.slug,
    required this.title,
    required this.url,
    required this.cover,
    required this.category,
    required this.isPremium,
    required this.price,
  });

  final String slug;
  final String title;
  final String url;
  final String cover;
  final String category;
  final bool isPremium;
  final int price;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'title': title,
        'url': url,
        'cover': cover,
        'category': category,
        'is_premium': isPremium,
        'price': price,
      };

  factory CreatorWorkRef.fromJson(Map<String, dynamic> json) {
    return CreatorWorkRef(
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: json['price'] is num ? (json['price'] as num).round() : 0,
    );
  }
}

class CreatorModel {
  const CreatorModel({
    required this.name,
    required this.slug,
    required this.image,
    required this.roles,
    required this.socials,
    required this.bioHtml,
    required this.authoredWorks,
    required this.translatedWorks,
    required this.editedWorks,
    required this.designedWorks,
  });

  final String name;
  final String slug;
  final String image;
  final List<String> roles;
  final Map<String, String> socials;
  final String bioHtml;
  final List<CreatorWorkRef> authoredWorks;
  final List<CreatorWorkRef> translatedWorks;
  final List<CreatorWorkRef> editedWorks;
  final List<CreatorWorkRef> designedWorks;

  String get fullImageUrl => AppConfig.resolveSiteUrl(image);

  int get totalWorksCount =>
      authoredWorks.length +
      translatedWorks.length +
      editedWorks.length +
      designedWorks.length;

  Map<String, dynamic> toJson() => {
        'name': name,
        'slug': slug,
        'image': image,
        'roles': roles,
        'socials': socials,
        'bio_html': bioHtml,
        'authored_works': [for (final w in authoredWorks) w.toJson()],
        'translated_works': [for (final w in translatedWorks) w.toJson()],
        'edited_works': [for (final w in editedWorks) w.toJson()],
        'designed_works': [for (final w in designedWorks) w.toJson()],
      };

  factory CreatorModel.fromJson(Map<String, dynamic> json) {
    final rawSocials = json['socials'] as Map<String, dynamic>? ?? const {};
    return CreatorModel(
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      image: (json['image'] ?? '').toString(),
      roles: (json['roles'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      socials: {
        for (final entry in rawSocials.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            entry.key: entry.value.toString(),
      },
      bioHtml: (json['bio_html'] ?? '').toString(),
      authoredWorks: _parseRefs(json['authored_works']),
      translatedWorks: _parseRefs(json['translated_works']),
      editedWorks: _parseRefs(json['edited_works']),
      designedWorks: _parseRefs(json['designed_works']),
    );
  }

  static List<CreatorWorkRef> _parseRefs(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<String, dynamic>>()
        .map(CreatorWorkRef.fromJson)
        .toList(growable: false);
  }
}
