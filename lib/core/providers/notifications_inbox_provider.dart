import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_provider.dart';
import '../services/install_telemetry_service.dart';
import '../services/push_notification_service.dart';
import 'core_providers.dart';

const Duration kAsbQuickPopoverWindow = Duration(days: 7);
const Duration kAsbArchiveWindow = Duration(days: 60);

bool isUnredeemedGiftNotification(AsbInboxNotification item) {
  return item.kind == 'gift' &&
      item.giftCode.isNotEmpty &&
      item.giftStatus != 'redeemed';
}

bool isQuickPopoverNotification(
  AsbInboxNotification item, {
  DateTime? now,
}) {
  if (item.read) return false;
  if (isUnredeemedGiftNotification(item)) return true;
  final parsed = DateTime.tryParse(item.createdAt);
  if (parsed == null) return false;
  final refNow = (now ?? DateTime.now()).toUtc();
  return refNow.difference(parsed.toUtc()) <= kAsbQuickPopoverWindow;
}

bool isArchiveNotification(
  AsbInboxNotification item, {
  DateTime? now,
}) {
  if (isUnredeemedGiftNotification(item)) return true;
  final parsed = DateTime.tryParse(item.createdAt);
  if (parsed == null) return true;
  final refNow = (now ?? DateTime.now()).toUtc();
  return refNow.difference(parsed.toUtc()) <= kAsbArchiveWindow;
}

class AsbInboxNotification {
  const AsbInboxNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.link,
    required this.code,
    this.giftCode = '',
    this.giftStatus = '',
    this.targetPlatforms = const <String>[],
    required this.createdAt,
    required this.read,
  });

  final String id;
  final String kind;
  final String title;
  final String body;
  final String link;
  final String code;
  final String giftCode;
  final String giftStatus;
  final List<String> targetPlatforms;
  final String createdAt;
  final bool read;

  factory AsbInboxNotification.fromJson(Map<String, dynamic> json) {
    final rawPlatforms = json['targetPlatforms'];
    final platforms = rawPlatforms is List
        ? rawPlatforms
            .map((e) => e.toString().trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    return AsbInboxNotification(
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'news').toString(),
      title: (json['title'] ?? 'نشر اسب').toString(),
      body: (json['body'] ?? '').toString(),
      link: (json['link'] ?? '/').toString(),
      code: (json['code'] ?? '').toString(),
      giftCode: (json['giftCode'] ?? '').toString(),
      giftStatus: (json['giftStatus'] ?? '').toString(),
      targetPlatforms: platforms,
      createdAt: (json['createdAt'] ?? '').toString(),
      read: json['read'] == true,
    );
  }

  AsbInboxNotification copyWith({bool? read, String? giftStatus}) {
    return AsbInboxNotification(
      id: id,
      kind: kind,
      title: title,
      body: body,
      link: link,
      code: code,
      giftCode: giftCode,
      giftStatus: giftStatus ?? this.giftStatus,
      targetPlatforms: targetPlatforms,
      createdAt: createdAt,
      read: read ?? this.read,
    );
  }
}

class NotificationsInboxState {
  const NotificationsInboxState({
    this.items = const <AsbInboxNotification>[],
    this.unreadCount = 0,
    this.isLoading = false,
    this.hasLoaded = false,
  });

  final List<AsbInboxNotification> items;
  final int unreadCount;
  final bool isLoading;
  final bool hasLoaded;

  List<AsbInboxNotification> get popoverItems {
    final now = DateTime.now();
    return items
        .where((e) => isQuickPopoverNotification(e, now: now))
        .toList(growable: false);
  }

  int get popoverUnreadCount => popoverItems.length;

  List<AsbInboxNotification> get archiveItems {
    final now = DateTime.now();
    return items
        .where((e) => isArchiveNotification(e, now: now))
        .toList(growable: false);
  }

  NotificationsInboxState copyWith({
    List<AsbInboxNotification>? items,
    int? unreadCount,
    bool? isLoading,
    bool? hasLoaded,
  }) {
    return NotificationsInboxState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
    );
  }
}

