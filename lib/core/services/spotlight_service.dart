import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_provider.dart';
import '../config/app_config.dart';
import '../models/work_summary.dart';
import '../providers/catalog_providers.dart';
import '../providers/core_providers.dart';
import '../utils/persian_utils.dart';

abstract final class AsbSpotlightState {
  static final ValueNotifier<FreeWeekOffer?> activeFreeWeek =
      ValueNotifier<FreeWeekOffer?>(null);
}

/// Editorial showcase entry managed from Telegram `/pick`.
class EditorPickItem {
  const EditorPickItem({
    required this.slug,
    required this.title,
    required this.author,
    required this.category,
    required this.url,
    required this.cover,
    required this.isPremium,
    required this.price,
    required this.paypal,
    required this.paypalPrice,
    required this.note,
  });

  final String slug;
  final String title;
  final String author;
  final String category;
  final String url;
  final String cover;
  final bool isPremium;
  final int price;
  final bool paypal;
  final double? paypalPrice;
  final String note;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  WorkSummary toWorkSummary() => WorkSummary(
        bookId: slug,
        slug: slug,
        title: title,
        author: author,
        authorsPlain: author,
        translator: '',
        url: url,
        key: url,
        cover: cover,
        category: category,
        isPremium: isPremium,
        price: price,
        isReaderEnabled: true,
        paypal: paypal,
        paypalPrice: paypalPrice,
      );

  factory EditorPickItem.fromJson(Map<String, dynamic> json) {
    final pp = json['paypal_price'];
    return EditorPickItem(
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      isPremium: json['is_premium'] == true,
      price: (json['price'] is num)
          ? (json['price'] as num).toInt()
          : (int.tryParse(json['price']?.toString() ?? '') ?? 0),
      paypal: json['paypal'] == true,
      paypalPrice: pp is num ? pp.toDouble() : double.tryParse(pp?.toString() ?? ''),
      note: (json['note'] ?? '').toString(),
    );
  }
}

/// Active «هدیه‌ی این هفته» offer managed from Telegram `/freeweek`.
class FreeWeekOffer {
  const FreeWeekOffer({
    required this.slug,
    required this.title,
    required this.author,
    this.translator = '',
    required this.category,
    required this.url,
    required this.cover,
    required this.price,
    required this.paypal,
    required this.paypalPrice,
    this.expiresAt,
  });

  final String slug;
  final String title;
  final String author;
  final String translator;
  final String category;
  final String url;
  final String cover;
  final int price;
  final bool paypal;
  final double? paypalPrice;
  final DateTime? expiresAt;

  String get fullCoverUrl => AppConfig.resolveSiteUrl(cover);

  String get dismissKey => '$slug:${expiresAt?.toUtc().toIso8601String() ?? ''}';

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  WorkSummary toWorkSummary() => WorkSummary(
        bookId: slug,
        slug: slug,
        title: title,
        author: author,
        authorsPlain: author,
        translator: translator,
        url: url,
        key: url,
        cover: cover,
        category: category,
        isPremium: true,
        price: price,
        isReaderEnabled: true,
        paypal: paypal,
        paypalPrice: paypalPrice,
      );

