import 'dart:convert';

import '../config/app_config.dart';

/// Trusted host & URL policy for bespoke HTML landing pages embedded inside
/// the native app WebView (`?embed=app`).
abstract final class AsbLandingUrlPolicy {
  static const Set<String> allowedHosts = <String>{
    'www.asbpub.org',
    'asbpub.org',
    'www.asbpub.ir',
    'asbpub.ir',
  };

  /// Returns a safe `https://` URI pointing at an Asb Publishing host, or
  /// `null` if the input is empty, malformed, relative-protocol (`//`),
  /// non-HTTPS, or outside [allowedHosts].
  static Uri? resolveTrustedLandingUri(
    String raw, {
    bool embed = true,
    bool? isDark,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('//')) return null;

    Uri? uri;
    if (trimmed.startsWith('/')) {
      final base = Uri.tryParse(AppConfig.siteBaseUrl);
      if (base == null || base.host.isEmpty) return null;
      uri = base.resolve(trimmed);
    } else {
      uri = Uri.tryParse(trimmed);
    }
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (!allowedHosts.contains(uri.host.toLowerCase())) return null;

    if (!embed && isDark == null) return uri;

    final qp = Map<String, String>.from(uri.queryParameters);
    if (embed) {
      qp['embed'] = 'app';
    }
    if (isDark != null) {
      qp['theme'] = isDark ? 'dark' : 'light';
    }
    return uri.replace(queryParameters: qp);
  }

  static bool isTrustedUrl(String raw) =>
      resolveTrustedLandingUri(raw, embed: false) != null;
}

/// Action forwarded from either a server-driven JSON CTA block or an embedded
/// bespoke HTML landing page (`window.AsbAppBridge.postAction`).
class AsbLandingAction {
  const AsbLandingAction({
    required this.action,
    this.slug = '',
    this.url = '',
  });

  final String action;
  final String slug;
  final String url;

  static AsbLandingAction? tryParse(Object? raw) {
    Map<String, dynamic>? map;
    if (raw is Map) {
      map = raw.map((k, v) => MapEntry(k.toString(), v));
    } else if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          map = decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {
        return null;
      }
    }
    if (map == null) return null;
    final act = (map['action'] ?? '').toString().trim().toLowerCase();
    if (act.isEmpty) return null;
    return AsbLandingAction(
      action: act,
      slug: (map['slug'] ?? '').toString().trim(),
      url: (map['url'] ?? '').toString().trim(),
    );
  }
}

/// Server-driven landing page block emitted in `works/<slug>.json`,
/// `preorder.json`, or `series.json` (`landing_blocks`).
///
/// Unknown block `type` values are safely preserved on the model and skipped
/// during rendering so newer website blocks never break older app builds.
class AsbLandingBlock {
  const AsbLandingBlock({
    required this.type,
    this.title = '',
    this.subtitle = '',
    this.eyebrow = '',
    this.body = '',
    this.text = '',
    this.source = '',
    this.label = '',
    this.action = '',
    this.slug = '',
    this.url = '',
    this.cover = '',
    this.src = '',
    this.caption = '',
    this.accent = '',
    this.note = '',
    this.releaseIso = '',
    this.slugs = const <String>[],
    this.items = const <Map<String, String>>[],
  });

  final String type;
  final String title;
  final String subtitle;
  final String eyebrow;
  final String body;
  final String text;
  final String source;
  final String label;
  final String action;
  final String slug;
  final String url;
  final String cover;
  final String src;
  final String caption;
  final String accent;
  final String note;
  final String releaseIso;
  final List<String> slugs;
  final List<Map<String, String>> items;

  static List<AsbLandingBlock> parseList(Object? raw) {
    if (raw is! List) return const <AsbLandingBlock>[];
    final out = <AsbLandingBlock>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final map = entry.map((k, v) => MapEntry(k.toString(), v));
      final type = (map['type'] ?? '').toString().trim().toLowerCase();
      if (type.isEmpty) continue;
      out.add(AsbLandingBlock.fromJson(map));
    }
    return out;
  }

  factory AsbLandingBlock.fromJson(Map<String, dynamic> json) {
    final slugs = <String>[];
    final rawSlugs = json['slugs'];
    if (rawSlugs is List) {
      for (final s in rawSlugs) {
        final v = s?.toString().trim() ?? '';
        if (v.isNotEmpty) slugs.add(v);
      }
    }

    final items = <Map<String, String>>[];
    final rawItems = json['items'];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          final m = <String, String>{};
          entry.forEach((k, v) {
            if (v != null) m[k.toString()] = v.toString().trim();
          });
          if (m.isNotEmpty) items.add(m);
        } else if (entry is String && entry.trim().isNotEmpty) {
          items.add(<String, String>{'text': entry.trim()});
        }
      }
    }

    String str(String key) => (json[key] ?? '').toString().trim();

    return AsbLandingBlock(
      type: str('type').toLowerCase(),
      title: str('title'),
      subtitle: str('subtitle'),
      eyebrow: str('eyebrow'),
      body: str('body'),
      text: str('text'),
      source: str('source'),
      label: str('label'),
      action: str('action').toLowerCase(),
      slug: str('slug'),
      url: str('url'),
      cover: str('cover'),
      src: str('src'),
      caption: str('caption'),
      accent: str('accent'),
      note: str('note'),
      releaseIso: str('release_iso'),
      slugs: slugs,
      items: items,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        if (title.isNotEmpty) 'title': title,
        if (subtitle.isNotEmpty) 'subtitle': subtitle,
        if (eyebrow.isNotEmpty) 'eyebrow': eyebrow,
        if (body.isNotEmpty) 'body': body,
        if (text.isNotEmpty) 'text': text,
        if (source.isNotEmpty) 'source': source,
        if (label.isNotEmpty) 'label': label,
        if (action.isNotEmpty) 'action': action,
        if (slug.isNotEmpty) 'slug': slug,
        if (url.isNotEmpty) 'url': url,
        if (cover.isNotEmpty) 'cover': cover,
        if (src.isNotEmpty) 'src': src,
        if (caption.isNotEmpty) 'caption': caption,
        if (accent.isNotEmpty) 'accent': accent,
        if (note.isNotEmpty) 'note': note,
        if (releaseIso.isNotEmpty) 'release_iso': releaseIso,
        if (slugs.isNotEmpty) 'slugs': slugs,
        if (items.isNotEmpty) 'items': items,
      };
}
