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

  static String formatToman(int price) {
    if (price <= 0) return 'رایگان';
    final raw = price.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final posFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('٬');
      }
    }
    return '${toPersianDigits(buffer.toString())} تومان';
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
}