  factory FreeWeekOffer.fromJson(Map<String, dynamic> json) {
    final pp = json['paypal_price'];
    final expRaw = json['expiresAt']?.toString();
    return FreeWeekOffer(
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      author: (json['author'] ?? '').toString(),
      translator: (json['translator'] ?? '').toString().trim(),
      category: (json['category'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      price: (json['price'] is num)
          ? (json['price'] as num).toInt()
          : (int.tryParse(json['price']?.toString() ?? '') ?? 0),
      paypal: json['paypal'] == true,
      paypalPrice: pp is num ? pp.toDouble() : double.tryParse(pp?.toString() ?? ''),
      expiresAt: expRaw != null && expRaw.isNotEmpty
          ? DateTime.tryParse(expRaw)
          : null,
    );
  }
}

/// Public discount code banner above Hero managed from Telegram `/promo`.
class PromoBannerOffer {
  const PromoBannerOffer({
    required this.code,
    required this.text,
    this.discountLabel = '',
    this.targetSlug = '',
    this.targetTitle = '',
    this.targetAuthor = '',
    this.targetUrl = '',
    this.targetCover = '',
    this.expiresAt,
  });

  final String code;
  final String text;
  final String discountLabel;
  final String targetSlug;
  final String targetTitle;
  final String targetAuthor;
  final String targetUrl;
  final String targetCover;
  final DateTime? expiresAt;

  bool get hasTargetWork => targetSlug.isNotEmpty;

  String get fullTargetCoverUrl =>
      targetCover.isEmpty ? '' : AppConfig.resolveSiteUrl(targetCover);

  String get dismissKey => '$code:${expiresAt?.toUtc().toIso8601String() ?? ''}';

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  factory PromoBannerOffer.fromJson(Map<String, dynamic> json) {
    final expRaw = json['expiresAt']?.toString();
    return PromoBannerOffer(
      code: (json['code'] ?? '').toString().trim(),
      text: (json['text'] ?? '').toString().trim(),
      discountLabel: (json['discountLabel'] ?? '').toString().trim(),
      targetSlug: (json['targetSlug'] ?? '').toString().trim(),
      targetTitle: (json['targetTitle'] ?? '').toString().trim(),
      targetAuthor: (json['targetAuthor'] ?? '').toString().trim(),
      targetUrl: (json['targetUrl'] ?? '').toString().trim(),
      targetCover: (json['targetCover'] ?? '').toString().trim(),
      expiresAt: expRaw != null && expRaw.isNotEmpty
          ? DateTime.tryParse(expRaw)
          : null,
    );
  }
}

class HomeSpotlightData {
  const HomeSpotlightData({
    this.editorPicksEnabled = false,
    this.editorPicks = const [],
    this.freeWeek,
    this.promoBanner,
  });

  final bool editorPicksEnabled;
  final List<EditorPickItem> editorPicks;
  final FreeWeekOffer? freeWeek;
  final PromoBannerOffer? promoBanner;

  static const HomeSpotlightData empty = HomeSpotlightData();

  factory HomeSpotlightData.fromJson(Map<String, dynamic> json) {
    final epRaw = json['editorPicks'];
    var epEnabled = false;
    var items = const <EditorPickItem>[];
    if (epRaw is Map<String, dynamic>) {
      epEnabled = epRaw['enabled'] == true;
      final rawList = epRaw['items'];
      if (rawList is List) {
        items = rawList
            .whereType<Map<String, dynamic>>()
            .map(EditorPickItem.fromJson)
            .where((it) => it.slug.isNotEmpty && it.title.isNotEmpty)
            .toList(growable: false);
      }
    }
    final fwRaw = json['freeWeek'];
    final fw = fwRaw is Map<String, dynamic> && (fwRaw['slug'] ?? '').toString().isNotEmpty
        ? FreeWeekOffer.fromJson(fwRaw)
        : null;
    final pbRaw = json['promoBanner'];
    final pb = pbRaw is Map<String, dynamic> && (pbRaw['code'] ?? '').toString().isNotEmpty
        ? PromoBannerOffer.fromJson(pbRaw)
        : null;

    return HomeSpotlightData(
      editorPicksEnabled: epEnabled && items.isNotEmpty,
      editorPicks: items,
      freeWeek: fw,
      promoBanner: pb,
    );
  }
}

/// Pure Persian countdown sentence (`۶ روز و ۲۳ ساعت تا پایان مهلت`), zero emojis.
String formatFreeWeekRemaining(DateTime? expiresAt, {DateTime? now}) {
  if (expiresAt == null) return '';
  final diff = expiresAt.difference(now ?? DateTime.now());
  if (diff.isNegative || diff == Duration.zero) return '';
  final totalHours = diff.inHours;
  final days = totalHours ~/ 24;
  final remHours = totalHours % 24;
  if (days > 0 && remHours > 0) {
    return '${PersianUtils.toPersianDigits(days)} روز و ${PersianUtils.toPersianDigits(remHours)} ساعت تا پایان مهلت';
  }
  if (days > 0) {
    return '${PersianUtils.toPersianDigits(days)} روز تا پایان مهلت';
  }
  if (totalHours > 0) {
    return '${PersianUtils.toPersianDigits(totalHours)} ساعت تا پایان مهلت';
  }
  final mins = diff.inMinutes < 1 ? 1 : diff.inMinutes;
  return '${PersianUtils.toPersianDigits(mins)} دقیقه تا پایان مهلت';
}

/// Compact pill label (`۷ روز رایگان` / `۱۲ ساعت رایگان`), zero emojis.
String formatFreeWeekPill(DateTime? expiresAt, {DateTime? now}) {
  if (expiresAt == null) return 'هدیه‌ی این هفته';
  final diff = expiresAt.difference(now ?? DateTime.now());
  if (diff.isNegative || diff == Duration.zero) return 'هدیه‌ی این هفته';
  final hours = diff.inHours;
  if (hours >= 24) {
    final days = (diff.inMilliseconds / Duration.millisecondsPerDay).ceil();
    return '${PersianUtils.toPersianDigits(days < 1 ? 1 : days)} روز رایگان';
  }
  if (hours >= 1) {
    return '${PersianUtils.toPersianDigits(hours)} ساعت رایگان';
  }
  return 'دقایق پایانی';
}

final homeSpotlightProvider = FutureProvider<HomeSpotlightData>((ref) async {
  try {
    final raw = await ref.read(apiClientProvider).getApi('home/spotlight');
    final data = HomeSpotlightData.fromJson(raw);
    final fw = data.freeWeek;
    AsbSpotlightState.activeFreeWeek.value =
        (fw != null && !fw.isExpiredAt(DateTime.now())) ? fw : null;
    return data;
  } catch (_) {
    return HomeSpotlightData.empty;
  }
});

/// Targeted personal discount code delivered specifically to the signed-in reader.
class PersonalOffer {
  const PersonalOffer({
    required this.id,
    required this.code,
    required this.label,
    required this.note,
    this.targetSlug = '',
    this.targetTitle = '',
    this.targetAuthor = '',
    this.targetUrl = '',
    this.targetCover = '',
    this.expiresAt,
  });

  final String id;
  final String code;
  final String label;
  final String note;
  final String targetSlug;
  final String targetTitle;
  final String targetAuthor;
  final String targetUrl;
  final String targetCover;
  final DateTime? expiresAt;

  bool get hasTargetWork => targetSlug.isNotEmpty;

  String get fullTargetCoverUrl =>
      targetCover.isEmpty ? '' : AppConfig.resolveSiteUrl(targetCover);

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  factory PersonalOffer.fromJson(Map<String, dynamic> json) {
    final expRaw = json['expiresAt']?.toString();
    return PersonalOffer(
      id: (json['id'] ?? json['code'] ?? '').toString().trim(),
      code: (json['code'] ?? '').toString().trim(),
      label: (json['label'] ?? '').toString().trim(),
      note: (json['note'] ?? '').toString().trim(),
      targetSlug: (json['targetSlug'] ?? '').toString().trim(),
      targetTitle: (json['targetTitle'] ?? '').toString().trim(),
      targetAuthor: (json['targetAuthor'] ?? '').toString().trim(),
      targetUrl: (json['targetUrl'] ?? '').toString().trim(),
      targetCover: (json['targetCover'] ?? '').toString().trim(),
      expiresAt: expRaw != null && expRaw.isNotEmpty
          ? DateTime.tryParse(expRaw)
          : null,
    );
  }
}

final myPersonalOffersProvider =
    FutureProvider<List<PersonalOffer>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isLoggedIn || auth.user == null) {
    return const <PersonalOffer>[];
  }
  try {
    final raw = await ref.read(apiClientProvider).getApi('my/offers');
    final rawOffers = raw['offers'];
    if (rawOffers is! List) return const <PersonalOffer>[];
    return rawOffers
        .whereType<Map<String, dynamic>>()
        .map(PersonalOffer.fromJson)
        .where((o) => o.code.isNotEmpty)
        .toList(growable: false);
  } catch (_) {
    return const <PersonalOffer>[];
  }
});

Future<({bool ok, String? message})> claimFreeWeek(
  WidgetRef ref,
  String slug,
) async {
  try {
    final res = await ref
        .read(apiClientProvider)
        .postApi('free-week/claim', data: {'slug': slug});
    if (res['ok'] == true) {
      ref.invalidate(ownedAccessTypesProvider);
      ref.invalidate(ownedSlugsProvider);
      ref.invalidate(homeSpotlightProvider);
      return (ok: true, message: null);
    }
    return (
      ok: false,
      message: (res['error'] ?? 'ثبت هدیه انجام نشد.').toString(),
    );
  } catch (_) {
    return (ok: false, message: 'خطا در ارتباط با سرور. دوباره تلاش کنید.');
  }
}
