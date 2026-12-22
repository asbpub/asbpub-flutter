/// Persian typography, digit conversion, search normalization, and phone helpers.
abstract final class PersianUtils {
  static const _persianDigits = [
    '۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹',
  ];

  static String toPersianDigits(Object input) {
    final text = input.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 0x30 && code <= 0x39) {
        buffer.write(_persianDigits[code - 0x30]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  static String toLatinDigits(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (code >= 0x06F0 && code <= 0x06F9) {
        buffer.writeCharCode(0x30 + (code - 0x06F0));
      } else if (code >= 0x0660 && code <= 0x0669) {
        buffer.writeCharCode(0x30 + (code - 0x0660));
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Normalizes Persian/Arabic text for tolerant search (with or without ZWNJ).
  static String normalizeForSearch(String input) {
    final latin = toLatinDigits(input).toLowerCase();
    return latin
        .replaceAll('ي', 'ی')
        .replaceAll('ئ', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('\u200c', ' ') // ZWNJ -> space
        .replaceAll('\u0640', '') // tatweel
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '') // diacritics
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Compact form with spaces removed too, so `پشت‌سرت` matches `پشتسرت`.
  static String normalizeCompact(String input) =>
      normalizeForSearch(input).replaceAll(' ', '');

  /// Formats an integer with Persian digits and Persian thousands separator (`٬`).
  static String formatNumber(int value) {
    if (value == 0) return '۰';
    final sign = value < 0 ? '−' : '';
    final raw = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final posFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('٬');
      }
    }
    return '$sign${toPersianDigits(buffer.toString())}';
  }

  static String formatToman(int price) {
    if (price <= 0) return 'رایگان';
    return '${formatNumber(price)} تومان';
  }

  /// Formats monetary transaction totals (`۰ تومان` for zero, matching web receipts).
  static String formatTomanExact(int price) {
    if (price <= 0) return '۰ تومان';
    return formatToman(price);
  }

  /// Compact Persian price for hero meta: `60000` -> `۶۰ هزار تومان`.
  static String formatTomanCompact(int price) {
    if (price <= 0) return 'رایگان';
    if (price >= 1000000 && price % 1000000 == 0) {
      return '${formatNumber(price ~/ 1000000)} میلیون تومان';
    }
    if (price >= 1000 && price % 1000 == 0) {
      return '${formatNumber(price ~/ 1000)} هزار تومان';
    }
    return formatToman(price);
  }

  /// Normalizes Iranian mobile numbers to E.164 (`+989XXXXXXXXX`), or null if invalid.
  static String? normalizeIranPhone(String raw) {
    final digits = toLatinDigits(raw).replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return null;

    String normalized = digits;
    if (normalized.startsWith('0098')) {
      normalized = '+98${normalized.substring(4)}';
    } else if (normalized.startsWith('98') && normalized.length == 12) {
      normalized = '+$normalized';
    } else if (normalized.startsWith('09') && normalized.length == 11) {
      normalized = '+98${normalized.substring(1)}';
    } else if (normalized.startsWith('9') && normalized.length == 10) {
      normalized = '+98$normalized';
    }

    if (RegExp(r'^\+989\d{9}$').hasMatch(normalized)) {
      return normalized;
    }
    return null;
  }

  /// Display-only local Iranian mobile form (`09XXXXXXXXX`), matching website
  /// `toLocalIranMobile` (`05-phone-number.js`). Storage and API calls keep E.164.
  static String toLocalIranPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final digits = toLatinDigits(trimmed).replaceAll(RegExp(r'[^0-9+]'), '');
    if (RegExp(r'^\+989\d{9}$').hasMatch(digits)) {
      return '0${digits.substring(3)}';
    }
    if (RegExp(r'^00989\d{9}$').hasMatch(digits)) {
      return '0${digits.substring(4)}';
    }
    if (RegExp(r'^989\d{9}$').hasMatch(digits)) {
      return '0${digits.substring(2)}';
    }
    return trimmed;
  }

  static String categoryLabel(String category) {
    final c = category.trim().toLowerCase();
    if (c == 'latest') return 'تازه‌های نشر';
    if (c.startsWith('flash-fiction')) return 'داستان برق‌آسا';
    if (c.startsWith('short-story')) return 'داستان کوتاه';
    if (c.startsWith('novelette')) return 'داستان بلند';
    if (c == 'novel') return 'رمان';
    if (c.startsWith('non-fiction')) return 'ناداستان';
    if (c == 'magazine') return 'مجله‌ی اسب';
    return category;
  }

  static const _persianAlphabetOrder =
      '0123456789abcdefghijklmnopqrstuvwxyzابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهی';

  static String _collationKey(String raw) {
    final clean = toLatinDigits(raw)
        .toLowerCase()
        .replaceAll('آ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('ي', 'ی')
        .replaceAll('ئ', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('ة', 'ه')
        .replaceAll('\u200c', '')
        .replaceAll('\u0640', '')
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[«»"\(\)\[\]،؛:.!؟\-]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return clean;
  }

  /// Compares two Persian strings in dictionary order (putting پ چ ژ گ in place).
  static int comparePersian(String a, String b) {
    final ka = _collationKey(a);
    final kb = _collationKey(b);
    final minLen = ka.length < kb.length ? ka.length : kb.length;
    for (var i = 0; i < minLen; i++) {
      final ca = ka[i];
      final cb = kb[i];
      if (ca == cb) continue;
      final ia = _persianAlphabetOrder.indexOf(ca);
      final ib = _persianAlphabetOrder.indexOf(cb);
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      return ca.compareTo(cb);
    }
    return ka.length.compareTo(kb.length);
  }

  // ===========================================================================
  // Jalali (Solar Hijri) Calendar Helpers — Tehran TZ (UTC+03:30)
  // ===========================================================================

  static const jalaliMonthNames = [
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];

  static const jalaliWeekdayShorts = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

  /// Converts an ISO timestamp string to Tehran local wall time (`UTC+03:30`)
  /// so dates match website `Intl.DateTimeFormat(..., { timeZone: 'Asia/Tehran' })`.
  static DateTime? parseTehranDate(String iso) {
    final clean = iso.trim();
    if (clean.isEmpty) return null;
    final parsed = DateTime.tryParse(clean);
    if (parsed == null) return null;
    if (clean.contains('T') || clean.endsWith('Z') || clean.contains('+')) {
      final tehran = parsed.toUtc().add(const Duration(hours: 3, minutes: 30));
      return DateTime(tehran.year, tehran.month, tehran.day);
    }
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  static bool isJalaliLeap(int jy) {
    const breaks = [
      -61, 9, 38, 199, 426, 686, 756, 818, 1111, 1181, 1210, 1635, 2060, 2097,
      2192, 2262, 2324, 2394, 2456, 3178,
    ];
    var jp = breaks[0];
    var jump = 0;
    for (var i = 1; i < breaks.length; i++) {
      final jm = breaks[i];
      jump = jm - jp;
      if (jy < jm) break;
      jp = jm;
    }
    var n = jy - jp;
    if (jump - n < 6) n = n - jump + ((jump + 4) ~/ 33) * 33;
    var leap = (((n + 1) % 33) - 1) % 4;
    if (leap == -1) leap = 4;
    return leap == 0;
  }

  static int jalaliMonthLength(int jy, int jm) {
    if (jm <= 6) return 31;
    if (jm <= 11) return 30;
    return isJalaliLeap(jy) ? 30 : 29;
  }

  /// Algorithmic Gregorian -> Jalali conversion matching Iranian astronomical/birashk standard.
  static JalaliDate toJalali(DateTime dt) {
    final gy = dt.year;
    final gm = dt.month;
    final gd = dt.day;
    const gDaysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    final gy2 = gy - 1600;
    final gm2 = gm - 1;
    final gd2 = gd - 1;

    var gDayNo = 365 * gy2 +
        ((gy2 + 3) ~/ 4) -
        ((gy2 + 99) ~/ 100) +
        ((gy2 + 399) ~/ 400);
    for (var i = 0; i < gm2; i++) {
      gDayNo += gDaysInMonth[i];
    }
    if (gm2 > 1 && ((gy % 4 == 0 && gy % 100 != 0) || (gy % 400 == 0))) {
      gDayNo++;
    }
    gDayNo += gd2;

    var jDayNo = gDayNo - 79;
    final jNp = jDayNo ~/ 12053;
    jDayNo %= 12053;

    var jy = 979 + 33 * jNp + 4 * (jDayNo ~/ 1461);
    jDayNo %= 1461;

    if (jDayNo >= 366) {
      jy += (jDayNo - 1) ~/ 365;
      jDayNo = (jDayNo - 1) % 365;
    }

    int jm;
    int jd;
    if (jDayNo < 186) {
      jm = 1 + (jDayNo ~/ 31);
      jd = 1 + (jDayNo % 31);
    } else {
      jm = 7 + ((jDayNo - 186) ~/ 30);
      jd = 1 + ((jDayNo - 186) % 30);
    }
    return JalaliDate(jy, jm, jd);
  }

  static DateTime jalaliToGregorian(int jy, int jm, int jd) {
    final jy2 = jy - 979;
    final jm2 = jm - 1;
    final jd2 = jd - 1;

    var jDayNo = 365 * jy2 + (jy2 ~/ 33) * 8 + (((jy2 % 33) + 3) ~/ 4);
    for (var i = 0; i < jm2; i++) {
      jDayNo += i < 6 ? 31 : 30;
    }
    jDayNo += jd2;

    var gDayNo = jDayNo + 79;
    var gy = 1600 + 400 * (gDayNo ~/ 146097);
    gDayNo %= 146097;

    var leap = true;
    if (gDayNo >= 36525) {
      gDayNo--;
      gy += 100 * (gDayNo ~/ 36524);
      gDayNo %= 36524;
      if (gDayNo >= 365) {
        gDayNo++;
      } else {
        leap = false;
      }
    }

    gy += 4 * (gDayNo ~/ 1461);
    gDayNo %= 1461;

    if (gDayNo >= 366) {
      leap = false;
      gDayNo--;
      gy += gDayNo ~/ 365;
      gDayNo %= 365;
    }

    const gDaysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    var gm = 0;
    while (gm < 12) {
      final monthLen = gDaysInMonth[gm] + ((gm == 1 && leap) ? 1 : 0);
      if (gDayNo < monthLen) break;
      gDayNo -= monthLen;
      gm++;
    }
    return DateTime(gy, gm + 1, gDayNo + 1);
  }

  /// Weekday index starting from Saturday = 0 .. Friday = 6.
  static int jalaliWeekdayIndex(int jy, int jm, int jd) {
    final g = jalaliToGregorian(jy, jm, jd);
    return (g.weekday + 1) % 7;
  }

  static String formatJalaliDate(DateTime dt) {
    final j = toJalali(dt);
    return '${toPersianDigits(j.day)} ${jalaliMonthNames[j.month - 1]} ${toPersianDigits(j.year)}';
  }

  static String formatJalaliMonthDay(DateTime dt) {
    final j = toJalali(dt);
    return '${toPersianDigits(j.day)} ${jalaliMonthNames[j.month - 1]}';
  }

  static String formatJalaliIso(String iso) {
    final dt = parseTehranDate(iso);
    if (dt == null) return '';
    return formatJalaliDate(dt);
  }

  /// Compact slash format matching website `toLocaleDateString('fa-IR')` (`۱۴۰۵/۹/۱۹`).
  static String formatJalaliSlashIso(String iso) {
    final dt = parseTehranDate(iso);
    if (dt == null) return '';
    final j = toJalali(dt);
    return '${toPersianDigits(j.year)}/${toPersianDigits(j.month)}/${toPersianDigits(j.day)}';
  }

  static String formatJalaliMonthYear(int jy, int jm) =>
      '${jalaliMonthNames[(jm - 1).clamp(0, 11)]} ${toPersianDigits(jy)}';

  static String formatRelativePersian(String iso, {DateTime? now}) {
    final dt = parseTehranDate(iso);
    if (dt == null) return '';
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final diff = today.difference(dt).inDays;
    if (diff <= 0) return 'امروز';
    if (diff == 1) return 'دیروز';
    if (diff < 7) return '${toPersianDigits(diff)} روز پیش';
    return formatJalaliDate(dt);
  }
}

class JalaliDate {
  const JalaliDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  @override
  bool operator ==(Object other) =>
      other is JalaliDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => '$year/$month/$day';
}

const String kEmailAllowlistError = 'لطفاً از ایمیل معتبر استفاده کنید.';

/// Allowed email providers mirrored from `asbpub/js/src/15a-email-allowlist.js`
/// and `supabase/migrations/49_signup_email_allowlist.sql`.
abstract final class AsbEmailAllowlist {
  static const Set<String> allowedDomains = {
    'gmail.com',
    'googlemail.com',
    'yahoo.com',
    'ymail.com',
    'rocketmail.com',
    'outlook.com',
    'hotmail.com',
    'live.com',
    'msn.com',
    'icloud.com',
    'me.com',
    'mac.com',
    'proton.me',
    'protonmail.com',
    'pm.me',
    'aol.com',
    'zoho.com',
    'yandex.com',
    'gmx.com',
  };

  static bool isAllowed(String email) {
    final parts = email.trim().toLowerCase().split('@');
    if (parts.length != 2) return false;
    return allowedDomains.contains(parts[1]);
  }
}