class NotificationsInboxNotifier
    extends StateNotifier<NotificationsInboxState> {
  NotificationsInboxNotifier(this._ref) : super(const NotificationsInboxState());

  final Ref _ref;
  DateTime? _lastFetch;

  void reset() {
    _lastFetch = null;
    state = const NotificationsInboxState();
  }

  Future<void> refresh({bool force = false}) async {
    final auth = _ref.read(authProvider);
    if (!auth.isLoggedIn) {
      reset();
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inSeconds < 30) {
      return;
    }
    _lastFetch = now;
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    try {
      final platform = InstallTelemetryService.platformKind();
      final res = await _ref.read(apiClientProvider).getApi(
            '/notifications',
            queryParameters: {'platform': platform},
          );
      if (!mounted) return;
      final rawItems = res['items'];
      final parsed = <AsbInboxNotification>[];
      if (rawItems is List) {
        for (final entry in rawItems) {
          if (entry is Map) {
            final item =
                AsbInboxNotification.fromJson(Map<String, dynamic>.from(entry));
            if (item.targetPlatforms.isNotEmpty &&
                !item.targetPlatforms.contains(platform)) {
              continue;
            }
            parsed.add(item);
          }
        }
      }
      final unread = parsed.where((e) => !e.read).length;
      state = NotificationsInboxState(
        items: parsed,
        unreadCount: unread,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isLoading: false, hasLoaded: true);
      }
    }
  }

  Future<void> markRead(String id) async {
    final idx = state.items.indexWhere((it) => it.id == id);
    if (idx == -1 || state.items[idx].read) return;
    final updated = List<AsbInboxNotification>.from(state.items);
    updated[idx] = updated[idx].copyWith(read: true);
    final nextUnread = updated.where((e) => !e.read).length;
    final nextState = state.copyWith(items: updated, unreadCount: nextUnread);
    state = nextState;
    if (nextState.popoverUnreadCount == 0) {
      unawaited(_ref.read(pushNotificationServiceProvider).clearAppBadge());
    }
    try {
      await _ref
          .read(apiClientProvider)
          .postApi('/notifications/read', data: {'id': id});
    } catch (_) {}
  }

  Future<void> dismissFromPopover(String id) => markRead(id);

  Future<void> markAllRead() async {
    final hasPinnedGift =
        state.popoverItems.any(isUnredeemedGiftNotification);
    if (hasPinnedGift) {
      final toMark = state.items
          .where((e) => !e.read && !isUnredeemedGiftNotification(e))
          .map((e) => e.id)
          .toList(growable: false);
      if (toMark.isEmpty) return;
      final idSet = toMark.toSet();
      final updated = state.items
          .map((e) => idSet.contains(e.id) ? e.copyWith(read: true) : e)
          .toList(growable: false);
      final nextUnread = updated.where((e) => !e.read).length;
      final nextState = state.copyWith(items: updated, unreadCount: nextUnread);
      state = nextState;
      if (nextState.popoverUnreadCount == 0) {
        unawaited(_ref.read(pushNotificationServiceProvider).clearAppBadge());
      }
      for (final id in toMark) {
        try {
          await _ref
              .read(apiClientProvider)
              .postApi('/notifications/read', data: {'id': id});
        } catch (_) {}
      }
      return;
    }

    if (state.unreadCount == 0 && state.items.every((e) => e.read)) return;
    final updated =
        state.items.map((e) => e.copyWith(read: true)).toList(growable: false);
    state = state.copyWith(items: updated, unreadCount: 0);
    unawaited(_ref.read(pushNotificationServiceProvider).clearAppBadge());
    try {
      await _ref
          .read(apiClientProvider)
          .postApi('/notifications/read', data: {'all': true});
    } catch (_) {}
  }
}

final notificationsInboxProvider = StateNotifierProvider<
    NotificationsInboxNotifier, NotificationsInboxState>((ref) {
  final notifier = NotificationsInboxNotifier(ref);
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  if (userId != null && userId.isNotEmpty) {
    unawaited(notifier.refresh(force: true));
  }
  return notifier;
});
