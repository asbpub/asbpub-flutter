import '../config/app_config.dart';

/// Pure Persian typography, number formatting, search normalization, and URL helpers.
class PersianUtils {
  PersianUtils._();

  static const List<String> _persianDigits = [
    '۰',
    '۱',
    '۲',
    '۳',
    '۴',
    '۵',
    '۶',
    '۷',
    '۸',
    '۹',
  ];

  /// Converts ASCII digits 0-9 into Persian digits ۰-۹.
  static String toPersianDigits(Object input) {
    final raw = input.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final code = raw.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buffer.write(_persianDigits[code - 48]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Formats an integer Toman amount with Persian thousands separators (٬).
  static String formatToman(int amount) {
    if (amount <= 0) return '۰';
    final digits = amount.toString();
    final buffer = StringBuffer();
    final len = digits.length;
    for (var i = 0; i < len; i++) {
      if (i > 0 && (len - i) % 3 == 0) {
        buffer.write('٬');
      }
      buffer.write(digits[i]);
    }
    return toPersianDigits(buffer.toString());
  }

  /// Formats a two-digit Persian rank label: 1 -> ۰۱, 5 -> ۰۵.
  static String formatRank(int oneBasedIndex) {
    final padded = oneBasedIndex.toString().padLeft(2, '0');
    return toPersianDigits(padded);
  }

  /// Mirrors js/src/06-inline-smart-search-system.js normalizePersian().
  /// Unifies Arabic Yeh/Kaf, Alef forms, strips spaces, ZWNJ, punctuation, and
  /// Persian/Arabic diacritics so fuzzy Persian search always matches cleanly.
  static String normalizePersian(String? text) {
    if (text == null || text.isEmpty) return '';
    return text
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll(RegExp('[آأإ]'), 'ا')
        .replaceAll(RegExp('[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[\s\u200C\u200B\-_،,./\\]'), '')
        .toLowerCase();
  }

  /// Resolves relative website paths (e.g. /main/.../cover.webp) to full URLs.
  static String resolveMediaUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) return '';
    final trimmed = rawPath.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${AsbConfig.siteBaseUrl}$trimmed';
    }
    return '${AsbConfig.siteBaseUrl}/$trimmed';
  }

  /// Maps books.json category slugs to Persian display titles matching build.py.
  static String categoryTitleFor(String category) {
    switch (category) {
      case 'novel':
        return 'رمان';
      case 'novelette':
        return 'داستان بلند';
      case 'short-story':
      case 'short-story/single':
        return 'داستان کوتاه';
      case 'short-story/collection':
        return 'مجموعه‌داستان کوتاه';
      case 'flash-fiction':
      case 'flash-fiction/single':
        return 'داستان برق‌آسا';
      case 'flash-fiction/collection':
        return 'مجموعه‌داستان برق‌آسا';
      case 'non-fiction':
      case 'non-fiction/essay/single':
        return 'جستار';
      case 'non-fiction/essay/collection':
        return 'مجموعه‌جستار';
      case 'magazine':
        return 'مجله‌ی اسب';
      case 'creators':
        return 'پدیدآورندگان';
      default:
        return category;
    }
  }

  /// Maps detailed category slugs (e.g. 'short-story/single') to top shelf id.
  static String categoryGroupFor(String category) {
    if (category.startsWith('flash-fiction')) return 'flash-fiction';
    if (category.startsWith('short-story')) return 'short-story';
    if (category.startsWith('novelette')) return 'novelette';
    if (category.startsWith('novel')) return 'novel';
    if (category.startsWith('non-fiction')) return 'non-fiction';
    if (category.startsWith('magazine')) return 'magazine';
    return category;
  }

  /// Formats a work's byline exactly like the website templates.
  static String formatByline({String? author, String? translator}) {
    final parts = <String>[];
    final cleanAuthor = (author ?? '').trim();
    final cleanTranslator = (translator ?? '').trim();
    if (cleanAuthor.isNotEmpty) {
      parts.add(cleanAuthor);
    }
    if (cleanTranslator.isNotEmpty) {
      parts.add('ترجمه‌ی $cleanTranslator');
    }
    return parts.join('، ');
  }
}
