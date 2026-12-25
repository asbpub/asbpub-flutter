import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/database/app_database.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/api_client.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/reading_time_tracker.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_reading_lamp.dart';
import '../auth/auth_provider.dart';

const _localShelvesKey = 'asb_custom_shelves_v1';
const _libSnapshotPrefix = 'asb_lib_snapshot_v1_';
const String kWantShelfId = '__want';

class ReadingShelf {
  const ReadingShelf({
    required this.id,
    required this.name,
    this.bookSlugs = const [],
    this.createdAt = '',
    this.seeded = false,
  });

  final String id;
  final String name;
  final List<String> bookSlugs;
  final String createdAt;
  final bool seeded;

  ReadingShelf copyWith({
    String? name,
    List<String>? bookSlugs,
    bool? seeded,
  }) =>
      ReadingShelf(
        id: id,
        name: name ?? this.name,
        bookSlugs: bookSlugs ?? this.bookSlugs,
        createdAt: createdAt,
        seeded: seeded ?? this.seeded,
      );

  factory ReadingShelf.fromJson(Map<String, dynamic> json) {
    final rawList = (json['slugs'] ?? json['bookSlugs']) as List<dynamic>? ?? const [];
    return ReadingShelf(
      id: (json['id'] ?? '').toString(),
      name: (json['title'] ?? json['name'] ?? '').toString(),
      bookSlugs: rawList
          .map((e) => normalizeWorkSlug(e.toString()))
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      createdAt: (json['createdAt'] ?? '').toString(),
      seeded: json['seeded'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': name,
        'slugs': bookSlugs,
        if (createdAt.isNotEmpty) 'createdAt': createdAt,
        if (seeded) 'seeded': true,
      };
}

class LibraryProgressItem {
  const LibraryProgressItem({
    required this.slug,
    this.paragraphId = '',
    this.percentage = 0.0,
    this.readingSeconds = 0,
    this.isCompleted = false,
    this.updatedAt = '',
    this.isSampleOnly = false,
  });

  final String slug;
  final String paragraphId;
  final double percentage;
  final int readingSeconds;
  final bool isCompleted;
  final String updatedAt;
  final bool isSampleOnly;

  bool get isFinished => isCompleted || percentage >= 99.5;
  bool get isInProgress =>
      !isSampleOnly && !isFinished && percentage > 0 && percentage < 100;

  DateTime? get updatedDateTime => DateTime.tryParse(updatedAt);

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'paragraph_id': paragraphId,
        'percentage': percentage,
        'reading_seconds': readingSeconds,
        'is_completed': isCompleted,
        'updated_at': updatedAt,
        'is_sample': isSampleOnly,
      };

  factory LibraryProgressItem.fromJson(Map<String, dynamic> json) {
    final chunkKey = (json['chunk_key'] ?? '').toString();
    final isDone = json['is_completed'] == true;
    final pctRaw = json['percentage'] ?? json['scroll_percent'];
    final pct = pctRaw is num
        ? pctRaw.toDouble()
        : (double.tryParse((pctRaw ?? '').toString()) ??
            (isDone ? 100.0 : 0.0));
    return LibraryProgressItem(
      slug: normalizeWorkSlug((json['slug'] ?? json['content_slug'] ?? '').toString()),
      paragraphId: (json['paragraph_id'] ?? '').toString(),
      percentage: isDone ? 100.0 : pct.clamp(0.0, 100.0),
      readingSeconds: json['reading_seconds'] is num
          ? (json['reading_seconds'] as num).round()
          : 0,
      isCompleted: isDone || pct >= 99.5,
      updatedAt: (json['updated_at'] ?? '').toString(),
      isSampleOnly: json['is_sample'] == true || chunkKey == 'sample',
    );
  }
}

class LibraryAnnotationItem {
  const LibraryAnnotationItem({
    required this.id,
    required this.slug,
    required this.kind,
    this.remoteId,
    this.paragraphId = '',
    this.selectedText = '',
    this.noteText = '',
    this.color = 'ochre',
    this.createdAt = '',
  });

  final String id;
  final String slug;
  final String kind; // 'highlight' | 'note'
  final String? remoteId;
  final String paragraphId;
  final String selectedText;
  final String noteText;
  final String color;
  final String createdAt;

  bool get isNote => kind == 'note' || noteText.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'kind': kind,
        if (remoteId != null) 'remote_id': remoteId,
        'paragraph_id': paragraphId,
        'selected_text': selectedText,
        'note_text': noteText,
        'color': color,
        'created_at': createdAt,
      };

  factory LibraryAnnotationItem.fromJson(Map<String, dynamic> json) {
    return LibraryAnnotationItem(
      id: (json['id'] ?? '').toString(),
      slug: normalizeWorkSlug((json['slug'] ?? json['content_slug'] ?? '').toString()),
      kind: (json['kind'] ?? 'highlight').toString(),
      remoteId: json['remote_id']?.toString(),
      paragraphId: (json['paragraph_id'] ?? '').toString(),
      selectedText: (json['selected_text'] ?? '').toString(),
      noteText: (json['note_text'] ?? '').toString(),
      color: (json['color'] ?? 'ochre').toString(),
      createdAt: (json['created_at'] ?? json['updated_at'] ?? '').toString(),
    );
  }
}

class LibraryReadingDay {
  const LibraryReadingDay({
    required this.dayIso,
    required this.contentSlug,
    this.seconds = 0,
    this.finished = false,
  });

  final String dayIso;
  final String contentSlug;
  final int seconds;
  final bool finished;

  Map<String, dynamic> toJson() => {
        'day': dayIso,
        'content_slug': contentSlug,
        'seconds': seconds,
        'finished': finished,
      };

  factory LibraryReadingDay.fromJson(Map<String, dynamic> json) {
    return LibraryReadingDay(
      dayIso: (json['day'] ?? '').toString(),
      contentSlug: normalizeWorkSlug((json['content_slug'] ?? '').toString()),
      seconds: json['seconds'] is num ? (json['seconds'] as num).round() : 0,
      finished: json['finished'] == true,
    );
  }
}

class LibraryActivityEvent {
  const LibraryActivityEvent({
    required this.type, // 'read' | 'saved' | 'highlight' | 'note'
    required this.slug,
    required this.dateIso,
    this.percentage = 0,
    this.text = '',
  });

  final String type;
  final String slug;
  final String dateIso;
  final double percentage;
  final String text;
}

class LibraryGiftItem {
  const LibraryGiftItem({
    required this.code,
    required this.status,
    required this.contentSlug,
    required this.workTitle,
    this.orderCode = '',
    this.workCreator = '',
    this.workTranslator = '',
    this.cover = '',
    this.senderName = '',
    this.recipientName = '',
    this.message = '',
    this.cardTheme = 'night',
    this.createdAt = '',
    this.isWaiting = false,
    this.isSent = false,
    this.canEdit = false,
    this.canDelete = false,
    this.recipientEmail = '',
    this.recipientPhone = '',
    this.recipientIsMember,
  });

  final String code;
  final String orderCode;
  final String status;
  final String contentSlug;
  final String workTitle;
  final String workCreator;
  final String workTranslator;
  final String cover;
  final String senderName;
  final String recipientName;
  final String message;
  final String cardTheme;
  final String createdAt;
  final bool isWaiting;
  final bool isSent;
  final bool canEdit;
  final bool canDelete;
  final String recipientEmail;
  final String recipientPhone;
  final bool? recipientIsMember;

