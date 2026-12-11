import 'package:flutter/foundation.dart';

import '../models/work_summary.dart';
import '../network/api_client.dart';
import '../utils/persian_utils.dart';

/// Holds the smart 3-condition currency display preference for catalog cards:
/// Euro (€) is shown ONLY when:
///   1) the work has `paypal_price > 0`,
///   2) the device timezone is NOT Iran (`+03:30`), AND
///   3) Cloudflare geolocation (`GET /api/geo`) reports `country != 'IR'`.
/// Iranian readers behind a VPN keep `+03:30` local time, so they cleanly see Toman.
abstract final class AsbCurrencyPreference {
  static final ValueNotifier<bool> preferEuro = ValueNotifier<bool>(false);

  static bool isIranTimezoneOffset(Duration offset) =>
      offset == const Duration(hours: 3, minutes: 30);

  static bool shouldPreferEuro({
    required Duration tzOffset,
    required String countryCode,
  }) {
    if (isIranTimezoneOffset(tzOffset)) return false;
    final clean = countryCode.trim().toUpperCase();
    return clean.isNotEmpty && clean != 'IR';
  }

  static String formatAccessPillPrice(
    WorkSummary work, {
    required bool preferEuro,
  }) {
    final eur = work.paypalPrice;
    if (preferEuro && eur != null && eur > 0) {
      return '${eur.toStringAsFixed(2)}€';
    }
    return PersianUtils.formatToman(work.price);
  }

  static bool usesLtrDirection(WorkSummary work, {required bool preferEuro}) {
    final eur = work.paypalPrice;
    return preferEuro && eur != null && eur > 0;
  }

  static Future<void> refresh(
    AsbApiClient api, {
    Duration? tzOffsetOverride,
  }) async {
    final offset = tzOffsetOverride ?? DateTime.now().timeZoneOffset;
    if (isIranTimezoneOffset(offset)) {
      preferEuro.value = false;
      return;
    }
    try {
      final res = await api.getApi('/geo');
      final country = (res['country'] ?? 'IR').toString();
      preferEuro.value = shouldPreferEuro(
        tzOffset: offset,
        countryCode: country,
      );
    } catch (_) {
      preferEuro.value = false;
    }
  }
}
