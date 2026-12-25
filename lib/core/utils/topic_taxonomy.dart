import '../models/work_summary.dart';

/// Shared topic & literary-geography taxonomy mirroring `build.py` 1:1.
const Set<String> kNonGeographyLiteratureTags = <String>{
  'ادبیات داستانی',
  'ادبیات اقلیمی',
  'ادبیات عامه‌پسند',
  'ادبیات کلاسیک',
  'ادبیات معاصر',
  'ادبیات کودک',
  'ادبیات نوجوان',
  'ادبیات نمایشی',
  'ادبیات تطبیقی',
};

/// Subject tags naming a person without a creator page in the catalog.
const Set<String> kExcludedTopicTags = <String>{
  'ارنست همینگوی',
};

class AsbTopicItem {
  const AsbTopicItem({required this.name, required this.count});

  final String name;
  final int count;
}

bool isLiteraryGeographyTag(String tag) {
  final name = tag.trim();
  return name.startsWith('ادبیات ') &&
      !kNonGeographyLiteratureTags.contains(name);
}

String normalizePersianSearch(String value) {
  return value
      .replaceAll('\u064a', '\u06cc')
      .replaceAll('\u0643', '\u06a9')
      .replaceAll('\u200c', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

Set<String> collectCreatorTagNames(List<WorkSummary> books) {
  final names = <String>{};
  void addSplit(String raw) {
    if (raw.trim().isEmpty) return;
    for (final part in raw.split('،')) {
      final clean = part.trim();
      if (clean.isNotEmpty) names.add(clean);
    }
  }

  for (final b in books) {
    addSplit(b.authorsPlain);
    addSplit(b.author);
    addSplit(b.translator);
  }
  return names;
}

int _compareByCountDescThenName(AsbTopicItem a, AsbTopicItem b) {
  final byCount = b.count.compareTo(a.count);
  return byCount != 0 ? byCount : a.name.compareTo(b.name);
}

Map<String, int> _countTags(
  List<WorkSummary> books,
  Map<String, List<String>> tagsBySlug,
) {
  final counts = <String, int>{};
  for (final b in books) {
    final seen = <String>{};
    for (final raw in tagsBySlug[b.slug] ?? const <String>[]) {
      final tag = raw.trim();
      if (tag.isEmpty || !seen.add(tag)) continue;
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  return counts;
}

({List<AsbTopicItem> topics, List<AsbTopicItem> geography})
    buildHomeTopicBuckets(
  List<WorkSummary> books,
  Map<String, List<String>> tagsBySlug, {
  int maxTopics = 12,
  int maxGeography = 10,
}) {
  final blocked = <String>{
    ...collectCreatorTagNames(books),
    ...kExcludedTopicTags,
  };
  final counts = _countTags(books, tagsBySlug);
  final geography = <AsbTopicItem>[];
  final multiTopics = <AsbTopicItem>[];
  final singleTopics = <AsbTopicItem>[];

  counts.forEach((tag, count) {
    if (count <= 0) return;
    final item = AsbTopicItem(name: tag, count: count);
    if (isLiteraryGeographyTag(tag)) {
      geography.add(item);
    } else if (!blocked.contains(tag)) {
      if (count >= 2) {
        multiTopics.add(item);
      } else {
        singleTopics.add(item);
      }
    }
  });

  geography.sort(_compareByCountDescThenName);
  multiTopics.sort(_compareByCountDescThenName);
  singleTopics.sort(_compareByCountDescThenName);

  final chosen = List<AsbTopicItem>.from(multiTopics);
  if (chosen.length < 6) {
    chosen.addAll(singleTopics.take(6 - chosen.length));
  }

  return (
    topics: chosen.take(maxTopics).toList(growable: false),
    geography: geography.take(maxGeography).toList(growable: false),
  );
}

List<AsbTopicItem> buildMagazineTopics(
  List<WorkSummary> magBooks,
  Map<String, List<String>> tagsBySlug,
  Set<String> creatorNames, {
  int maxTopics = 60,
}) {
  final blocked = <String>{...creatorNames, ...kExcludedTopicTags};
  final counts = _countTags(magBooks, tagsBySlug);
  final items = <AsbTopicItem>[];
  counts.forEach((tag, count) {
    if (count <= 0) return;
    if (isLiteraryGeographyTag(tag) || blocked.contains(tag)) return;
    items.add(AsbTopicItem(name: tag, count: count));
  });
  items.sort(_compareByCountDescThenName);
  return items.take(maxTopics).toList(growable: false);
}

List<AsbTopicItem> buildMagazineSections(
  List<WorkSummary> magBooks,
  Map<String, String> sectionBySlug,
) {
  final counts = <String, int>{};
  for (final b in magBooks) {
    final sec = (sectionBySlug[b.slug] ?? '').trim();
    final label = sec.isEmpty ? 'یادداشت' : sec;
    counts[label] = (counts[label] ?? 0) + 1;
  }
  final items = counts.entries
      .map((e) => AsbTopicItem(name: e.key, count: e.value))
      .toList(growable: false)
    ..sort(_compareByCountDescThenName);
  return items;
}

({
  List<AsbTopicItem> topics,
  List<AsbTopicItem> geography,
  List<AsbTopicItem> other,
}) buildAllTagDirectory(
  List<WorkSummary> books,
  Map<String, List<String>> tagsBySlug,
) {
  final blocked = <String>{
    ...collectCreatorTagNames(books),
    ...kExcludedTopicTags,
  };
  final counts = _countTags(books, tagsBySlug);
  final topics = <AsbTopicItem>[];
  final geography = <AsbTopicItem>[];
  final other = <AsbTopicItem>[];

  counts.forEach((tag, count) {
    if (count <= 0) return;
    final item = AsbTopicItem(name: tag, count: count);
    if (isLiteraryGeographyTag(tag)) {
      geography.add(item);
    } else if (!blocked.contains(tag)) {
      if (count >= 2) {
        topics.add(item);
      } else {
        other.add(item);
      }
    }
  });

  topics.sort(_compareByCountDescThenName);
  geography.sort(_compareByCountDescThenName);
  other.sort((a, b) => a.name.compareTo(b.name));

  return (topics: topics, geography: geography, other: other);
}
