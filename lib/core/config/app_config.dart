/// Central configuration for Asb Publishing native app.
///
/// All Supabase traffic is routed through `https://www.asbpub.ir/sb` (same proxy
/// as the web app) so authentication and cloud sync work reliably inside Iran.
abstract final class AppConfig {
  static const String siteBaseUrl = 'https://www.asbpub.org';
  static const String supabaseUrl = 'https://www.asbpub.org/sb';
  static const String supabaseAnonKey =
      'sb_publishable_CC6xA38bnTZC8QZNiegmKA_UVWK41W-';
  static const String apiBaseUrl = 'https://www.asbpub.org/api';

  static const String booksJsonUrl = '$siteBaseUrl/data/books.json';
  static const String seriesJsonUrl = '$siteBaseUrl/data/series.json';
  static const String creatorsJsonUrl = '$siteBaseUrl/data/creators.json';
  static const String preorderJsonUrl = '$siteBaseUrl/data/preorder.json';
  static const String searchJsonUrl = '$siteBaseUrl/search.json';
  static const String versionJsonUrl = '$siteBaseUrl/download/version.json';

  static String workJsonUrl(String slug) =>
      '$siteBaseUrl/data/works/${Uri.encodeComponent(slug)}.json';

  /// Turns a site-relative path like `/images/cover.webp` into a full URL.
  static String resolveSiteUrl(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$siteBaseUrl$trimmed';
    }
    return '$siteBaseUrl/$trimmed';
  }
}
