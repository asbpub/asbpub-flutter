/// Central endpoints, brand links, and static editorial metadata for Asb Publishing.
class AsbConfig {
  AsbConfig._();

  static const String siteBaseUrl = 'https://www.asbpub.ir';
  static const String booksCatalogUrl = '$siteBaseUrl/data/books.json';
  static const String searchIndexUrl = '$siteBaseUrl/search.json';
  static const String topStatsUrl = '$siteBaseUrl/api/top';
  static const String supportersUrl = '$siteBaseUrl/api/supporters';
  static const String newsletterUrl = '$siteBaseUrl/api/newsletter';
  static const String viewStatsUrl = '$siteBaseUrl/api/view';
  static const String likeUrl = '$siteBaseUrl/api/like';

  static const String telegramUrl = 'https://t.me/asb_pub';
  static const String xUrl = 'https://x.com/AsbPub';
  static const String instagramUrl = 'https://www.instagram.com/asb.pub';
  static const String supportUrl = '$siteBaseUrl/support';
  static const String aboutUrl = '$siteBaseUrl/about';
  static const String collabUrl = '$siteBaseUrl/collab';
  static const String contactUrl = '$siteBaseUrl/contact';
  static const String privacyUrl = '$siteBaseUrl/privacy';

  /// Base supporter count from Daramet (matches build.py DARAMET_SUPPORTERS).
  static const int darametSupportersBase = 63;

  static const String manifestoQuote =
      'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: '
      'از انتخاب میان ده‌ها اثر تا متنی که سطر‌به‌سطر سنجیده و بارها ویرایش شده '
      'و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.';

  static const String tagline =
      'خانه‌ی داستان و ناداستان، و مجله‌ی تخصصی ادبیات.';

  static const String copyright = '© ۱۴۰۵ نشر اسب. تمامی حقوق محفوظ است.';

  /// Exact shelf definitions mirroring build.py HOME_SHELVES.
  static const List<ShelfDefinition> homeShelves = [
    ShelfDefinition(
      id: 'flash-fiction',
      title: 'داستان برق‌آسا',
      subtitle: 'جهانی بزرگ در کلماتی اندک',
    ),
    ShelfDefinition(
      id: 'short-story',
      title: 'داستان کوتاه',
      subtitle: 'لمس جهان در مجالی کوتاه',
    ),
    ShelfDefinition(
      id: 'novelette',
      title: 'داستان بلند',
      subtitle: 'پرسه در امتداد جهان',
    ),
    ShelfDefinition(
      id: 'novel',
      title: 'رمان',
      subtitle: 'زیستن دوباره‌ی جهان',
    ),
    ShelfDefinition(
      id: 'non-fiction',
      title: 'ناداستان',
      subtitle: 'کشف جهان واقعی از دریچه‌ی روایت',
    ),
  ];
}

class ShelfDefinition {
  const ShelfDefinition({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  final String id;
  final String title;
  final String subtitle;
}