  String get stateKey {
    if (isSent && code.isEmpty) return 'unpaid';
    if (status == 'revoked' || status == 'expired') return 'closed';
    if (status == 'redeemed') return 'redeemed';
    return 'pending';
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'orderCode': orderCode,
        'status': status,
        'content_slug': contentSlug,
        'workTitle': workTitle,
        'workCreator': workCreator,
        'workTranslator': workTranslator,
        'cover': cover,
        'senderName': senderName,
        'recipientName': recipientName,
        'message': message,
        'cardTheme': cardTheme,
        'created_at': createdAt,
        'isWaiting': isWaiting,
        'isSent': isSent,
        'canEdit': canEdit,
        'canDelete': canDelete,
        if (recipientEmail.isNotEmpty) 'recipientEmail': recipientEmail,
        if (recipientPhone.isNotEmpty) 'recipientPhone': recipientPhone,
        if (recipientIsMember != null) 'recipientIsMember': recipientIsMember,
      };

  factory LibraryGiftItem.fromJson(
    Map<String, dynamic> json, {
    bool? isWaiting,
    bool? isSent,
  }) {
    return LibraryGiftItem(
      code: (json['code'] ?? '').toString(),
      orderCode: (json['orderCode'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      contentSlug: normalizeWorkSlug((json['content_slug'] ?? '').toString()),
      workTitle: (json['workTitle'] ?? json['content_slug'] ?? '').toString(),
      workCreator: (json['workCreator'] ?? '').toString(),
      workTranslator: (json['workTranslator'] ?? '').toString(),
      cover: (json['cover'] ?? '').toString(),
      senderName: (json['senderName'] ?? '').toString(),
      recipientName: (json['recipientName'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      cardTheme: (json['cardTheme'] ?? 'night').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      isWaiting: isWaiting ?? (json['isWaiting'] == true),
      isSent: isSent ?? (json['isSent'] == true),
      canEdit: json['canEdit'] == true,
      canDelete: json['canDelete'] == true,
      recipientEmail: (json['recipientEmail'] ?? '').toString(),
      recipientPhone: (json['recipientPhone'] ?? '').toString(),
      recipientIsMember: json['recipientIsMember'] is bool
          ? json['recipientIsMember'] as bool
          : null,
    );
  }
}

class LibrarySnapshot {
  const LibrarySnapshot({
    this.isAdmin = false,
    this.ownedSlugs = const [],
    this.purchasedSlugs = const [],
    this.savedSlugs = const [],
    this.grantedAtBySlug = const {},
    this.offlineWorks = const [],
    this.progressItems = const [],
    this.annotations = const [],
    this.readingDays = const [],
    this.myComments = const [],
    this.waitingGifts = const [],
    this.receivedGifts = const [],
    this.sentGifts = const [],
    this.wantSlugs = const [],
    this.customShelves = const [],
    this.highlightsCount = 0,
    this.notesCount = 0,
    this.isFromCache = false,
  });

  final bool isAdmin;
  final List<String> ownedSlugs;
  final List<String> purchasedSlugs;
  final List<String> savedSlugs;
  final Map<String, String> grantedAtBySlug;
  final List<OfflineWork> offlineWorks;
  final List<LibraryProgressItem> progressItems;
  final List<LibraryAnnotationItem> annotations;
  final List<LibraryReadingDay> readingDays;
  final List<Map<String, dynamic>> myComments;
  final List<LibraryGiftItem> waitingGifts;
  final List<LibraryGiftItem> receivedGifts;
  final List<LibraryGiftItem> sentGifts;
  final List<String> wantSlugs;
  final List<ReadingShelf> customShelves;
  final int highlightsCount;
  final int notesCount;
  final bool isFromCache;

  int get totalGiftCount => sentGifts.length + receivedGifts.length;

  int get totalMarksCount => highlightsCount + notesCount;

  Map<String, LibraryProgressItem> get progressBySlug => {
        for (final p in progressItems)
          if (!p.isSampleOnly) p.slug: p,
      };

  List<LibraryProgressItem> get inProgressItems {
    final list = progressItems
        .where((p) => !p.isSampleOnly && !p.isFinished && p.isInProgress)
        .toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  List<LibraryProgressItem> inProgressItemsForCatalog(
    Map<String, WorkSummary> bookBySlug,
  ) {
    return inProgressItems.where((p) {
      if (bookBySlug.isEmpty) return true;
      final book = bookBySlug[p.slug];
      if (book == null || !book.isReaderEnabled) return false;
      if (book.isPremium && !ownedSlugs.contains(p.slug)) return false;
      return true;
    }).toList(growable: false);
  }

  LibrarySnapshot withProgressItems(List<LibraryProgressItem> nextProgress) =>
      LibrarySnapshot(
        isAdmin: isAdmin,
        ownedSlugs: ownedSlugs,
        purchasedSlugs: purchasedSlugs,
        savedSlugs: savedSlugs,
        grantedAtBySlug: grantedAtBySlug,
        offlineWorks: offlineWorks,
        progressItems: nextProgress,
        annotations: annotations,
        readingDays: readingDays,
        myComments: myComments,
        waitingGifts: waitingGifts,
        receivedGifts: receivedGifts,
        sentGifts: sentGifts,
        wantSlugs: wantSlugs,
        customShelves: customShelves,
        highlightsCount: highlightsCount,
        notesCount: notesCount,
        isFromCache: isFromCache,
      );

  List<String> get finishedSlugs {
    final seen = <String>{};
    final out = <String>[];
    final sorted = progressItems.where((p) => p.isFinished).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    for (final p in sorted) {
      if (seen.add(p.slug)) out.add(p.slug);
    }
    return out;
  }

  List<String> get allLibrarySlugs {
    final seen = <String>{};
    final out = <String>[];
    void addAll(Iterable<String> slugs) {
      for (final s in slugs) {
        final n = normalizeWorkSlug(s);
        if (n.isNotEmpty && seen.add(n)) out.add(n);
      }
    }

    addAll(ownedSlugs);
    addAll(savedSlugs);
    addAll(finishedSlugs);
    addAll(wantSlugs);
    for (final s in customShelves) {
      addAll(s.bookSlugs);
    }
    return out;
  }

  /// Map of canonical local day key (`yyyy-MM-dd`) -> activity count.
  Map<String, int> activityCountByDay() {
    final counts = <String, int>{};
    void bump(String iso) {
      final dt = PersianUtils.parseTehranDate(iso);
      if (dt == null) return;
      final key = _dayKey(dt);
      counts[key] = (counts[key] ?? 0) + 1;
    }

    for (final d in readingDays) {
      if (d.seconds > 0 || d.finished) {
        bump(d.dayIso);
      }
    }
    for (final p in progressItems) {
      if (p.percentage > 0) bump(p.updatedAt);
    }
    for (final a in annotations) {
      bump(a.createdAt);
    }
    return counts;
  }

  int get totalReadingDaysCount => activityCountByDay().length;

  int get longestStreakDays {
    final counts = activityCountByDay();
    if (counts.isEmpty) return 0;
    final dates = counts.keys
        .map((k) => DateTime.tryParse(k))
        .whereType<DateTime>()
        .toList()
      ..sort();
    if (dates.isEmpty) return 0;
    var best = 1;
    var run = 1;
    for (var i = 1; i < dates.length; i++) {
      if (dates[i].difference(dates[i - 1]).inDays == 1) {
        run += 1;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  int currentStreakDays({DateTime? now}) {
    final counts = activityCountByDay();
    if (counts.isEmpty) return 0;
    final n = now ?? DateTime.now();
    var cursor = DateTime(n.year, n.month, n.day);
    if (!counts.containsKey(_dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (counts.containsKey(_dayKey(cursor))) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Map of canonical local day key (`yyyy-MM-dd`) -> total recorded seconds.
  Map<String, int> secondsByDay() {
    final map = <String, int>{};
    for (final d in readingDays) {
      if (d.seconds <= 0) continue;
      final dt = PersianUtils.parseTehranDate(d.dayIso);
      if (dt == null) continue;
      final key = _dayKey(dt);
      map[key] = (map[key] ?? 0) + d.seconds;
    }
    return map;
  }

  /// Set of canonical local day keys (`yyyy-MM-dd`) where any work finished.
  Set<String> finishedDaysSet() {
    final set = <String>{};
    for (final d in readingDays) {
      if (!d.finished) continue;
      final dt = PersianUtils.parseTehranDate(d.dayIso);
      if (dt == null) continue;
      set.add(_dayKey(dt));
    }
    return set;
  }

  bool readToday({DateTime? now}) {
    final n = now ?? DateTime.now();
    return activityCountByDay().containsKey(_dayKey(DateTime(n.year, n.month, n.day)));
  }

  int previousBestStreakDays({DateTime? now}) =>
      computeStreakNarrative(activityByDay: activityCountByDay(), now: now)
          .previousBestStreak;

  List<LibraryActivityEvent> buildTimelineEvents() {
    final events = <LibraryActivityEvent>[];
    final completedAt = <String, int>{};
    for (final p in progressItems) {
      if (p.percentage > 0) {
        events.add(
          LibraryActivityEvent(
            type: 'read',
            slug: p.slug,
            dateIso: p.updatedAt,
            percentage: p.percentage,
          ),
        );
        if (p.isFinished) {
          final ms = DateTime.tryParse(p.updatedAt)?.millisecondsSinceEpoch;
          if (ms != null) completedAt[p.slug] = ms;
        }
      }
    }
    grantedAtBySlug.forEach((slug, iso) {
      final doneMs = completedAt[slug];
      final savedMs = DateTime.tryParse(iso)?.millisecondsSinceEpoch;
      final autoAddedOnFinish =
          doneMs != null && savedMs != null && (savedMs - doneMs).abs() < 300000;
      if (!autoAddedOnFinish) {
        events.add(
          LibraryActivityEvent(type: 'saved', slug: slug, dateIso: iso),
        );
      }
    });
    for (final a in annotations) {
      if (a.selectedText.isNotEmpty) {
        events.add(
          LibraryActivityEvent(
            type: 'highlight',
            slug: a.slug,
            dateIso: a.createdAt,
            text: a.selectedText,
          ),
        );
      }
      if (a.noteText.trim().isNotEmpty) {
        events.add(
          LibraryActivityEvent(
            type: 'note',
            slug: a.slug,
            dateIso: a.createdAt,
            text: a.noteText,
          ),
        );
      }
    }
    events.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return events;
  }

  Map<String, dynamic> toCacheJson() => {
        'isAdmin': isAdmin,
        'ownedSlugs': ownedSlugs,
        'purchasedSlugs': purchasedSlugs,
        'savedSlugs': savedSlugs,
        'grantedAtBySlug': grantedAtBySlug,
        'progressItems': [for (final p in progressItems) p.toJson()],
        'annotations': [for (final a in annotations) a.toJson()],
        'readingDays': [for (final d in readingDays) d.toJson()],
        'myComments': myComments,
        'waitingGifts': [for (final g in waitingGifts) g.toJson()],
        'receivedGifts': [for (final g in receivedGifts) g.toJson()],
        'sentGifts': [for (final g in sentGifts) g.toJson()],
        'wantSlugs': wantSlugs,
        'customShelves': [for (final s in customShelves) s.toJson()],
        'highlightsCount': highlightsCount,
        'notesCount': notesCount,
      };

  factory LibrarySnapshot.fromCacheJson(
    Map<String, dynamic> json, {
    List<OfflineWork> offlineWorks = const [],
  }) {
    final grantedRaw = json['grantedAtBySlug'] as Map<String, dynamic>? ?? const {};
    return LibrarySnapshot(
      isAdmin: json['isAdmin'] == true,
      ownedSlugs: (json['ownedSlugs'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      purchasedSlugs: (json['purchasedSlugs'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      savedSlugs: (json['savedSlugs'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      grantedAtBySlug: {
        for (final e in grantedRaw.entries) e.key: e.value.toString(),
      },
      offlineWorks: offlineWorks,
      progressItems: (json['progressItems'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LibraryProgressItem.fromJson)
          .toList(growable: false),
      annotations: (json['annotations'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LibraryAnnotationItem.fromJson)
          .toList(growable: false),
      readingDays: (json['readingDays'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LibraryReadingDay.fromJson)
          .toList(growable: false),
      myComments: (json['myComments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false),
      waitingGifts: (json['waitingGifts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => LibraryGiftItem.fromJson(g, isWaiting: true))
          .toList(growable: false),
      receivedGifts: (json['receivedGifts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => LibraryGiftItem.fromJson(g, isWaiting: false, isSent: false))
          .toList(growable: false),
      sentGifts: (json['sentGifts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => LibraryGiftItem.fromJson(g, isWaiting: false, isSent: true))
          .toList(growable: false),
      wantSlugs: (json['wantSlugs'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      customShelves: (json['customShelves'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReadingShelf.fromJson)
          .toList(growable: false),
      highlightsCount: json['highlightsCount'] is num
          ? (json['highlightsCount'] as num).round()
          : 0,
      notesCount:
          json['notesCount'] is num ? (json['notesCount'] as num).round() : 0,
      isFromCache: true,
    );
  }
}

String _dayKey(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

class LibraryService {
  LibraryService({
    required this.api,
    required this.db,
    required this.supabase,
  });

  final AsbApiClient api;
  final AsbDatabase db;
  final SupabaseClient? supabase;

  /// Merges cloud `reading_progress` rows with local Drift rows while enforcing
  /// the rule that a finished work stays finished across reopenings unless an
  /// explicit unsynced reset (`0%`) cleared it locally.
  static List<LibraryProgressItem> mergeProgressRows({
    required Iterable<LibraryProgressItem> cloudItems,
    required Iterable<LocalProgressData> localRows,
  }) {
    final merged = <String, LibraryProgressItem>{};
    for (final item in cloudItems) {
      if (item.slug.isEmpty || item.isSampleOnly) continue;
      final prev = merged[item.slug];
      final curMs = item.updatedDateTime?.millisecondsSinceEpoch ?? 0;
      final prevMs = prev?.updatedDateTime?.millisecondsSinceEpoch ?? 0;
      if (prev == null || curMs >= prevMs) {
        merged[item.slug] = item;
      }
    }

    for (final r in localRows) {
      final slug = normalizeWorkSlug(r.contentSlug);
      if (slug.isEmpty) continue;
      final localItem = LibraryProgressItem(
        slug: slug,
        paragraphId: r.paragraphId,
        percentage: r.scrollPercent.clamp(0.0, 100.0),
        readingSeconds: r.readingSeconds,
        isCompleted: r.scrollPercent >= 99.5,
        updatedAt: r.updatedAt.toUtc().toIso8601String(),
      );
      final existing = merged[slug];
      if (existing != null && existing.isFinished) {
        final explicitReset = !r.synced && r.scrollPercent == 0.0;
        final localMs = r.updatedAt.millisecondsSinceEpoch;
        final cloudMs = existing.updatedDateTime?.millisecondsSinceEpoch ?? 0;
        if (explicitReset && localMs >= cloudMs) {
          merged[slug] = localItem;
        }
        continue;
      }
      final curMs = localItem.updatedDateTime?.millisecondsSinceEpoch ?? 0;
      final prevMs = existing?.updatedDateTime?.millisecondsSinceEpoch ?? 0;
      if (existing == null || curMs >= prevMs) {
        merged[slug] = localItem;
      }
    }
    return merged.values.toList(growable: false);
  }

  Future<LibrarySnapshot?> readCachedSnapshot(
    String userId, {
    List<OfflineWork>? offlineWorks,
  }) async {
    if (userId.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_libSnapshotPrefix$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final offline = offlineWorks ?? await db.getAllOfflineWorks();
      return LibrarySnapshot.fromCacheJson(decoded, offlineWorks: offline);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCachedSnapshot(
    String userId,
    LibrarySnapshot snapshot,
  ) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_libSnapshotPrefix$userId',
        jsonEncode(snapshot.toCacheJson()),
      );
    } catch (_) {}
  }

  Future<LibrarySnapshot> loadSnapshot({
    List<WorkSummary> catalogBooks = const [],
  }) async {
    final offline = await db.getAllOfflineWorks();
    final localProgress = await db.select(db.localProgress).get();
    final allLocalHighlights = await db.select(db.localHighlights).get();
    final allLocalNotes = await db.select(db.localNotes).get();
    final localHighlights = allLocalHighlights
        .where((t) => t.deletedAt == null)
        .toList(growable: false);
    final localNotes = allLocalNotes
        .where((t) => t.deletedAt == null)
        .toList(growable: false);
    final deletedLocalAnnotationIds = <String>{
      for (final h in allLocalHighlights)
        if (h.deletedAt != null) ...[h.id, if (h.remoteId != null) h.remoteId!],
      for (final n in allLocalNotes)
        if (n.deletedAt != null) ...[n.id, if (n.remoteId != null) n.remoteId!],
    };
    final localWant = await loadWantSlugs();
    final localShelves = await loadShelves();

    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) {
      return LibrarySnapshot(
        offlineWorks: offline,
        progressItems: [
          for (final p in localProgress)
            LibraryProgressItem(
              slug: normalizeWorkSlug(p.contentSlug),
              paragraphId: p.paragraphId,
              percentage: p.scrollPercent,
              readingSeconds: p.readingSeconds,
              isCompleted: p.scrollPercent >= 99.5,
              updatedAt: p.updatedAt.toUtc().toIso8601String(),
            ),
        ],
        wantSlugs: localWant,
        customShelves: localShelves,
      );
    }

    final cached = await readCachedSnapshot(user.id, offlineWorks: offline);

    try {
      final results = await Future.wait<Object?>([
        supabase!
            .from('entitlements')
            .select('*')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        api
            .getApi('/site/admin')
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('reading_progress')
            .select('*')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('highlights')
            .select('*')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('notes')
            .select('*')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('reading_days')
            .select('day, content_slug, seconds, finished')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('library_shelves')
            .select('shelves')
            .eq('user_id', user.id)
            .limit(1)
            .then<Object?>((v) => v)
            .catchError((_) => null),
        api
            .getApi('/my/comments')
            .timeout(const Duration(seconds: 9))
            .then<Object?>((v) => v)
            .catchError((_) => null),
        api
            .getApi('/my/gifts')
            .timeout(const Duration(seconds: 9))
            .then<Object?>((v) => v)
            .catchError((_) => null),
        supabase!
            .from('annotation_tombstones')
            .select('highlight_id')
            .eq('user_id', user.id)
            .then<Object?>((v) => v)
            .catchError((_) => null),
      ]).timeout(const Duration(seconds: 12));

      final entRaw = results[0] as List<dynamic>?;
      final adminRes = results[1] as Map<String, dynamic>?;
      final progRaw = results[2] as List<dynamic>?;
      final hlRaw = results[3] as List<dynamic>?;
      final noteRaw = results[4] as List<dynamic>?;
      final dayRowsRaw = results[5] as List<dynamic>?;
      final shelfRowsRaw = results[6] as List<dynamic>?;
      final commentsRes = results[7] as Map<String, dynamic>?;
      final giftsRes = results[8] as Map<String, dynamic>?;
      final tombstonesRaw = results[9] as List<dynamic>?;
      final tombstonedIds = <String>{
        ...deletedLocalAnnotationIds,
        if (tombstonesRaw != null)
          for (final row in tombstonesRaw.whereType<Map<String, dynamic>>())
            if ((row['highlight_id'] ?? '').toString().isNotEmpty)
              row['highlight_id'].toString(),
      };

      final progRows =
          progRaw?.whereType<Map<String, dynamic>>().toList(growable: false);
      if (progRows != null) {
        await saveCloudProgressCache(user.id, progRows);
      }

      // 1. Entitlements + Admin
      final isAdmin = adminRes != null
          ? (adminRes['isAdmin'] == true)
          : (cached?.isAdmin ?? false);
      final purchasedSet = <String>{
        if (entRaw == null && cached != null) ...cached.purchasedSlugs,
      };
      final savedSet = <String>{
        if (entRaw == null && cached != null) ...cached.savedSlugs,
      };
      final ownedSet = <String>{
        if (entRaw == null && cached != null) ...cached.ownedSlugs,
      };
      final grantedAtBySlug = <String, String>{
        if (entRaw == null && cached != null) ...cached.grantedAtBySlug,
      };
      if (entRaw != null) {
        for (final row in entRaw.whereType<Map<String, dynamic>>()) {
          final slug = normalizeWorkSlug((row['content_slug'] ?? '').toString());
          if (slug.isEmpty) continue;
          final type = (row['access_type'] ?? '').toString().toLowerCase();
          final grantedAt =
              (row['granted_at'] ?? row['created_at'] ?? '').toString();
          if (grantedAt.isNotEmpty) grantedAtBySlug[slug] = grantedAt;
          if (type == 'saved') {
            savedSet.add(slug);
          } else {
            purchasedSet.add(slug);
            ownedSet.add(slug);
          }
        }
      }
      if (isAdmin) {
        for (final b in catalogBooks) {
          if (b.isPremium) ownedSet.add(b.slug);
        }
      }

      // 2. Merged Reading Progress (cloud + local Drift)
      final cloudItems = progRows != null
          ? progRows.map(LibraryProgressItem.fromJson).toList()
          : (cached?.progressItems ?? const <LibraryProgressItem>[]);

      final hlRows = hlRaw?.whereType<Map<String, dynamic>>() ??
          const Iterable<Map<String, dynamic>>.empty();
      final noteRows = noteRaw?.whereType<Map<String, dynamic>>() ??
          const Iterable<Map<String, dynamic>>.empty();
      final cloudFinishedSlugs = {
        for (final c in cloudItems)
          if (c.isFinished && c.slug.isNotEmpty) c.slug: c,
      };
      // Heal stale partial Drift rows whose cloud row is already completed.
      for (final r in localProgress) {
        final slug = normalizeWorkSlug(r.contentSlug);
        final cloudDone = cloudFinishedSlugs[slug];
        if (cloudDone != null && r.scrollPercent > 0 && r.scrollPercent < 99.5) {
          unawaited(
            db.upsertProgress(
              LocalProgressCompanion.insert(
                contentSlug: slug,
                paragraphId: Value(
                  r.paragraphId.isNotEmpty ? r.paragraphId : cloudDone.paragraphId,
                ),
                scrollPercent: const Value(100.0),
                readingSeconds: Value(r.readingSeconds),
                updatedAt: Value(cloudDone.updatedDateTime ?? r.updatedAt),
                synced: const Value(true),
              ),
            ),
          );
        }
      }
      final mergedProgress = mergeProgressRows(
        cloudItems: cloudItems,
        localRows: localProgress,
      );

      // 3. Notebook: join Supabase highlights + notes (`library_template.html:2385-2416`)
      // and include any unsynced local annotations cleanly.
      final annotations = <LibraryAnnotationItem>[];
      final notesList = noteRows.toList(growable: false);
      final usedNoteIds = <String>{};
      final seenIds = <String>{};

      for (final hl in hlRows) {
        final hlId = (hl['id'] ?? '').toString();
        if (hlId.isNotEmpty && tombstonedIds.contains(hlId)) continue;
        Map<String, dynamic>? linkedNote;
        for (final n in notesList) {
          if (n['highlight_id']?.toString() == hlId && hlId.isNotEmpty) {
            final nId = (n['id'] ?? '').toString();
            if (nId.isNotEmpty && tombstonedIds.contains(nId)) continue;
            linkedNote = n;
            usedNoteIds.add(nId);
            break;
          }
        }
        final noteText = (linkedNote?['note_text'] ?? '').toString().trim();
        final slug = normalizeWorkSlug((hl['content_slug'] ?? '').toString());
        if (slug.isEmpty) continue;
        seenIds.add(hlId);
        annotations.add(
          LibraryAnnotationItem(
            id: hlId.isNotEmpty ? hlId : '${slug}_${hl['paragraph_id']}',
            remoteId: hlId.isNotEmpty ? hlId : null,
            slug: slug,
            kind: noteText.isNotEmpty ? 'note' : 'highlight',
            paragraphId: (hl['paragraph_id'] ?? '').toString(),
            selectedText: (hl['selected_text'] ?? '').toString(),
            noteText: noteText,
            color: (hl['color'] ?? 'ochre').toString(),
            createdAt: (hl['created_at'] ?? hl['updated_at'] ?? '').toString(),
          ),
        );
      }

      for (final n in notesList) {
        final nid = (n['id'] ?? '').toString();
        final hid = (n['highlight_id'] ?? '').toString();
        if (nid.isNotEmpty &&
            (usedNoteIds.contains(nid) || tombstonedIds.contains(nid))) {
          continue;
        }
        if (hid.isNotEmpty && tombstonedIds.contains(hid)) continue;
        final text = (n['note_text'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final slug = normalizeWorkSlug((n['content_slug'] ?? '').toString());
        if (slug.isEmpty) continue;
        usedNoteIds.add(nid);
        annotations.add(
          LibraryAnnotationItem(
            id: nid.isNotEmpty ? nid : '${slug}_${n['paragraph_id']}',
            remoteId: nid.isNotEmpty ? nid : null,
            slug: slug,
            kind: 'note',
            paragraphId: (n['paragraph_id'] ?? '').toString(),
            selectedText: (n['selected_text'] ?? '').toString(),
            noteText: text,
            color: (n['color'] ?? 'ochre').toString(),
            createdAt: (n['created_at'] ?? n['updated_at'] ?? '').toString(),
          ),
        );
      }

      for (final h in localHighlights) {
        if (seenIds.contains(h.id) ||
            tombstonedIds.contains(h.id) ||
            (h.remoteId != null &&
                (seenIds.contains(h.remoteId) ||
                    tombstonedIds.contains(h.remoteId)))) {
          continue;
        }
        annotations.add(
          LibraryAnnotationItem(
            id: h.id,
            remoteId: h.remoteId,
            slug: normalizeWorkSlug(h.contentSlug),
            kind: 'highlight',
            paragraphId: h.paragraphId,
            selectedText: h.selectedText,
            color: h.color,
            createdAt: h.updatedAt.toUtc().toIso8601String(),
          ),
        );
      }
      for (final n in localNotes) {
        if (usedNoteIds.contains(n.id) ||
            seenIds.contains(n.id) ||
            tombstonedIds.contains(n.id) ||
            (n.remoteId != null &&
                (usedNoteIds.contains(n.remoteId) ||
                    seenIds.contains(n.remoteId) ||
                    tombstonedIds.contains(n.remoteId)))) {
          continue;
        }
        annotations.add(
          LibraryAnnotationItem(
            id: n.id,
            remoteId: n.remoteId,
            slug: normalizeWorkSlug(n.contentSlug),
            kind: 'note',
            paragraphId: n.paragraphId,
            selectedText: n.selectedText,
            noteText: n.noteText,
            color: n.color,
            createdAt: n.updatedAt.toUtc().toIso8601String(),
          ),
        );
      }
      annotations.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // 4. Reading Days
      final readingDays = dayRowsRaw != null
          ? dayRowsRaw
              .whereType<Map<String, dynamic>>()
              .map(LibraryReadingDay.fromJson)
              .toList(growable: false)
          : (cached?.readingDays ?? const []);

      // 5. Shelves + __want synced with `library_shelves`
      var customShelves = localShelves;
      var wantSlugs = localWant;
      if (shelfRowsRaw != null && shelfRowsRaw.isNotEmpty) {
        final firstRow = shelfRowsRaw.first;
        if (firstRow is Map<String, dynamic> && firstRow['shelves'] is List) {
          final parsedAll = (firstRow['shelves'] as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(ReadingShelf.fromJson)
              .toList(growable: false);
          final wantRow = parsedAll
              .where((s) => s.id == kWantShelfId)
              .firstOrNull;
          wantSlugs = wantRow?.bookSlugs ?? const [];
          customShelves = parsedAll
              .where((s) => s.id != kWantShelfId)
              .toList(growable: false);
          await _saveAllLocalShelves(
            customShelves: customShelves,
            wantSlugs: wantSlugs,
            seeded: wantRow?.seeded ?? false,
          );
        }
      }

      // 6. My Comments
      List<Map<String, dynamic>> myComments;
      if (commentsRes != null) {
        final rawList = commentsRes['data'] is List
            ? commentsRes['data'] as List
            : (commentsRes['comments'] is List
                ? commentsRes['comments'] as List
                : const <dynamic>[]);
        myComments = rawList
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
      } else {
        myComments = cached?.myComments ?? const <Map<String, dynamic>>[];
      }

      // 7. Gifts
      var waitingGifts = cached?.waitingGifts ?? const <LibraryGiftItem>[];
      var receivedGifts = cached?.receivedGifts ?? const <LibraryGiftItem>[];
      var sentGifts = cached?.sentGifts ?? const <LibraryGiftItem>[];
      if (giftsRes != null) {
        List<LibraryGiftItem> parseGifts(Object? raw,
            {required bool isWaiting, required bool isSent}) {
          if (raw is! List) return const [];
          return raw
              .whereType<Map<String, dynamic>>()
              .map((m) => LibraryGiftItem.fromJson(
                    m,
                    isWaiting: isWaiting,
                    isSent: isSent,
                  ))
              .toList(growable: false);
        }

        waitingGifts = parseGifts(
          giftsRes['waiting'],
          isWaiting: true,
          isSent: false,
        );
        receivedGifts = parseGifts(
          giftsRes['received'],
          isWaiting: false,
          isSent: false,
        );
        sentGifts = [
          ...parseGifts(giftsRes['pending'], isWaiting: false, isSent: true),
          ...parseGifts(giftsRes['sent'], isWaiting: false, isSent: true),
        ];

        // Prefetch gift book covers for offline rendering.
        final giftCovers = <String>[
          for (final g in [...waitingGifts, ...receivedGifts, ...sentGifts])
            if (g.cover.isNotEmpty) g.cover,
        ];
        if (giftCovers.isNotEmpty) {
          Future.microtask(
            () => AsbImageCacheManager.prefetchUrls(giftCovers, maxUrls: 30),
          );
        }
      }

      final snapshot = LibrarySnapshot(
        isAdmin: isAdmin,
        ownedSlugs: ownedSet.toList(growable: false),
        purchasedSlugs: purchasedSet.toList(growable: false),
        savedSlugs: savedSet.toList(growable: false),
        grantedAtBySlug: grantedAtBySlug,
        offlineWorks: offline,
        progressItems: mergedProgress,
        annotations: annotations,
        readingDays: readingDays,
        myComments: myComments,
        waitingGifts: waitingGifts,
        receivedGifts: receivedGifts,
        sentGifts: sentGifts,
        wantSlugs: wantSlugs,
        customShelves: customShelves,
        highlightsCount: hlRows.isNotEmpty ? hlRows.length : localHighlights.length,
        notesCount: notesList.isNotEmpty ? notesList.length : localNotes.length,
        isFromCache: false,
      );

      await _writeCachedSnapshot(user.id, snapshot);
      return snapshot;
    } catch (_) {
      if (cached != null) {
        return cached.withProgressItems(
          mergeProgressRows(
            cloudItems: cached.progressItems,
            localRows: localProgress,
          ),
        );
      }
      return LibrarySnapshot(
        offlineWorks: offline,
        progressItems: [
          for (final p in localProgress)
            LibraryProgressItem(
              slug: normalizeWorkSlug(p.contentSlug),
              paragraphId: p.paragraphId,
              percentage: p.scrollPercent,
              readingSeconds: p.readingSeconds,
              isCompleted: p.scrollPercent >= 99.5,
              updatedAt: p.updatedAt.toUtc().toIso8601String(),
            ),
        ],
        wantSlugs: localWant,
        customShelves: localShelves,
        isFromCache: true,
      );
    }
  }

  Future<List<ReadingShelf>> loadShelves() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localShelvesKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ReadingShelf.fromJson)
          .where((s) => s.id != kWantShelfId)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> loadWantSlugs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localShelvesKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        final s = ReadingShelf.fromJson(item);
        if (s.id == kWantShelfId) return s.bookSlugs;
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveAllLocalShelves({
    required List<ReadingShelf> customShelves,
    required List<String> wantSlugs,
    bool seeded = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final combined = <Map<String, dynamic>>[
        for (final s in customShelves) s.toJson(),
        ReadingShelf(
          id: kWantShelfId,
          name: 'آن‌چه می‌خواهم مطالعه کنم',
          bookSlugs: wantSlugs,
          seeded: seeded,
        ).toJson(),
      ];
      await prefs.setString(_localShelvesKey, jsonEncode(combined));
    } catch (_) {}
  }

  Future<bool> _loadWantSeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localShelvesKey);
      if (raw == null || raw.isEmpty) return false;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return false;
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        final s = ReadingShelf.fromJson(item);
        if (s.id == kWantShelfId) return s.seeded;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<({List<ReadingShelf> customShelves, List<String> wantSlugs, bool seeded})>
      _loadLatestShelvesForMutation() async {
    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null) {
      try {
        final rows = await supabase!
            .from('library_shelves')
            .select('shelves')
            .eq('user_id', user.id)
            .limit(1)
            .timeout(const Duration(seconds: 3));
        if (rows.isNotEmpty) {
          final first = rows.first;
          if (first['shelves'] is List) {
            final parsed = (first['shelves'] as List<dynamic>)
                .whereType<Map<String, dynamic>>()
                .map(ReadingShelf.fromJson)
                .toList(growable: false);
            final wantRow =
                parsed.where((s) => s.id == kWantShelfId).firstOrNull;
            final wantSlugs = wantRow?.bookSlugs ?? const <String>[];
            final customShelves = parsed
                .where((s) => s.id != kWantShelfId)
                .toList(growable: false);
            final seeded = wantRow?.seeded ?? false;
            await _saveAllLocalShelves(
              customShelves: customShelves,
              wantSlugs: wantSlugs,
              seeded: seeded,
            );
            return (
              customShelves: customShelves,
              wantSlugs: wantSlugs,
              seeded: seeded,
            );
          }
        }
      } catch (_) {}
    }
    return (
      customShelves: await loadShelves(),
      wantSlugs: await loadWantSlugs(),
      seeded: await _loadWantSeeded(),
    );
  }

  Future<void> _pushShelvesToSupabase({
    required List<ReadingShelf> customShelves,
    required List<String> wantSlugs,
    bool seeded = true,
  }) async {
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) return;
    try {
      final payload = <Map<String, dynamic>>[
        for (final s in customShelves) s.toJson(),
        ReadingShelf(
          id: kWantShelfId,
          name: 'آن‌چه می‌خواهم مطالعه کنم',
          bookSlugs: wantSlugs,
          seeded: seeded,
        ).toJson(),
      ];
      await supabase!.from('library_shelves').upsert(
        {
          'user_id': user.id,
          'shelves': payload,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'user_id',
      );
    } catch (_) {}
  }

  Future<void> saveShelves(List<ReadingShelf> shelves) async {
    final latest = await _loadLatestShelvesForMutation();
    await _saveAllLocalShelves(
      customShelves: shelves,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: shelves,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
  }

  Future<List<ReadingShelf>> createShelf(String name) async {
    final latest = await _loadLatestShelvesForMutation();
    final next = [
      ...latest.customShelves,
      ReadingShelf(
        id: 'shelf_${DateTime.now().millisecondsSinceEpoch}',
        name: name.trim(),
        createdAt: DateTime.now().toUtc().toIso8601String(),
      ),
    ];
    await _saveAllLocalShelves(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    return next;
  }

  Future<List<ReadingShelf>> renameShelf(String id, String nextName) async {
    final clean = nextName.trim();
    if (clean.isEmpty) return loadShelves();
    final latest = await _loadLatestShelvesForMutation();
    final next = [
      for (final s in latest.customShelves)
        s.id == id ? s.copyWith(name: clean) : s,
    ];
    await _saveAllLocalShelves(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    return next;
  }

  Future<List<ReadingShelf>> deleteShelf(String id) async {
    final latest = await _loadLatestShelvesForMutation();
    final next =
        latest.customShelves.where((s) => s.id != id).toList(growable: false);
    await _saveAllLocalShelves(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    return next;
  }

  Future<void> toggleWorkInShelf({
    required String shelfId,
    required String slug,
  }) async {
    final normalized = normalizeWorkSlug(slug);
    if (normalized.isEmpty) return;
    final latest = await _loadLatestShelvesForMutation();
    if (shelfId == kWantShelfId) {
      final want = List<String>.from(latest.wantSlugs);
      if (want.contains(normalized)) {
        want.remove(normalized);
      } else {
        want.add(normalized);
      }
      await _saveAllLocalShelves(
        customShelves: latest.customShelves,
        wantSlugs: want,
        seeded: true,
      );
      await _pushShelvesToSupabase(
        customShelves: latest.customShelves,
        wantSlugs: want,
        seeded: true,
      );
      return;
    }

    final next = [
      for (final s in latest.customShelves)
        if (s.id == shelfId)
          s.copyWith(
            bookSlugs: s.bookSlugs.contains(normalized)
                ? s.bookSlugs.where((x) => x != normalized).toList()
                : [...s.bookSlugs, normalized],
          )
        else
          s,
    ];
    await _saveAllLocalShelves(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
  }

  Future<void> toggleWorkFinished({
    required String slug,
    required bool finished,
    bool startReadingAgain = false,
  }) async {
    final normalized = normalizeWorkSlug(slug);
    if (normalized.isEmpty) return;
    final now = DateTime.now();
    final double nextPct = finished ? 100.0 : (startReadingAgain ? 1.0 : 0.0);
    await db.upsertProgress(
      LocalProgressCompanion.insert(
        contentSlug: normalized,
        paragraphId: const Value(''),
        scrollPercent: Value(nextPct),
        updatedAt: Value(now),
        synced: const Value(false),
      ),
    );
    if (finished) {
      final latest = await _loadLatestShelvesForMutation();
      final want = List<String>.from(latest.wantSlugs);
      if (want.remove(normalized)) {
        await _saveAllLocalShelves(
          customShelves: latest.customShelves,
          wantSlugs: want,
          seeded: true,
        );
        await _pushShelvesToSupabase(
          customShelves: latest.customShelves,
          wantSlugs: want,
          seeded: true,
        );
      }
      await ensureWorkSavedInLibrary(normalized);
    }
    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null) {
      try {
        final row = {
          'user_id': user.id,
          'content_slug': normalized,
          'chunk_key': 'full',
          'paragraph_id': '',
          'percentage': nextPct.round(),
          'is_completed': finished,
          'updated_at': now.toUtc().toIso8601String(),
        };
        await supabase!.from('reading_progress').upsert(
              row,
              onConflict: 'user_id,content_slug',
            );
        await upsertCloudProgressCacheEntry(user.id, row);
        await db.upsertProgress(
          LocalProgressCompanion.insert(
            contentSlug: normalized,
            paragraphId: const Value(''),
            scrollPercent: Value(nextPct),
            updatedAt: Value(now),
            synced: const Value(true),
          ),
        );
        if (finished) {
          await supabase!.rpc(
            'add_reading_seconds',
            params: {
              'p_slug': normalized,
              'p_day': ReadingTimeTracker.tehranDayIso(now),
              'p_seconds': 0,
              'p_finished': true,
            },
          );
        }
      } catch (_) {}
    }
  }

  Future<void> ensureWorkSavedInLibrary(String slug) async {
    final normalized = normalizeWorkSlug(slug);
    if (normalized.isEmpty) return;
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) return;
    try {
      await supabase!.from('entitlements').insert({
        'user_id': user.id,
        'content_slug': normalized,
        'access_type': 'saved',
      });
    } catch (_) {}
  }

  Future<List<ReadingShelf>> createShelfWithWork(
    String name,
    String slug,
  ) async {
    final clean = name.trim();
    if (clean.isEmpty) return loadShelves();
    final safeName = clean.length > 60 ? clean.substring(0, 60) : clean;
    final normalized = normalizeWorkSlug(slug);
    final latest = await _loadLatestShelvesForMutation();
    final next = [
      ...latest.customShelves,
      ReadingShelf(
        id: 'shelf-${DateTime.now().millisecondsSinceEpoch}',
        name: safeName,
        bookSlugs: normalized.isEmpty ? const [] : <String>[normalized],
        createdAt: DateTime.now().toUtc().toIso8601String(),
      ),
    ];
    await _saveAllLocalShelves(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: next,
      wantSlugs: latest.wantSlugs,
      seeded: latest.seeded,
    );
    if (normalized.isNotEmpty) {
      await ensureWorkSavedInLibrary(normalized);
    }
    return next;
  }

  Future<
      ({
        bool isCompleted,
        double percentage,
        bool inWant,
        bool inCustomShelf,
      })> getWorkStatus(String slug) async {
    final normalized = normalizeWorkSlug(slug);
    if (normalized.isEmpty) {
      return (
        isCompleted: false,
        percentage: 0.0,
        inWant: false,
        inCustomShelf: false,
      );
    }

    var shelves = await loadShelves();
    var wantSlugs = await loadWantSlugs();
    final localProg = await db.getProgress(normalized);
    var pct = localProg?.scrollPercent ?? 0.0;
    var isCompleted = pct >= 99.5;
    var bestMs = localProg?.updatedAt.millisecondsSinceEpoch ?? 0;

    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null) {
      try {
        final results = await Future.wait<Object?>([
          supabase!
              .from('reading_progress')
              .select('chunk_key, percentage, is_completed, updated_at')
              .eq('user_id', user.id)
              .eq('content_slug', normalized)
              .limit(1)
              .then<Object?>((v) => v)
              .catchError((_) => null),
          supabase!
              .from('library_shelves')
              .select('shelves')
              .eq('user_id', user.id)
              .limit(1)
              .then<Object?>((v) => v)
              .catchError((_) => null),
        ]).timeout(const Duration(seconds: 4));

        final progRows = results[0] as List<dynamic>?;
        if (progRows != null && progRows.isNotEmpty) {
          final row = progRows.first as Map<String, dynamic>;
          final isSample = row['chunk_key']?.toString() == 'sample';
          if (!isSample) {
            final rDone = row['is_completed'] == true;
            final rPct = (row['percentage'] as num?)?.toDouble() ??
                (rDone ? 100.0 : 0.0);
            final rMs =
                DateTime.tryParse((row['updated_at'] ?? '').toString())
                        ?.millisecondsSinceEpoch ??
                    0;
            if (bestMs == 0 || rMs >= bestMs) {
              isCompleted = rDone || rPct >= 99.5;
              pct = isCompleted ? 100.0 : rPct;
            }
          }
        }

        final shelfRows = results[1] as List<dynamic>?;
        if (shelfRows != null && shelfRows.isNotEmpty) {
          final row = shelfRows.first as Map<String, dynamic>;
          if (row['shelves'] is List) {
            final parsed = (row['shelves'] as List<dynamic>)
                .whereType<Map<String, dynamic>>()
                .map(ReadingShelf.fromJson)
                .toList(growable: false);
            final wantRow =
                parsed.where((s) => s.id == kWantShelfId).firstOrNull;
            wantSlugs = wantRow?.bookSlugs ?? const [];
            shelves =
                parsed.where((s) => s.id != kWantShelfId).toList(growable: false);
            await _saveAllLocalShelves(
              customShelves: shelves,
              wantSlugs: wantSlugs,
              seeded: wantRow?.seeded ?? false,
            );
          }
        }
      } catch (_) {}
    }

    final inCustom =
        shelves.any((s) => s.bookSlugs.contains(normalized));
    final inWant =
        !isCompleted && pct <= 0 && wantSlugs.contains(normalized);
    return (
      isCompleted: isCompleted,
      percentage: pct,
      inWant: inWant,
      inCustomShelf: inCustom,
    );
  }

  Future<void> removeSavedWorkFromLibrary(String slug) async {
    final normalized = normalizeWorkSlug(slug);
    final latest = await _loadLatestShelvesForMutation();
    final cleanedShelves = [
      for (final s in latest.customShelves)
        s.copyWith(
          bookSlugs:
              s.bookSlugs.where((x) => x != normalized).toList(growable: false),
        ),
    ];
    final want = latest.wantSlugs
        .where((x) => x != normalized)
        .toList(growable: false);
    await _saveAllLocalShelves(
      customShelves: cleanedShelves,
      wantSlugs: want,
      seeded: latest.seeded,
    );
    await _pushShelvesToSupabase(
      customShelves: cleanedShelves,
      wantSlugs: want,
      seeded: latest.seeded,
    );

    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null) {
      try {
        await supabase!
            .from('entitlements')
            .delete()
            .eq('user_id', user.id)
            .eq('content_slug', normalized)
            .eq('access_type', 'saved');
      } catch (_) {}
    }
  }

  Future<void> deleteAnnotation(LibraryAnnotationItem item) async {
    try {
      if (item.isNote) {
        await db.upsertNote(
          LocalNotesCompanion.insert(
            id: item.id,
            remoteId: Value(item.remoteId),
            contentSlug: item.slug,
            paragraphId: item.paragraphId,
            noteText: item.noteText,
            selectedText: Value(item.selectedText),
            color: Value(item.color),
            deletedAt: Value(DateTime.now()),
            synced: const Value(false),
          ),
        );
      }
      await db.upsertHighlight(
        LocalHighlightsCompanion.insert(
          id: item.id,
          remoteId: Value(item.remoteId),
          contentSlug: item.slug,
          paragraphId: item.paragraphId,
          startOffset: 0,
          endOffset: 0,
          selectedText: item.selectedText,
          deletedAt: Value(DateTime.now()),
          synced: const Value(false),
        ),
      );
    } catch (_) {}

    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null && item.remoteId != null) {
      final rid = item.remoteId!;
      var remoteDeletedOk = true;
      try {
        await supabase!.from('annotation_tombstones').upsert(
          {
            'user_id': user.id,
            'content_slug': item.slug,
            'highlight_id': rid,
          },
          onConflict: 'user_id,highlight_id',
        );
      } catch (_) {
        remoteDeletedOk = false;
      }
      try {
        await supabase!
            .from('notes')
            .delete()
            .eq('highlight_id', rid)
            .eq('user_id', user.id);
      } catch (_) {}
      try {
        await supabase!
            .from('highlights')
            .delete()
            .eq('id', rid)
            .eq('user_id', user.id);
      } catch (_) {}
      try {
        await supabase!
            .from('notes')
            .delete()
            .eq('id', rid)
            .eq('user_id', user.id);
      } catch (_) {}
      if (remoteDeletedOk) {
        try {
          if (item.isNote) {
            await db.upsertNote(
              LocalNotesCompanion.insert(
                id: item.id,
                remoteId: Value(item.remoteId),
                contentSlug: item.slug,
                paragraphId: item.paragraphId,
                noteText: item.noteText,
                selectedText: Value(item.selectedText),
                color: Value(item.color),
                deletedAt: Value(DateTime.now()),
                synced: const Value(true),
              ),
            );
          }
          await db.upsertHighlight(
            LocalHighlightsCompanion.insert(
              id: item.id,
              remoteId: Value(item.remoteId),
              contentSlug: item.slug,
              paragraphId: item.paragraphId,
              startOffset: 0,
              endOffset: 0,
              selectedText: item.selectedText,
              deletedAt: Value(DateTime.now()),
              synced: const Value(true),
            ),
          );
        } catch (_) {}
      }
    }
  }

  Future<({bool ok, String message})> redeemGiftCode(String code) async {
    try {
      final res = await api.postApi('/gift/redeem', data: {'code': code.trim()});
      if (res['ok'] == true) {
        return (ok: true, message: 'هدیه در کتاب‌خانه‌ی شما باز شد.');
      }
      return (
        ok: false,
        message: (res['error'] ?? res['message'] ?? 'کد هدیه معتبر نیست.').toString(),
      );
    } catch (e) {
      return (ok: false, message: 'خطا در ارتباط با سرور. دوباره تلاش کنید.');
    }
  }

  Future<({bool ok, String message})> updateGift({
    required String code,
    required String recipientName,
    required String message,
    required String cardTheme,
  }) async {
    try {
      final res = await api.postApi(
        '/gift/update',
        data: {
          'code': code,
          'recipientName': recipientName.trim(),
          'message': message.trim(),
          'cardTheme': cardTheme,
        },
      );
      if (res['ok'] == true) {
        return (ok: true, message: 'کارت هدیه ویرایش شد.');
      }
      return (
        ok: false,
        message: (res['message'] ?? res['error'] ?? 'ذخیره‌ی تغییرات انجام نشد.').toString(),
      );
    } catch (_) {
      return (ok: false, message: 'ذخیره‌ی تغییرات کارت هدیه انجام نشد.');
    }
  }

  Future<({bool ok, String message})> revokeGift(String code) async {
    try {
      final res = await api.postApi('/gift/revoke', data: {'code': code});
      if (res['ok'] == true) {
        return (ok: true, message: 'کارت هدیه حذف شد.');
      }
      return (
        ok: false,
        message: (res['message'] ?? res['error'] ?? 'حذف کارت هدیه انجام نشد.').toString(),
      );
    } catch (_) {
      return (ok: false, message: 'حذف کارت هدیه انجام نشد.');
    }
  }
}

final libraryServiceProvider = Provider<LibraryService>((ref) {
  return LibraryService(
    api: ref.watch(apiClientProvider),
    db: ref.watch(appDatabaseProvider),
    supabase: ref.watch(supabaseClientProvider),
  );
});

class LibrarySnapshotNotifier extends AsyncNotifier<LibrarySnapshot> {
  @override
  Future<LibrarySnapshot> build() async {
    final uid = ref.watch(authProvider.select((a) => a.user?.id));
    final books = ref.watch(catalogProvider.select((c) => c.books));
    final service = ref.read(libraryServiceProvider);
    if (uid != null && uid.isNotEmpty) {
      final cached = await service.readCachedSnapshot(uid);
      if (cached != null) {
        var immediate = cached;
        try {
          final localRows = await service.db.select(service.db.localProgress).get();
          immediate = cached.withProgressItems(
            LibraryService.mergeProgressRows(
              cloudItems: cached.progressItems,
              localRows: localRows,
            ),
          );
        } catch (_) {}
        var disposed = false;
        ref.onDispose(() => disposed = true);
        Future.microtask(() async {
          try {
            final fresh = await service.loadSnapshot(catalogBooks: books);
            if (!disposed && !fresh.isFromCache) {
              state = AsyncValue.data(fresh);
            }
          } catch (_) {}
        });
        return immediate;
      }
    }
    return service.loadSnapshot(catalogBooks: books);
  }

  Future<void> refresh() async {
    final books = ref.read(catalogProvider).books;
    final fresh = await ref
        .read(libraryServiceProvider)
        .loadSnapshot(catalogBooks: books);
    state = AsyncValue.data(fresh);
  }
}

final librarySnapshotProvider =
    AsyncNotifierProvider<LibrarySnapshotNotifier, LibrarySnapshot>(
  LibrarySnapshotNotifier.new,
);
