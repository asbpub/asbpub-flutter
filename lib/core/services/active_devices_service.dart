import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_provider.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';
import 'update_service.dart';

const String kAsbDeviceIdKey = 'asb_device_id_v1';
const int kAsbActiveDevicesLimit = 4;

enum AsbDeviceCheckStatus {
  registered,
  limitReached,
  revoked,
  offlineOrError,
}

class AsbActiveDevice {
  const AsbActiveDevice({
    required this.id,
    required this.platform,
    required this.label,
    this.appVersion = '',
    this.createdAt = '',
    this.lastSeenAt = '',
  });

  final String id;
  final String platform;
  final String label;
  final String appVersion;
  final String createdAt;
  final String lastSeenAt;

  factory AsbActiveDevice.fromJson(Map<String, dynamic> json) {
    return AsbActiveDevice(
      id: (json['id'] ?? '').toString(),
      platform: (json['platform'] ?? 'web').toString(),
      label: (json['label'] ?? 'دستگاه').toString(),
      appVersion: (json['appVersion'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      lastSeenAt: (json['lastSeenAt'] ?? '').toString(),
    );
  }
}

class AsbDeviceCheckResult {
  const AsbDeviceCheckResult({
    required this.status,
    this.limit = kAsbActiveDevicesLimit,
    this.devices = const <AsbActiveDevice>[],
  });

  final AsbDeviceCheckStatus status;
  final int limit;
  final List<AsbActiveDevice> devices;
}

class ActiveDevicesService {
  ActiveDevicesService(this._api);

  final AsbApiClient _api;

  static ({String platform, String label}) detectCurrentDeviceMeta() {
    if (kIsWeb) return (platform: 'web', label: 'مرورگر وب');
    return switch (defaultTargetPlatform) {
      TargetPlatform.windows => (platform: 'windows', label: 'ویندوز'),
      TargetPlatform.macOS => (platform: 'macos', label: 'مک'),
      TargetPlatform.android => (platform: 'android', label: 'اندروید'),
      TargetPlatform.iOS => (platform: 'ios', label: 'آیفون'),
      TargetPlatform.linux => (platform: 'linux', label: 'لینوکس'),
      TargetPlatform.fuchsia => (platform: 'web', label: 'دستگاه'),
    };
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(kAsbDeviceIdKey)?.trim() ?? '';
    if (existing.isNotEmpty) return existing;
    final meta = detectCurrentDeviceMeta();
    final rng = Random.secure();
    final suffix = List<String>.generate(
      12,
      (_) => rng.nextInt(16).toRadixString(16),
    ).join();
    final id = '${meta.platform}-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-$suffix';
    await prefs.setString(kAsbDeviceIdKey, id);
    return id;
  }

  List<AsbActiveDevice> _parseList(dynamic raw) {
    if (raw is! List) return const <AsbActiveDevice>[];
    final out = <AsbActiveDevice>[];
    for (final entry in raw) {
      if (entry is Map) {
        out.add(AsbActiveDevice.fromJson(Map<String, dynamic>.from(entry)));
      }
    }
    return out;
  }

  AsbDeviceCheckResult _parseCheckResponse(Map<String, dynamic> res) {
    final statusStr = (res['status'] ?? '').toString().trim();
    final limit = res['limit'] is num ? (res['limit'] as num).toInt() : kAsbActiveDevicesLimit;
    final devices = _parseList(res['devices']);
    if (statusStr == 'revoked') {
      return AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.revoked,
        limit: limit,
        devices: devices,
      );
    }
    if (statusStr == 'limit_reached') {
      return AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.limitReached,
        limit: limit,
        devices: devices,
      );
    }
    if (res['ok'] == true || statusStr == 'registered') {
      return AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.registered,
        limit: limit,
        devices: devices,
      );
    }
    return AsbDeviceCheckResult(
      status: AsbDeviceCheckStatus.offlineOrError,
      limit: limit,
      devices: devices,
    );
  }

  Future<List<AsbActiveDevice>?> listDevices() async {
    try {
      final res = await _api.getApi('/devices');
      if (res['ok'] == true) {
        return _parseList(res['devices']);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AsbDeviceCheckResult> registerCurrentDevice() async {
    try {
      final id = await getOrCreateDeviceId();
      final meta = detectCurrentDeviceMeta();
      final res = await _api.postApi(
        '/devices/register',
        data: {
          'deviceId': id,
          'platform': meta.platform,
          'label': meta.label,
          'appVersion': kCurrentAppVersionName,
        },
      );
      return _parseCheckResponse(res);
    } catch (_) {
      return const AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.offlineOrError,
      );
    }
  }

  Future<AsbDeviceCheckResult> heartbeatCurrentDevice() async {
    try {
      final id = await getOrCreateDeviceId();
      final meta = detectCurrentDeviceMeta();
      final res = await _api.postApi(
        '/devices/heartbeat',
        data: {
          'deviceId': id,
          'platform': meta.platform,
          'label': meta.label,
          'appVersion': kCurrentAppVersionName,
        },
      );
      return _parseCheckResponse(res);
    } catch (_) {
      return const AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.offlineOrError,
      );
    }
  }

  Future<AsbDeviceCheckResult> swapDevice(String revokeDeviceId) async {
    try {
      final id = await getOrCreateDeviceId();
      final meta = detectCurrentDeviceMeta();
      final res = await _api.postApi(
        '/devices/swap',
        data: {
          'revokeDeviceId': revokeDeviceId,
          'deviceId': id,
          'platform': meta.platform,
          'label': meta.label,
          'appVersion': kCurrentAppVersionName,
        },
      );
      return _parseCheckResponse(res);
    } catch (_) {
      return const AsbDeviceCheckResult(
        status: AsbDeviceCheckStatus.offlineOrError,
      );
    }
  }

  Future<List<AsbActiveDevice>?> revokeDevice(String deviceId) async {
    try {
      final res = await _api.postApi(
        '/devices/revoke',
        data: {'deviceId': deviceId},
      );
      if (res['ok'] == true) {
        return _parseList(res['devices']);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<AsbActiveDevice>?> revokeOtherDevices() async {
    try {
      final id = await getOrCreateDeviceId();
      final res = await _api.postApi(
        '/devices/revoke-others',
        data: {'keepDeviceId': id},
      );
      if (res['ok'] == true) {
        return _parseList(res['devices']);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> unregisterCurrentDevice() async {
    try {
      final id = await getOrCreateDeviceId();
      await _api.postApi('/devices/unregister', data: {'deviceId': id});
    } catch (_) {}
  }
}

class ActiveDevicesState {
  const ActiveDevicesState({
    this.devices = const <AsbActiveDevice>[],
    this.limit = kAsbActiveDevicesLimit,
    this.hasLoaded = false,
  });

  final List<AsbActiveDevice> devices;
  final int limit;
  final bool hasLoaded;

  ActiveDevicesState copyWith({
    List<AsbActiveDevice>? devices,
    int? limit,
    bool? hasLoaded,
  }) {
    return ActiveDevicesState(
      devices: devices ?? this.devices,
      limit: limit ?? this.limit,
      hasLoaded: hasLoaded ?? this.hasLoaded,
    );
  }
}

class ActiveDevicesNotifier extends StateNotifier<ActiveDevicesState> {
  ActiveDevicesNotifier(this._ref) : super(const ActiveDevicesState());

  final Ref _ref;

  void reset() {
    state = const ActiveDevicesState();
  }

  void setDevices(List<AsbActiveDevice> devices, {int limit = kAsbActiveDevicesLimit}) {
    if (!mounted) return;
    state = ActiveDevicesState(devices: devices, limit: limit, hasLoaded: true);
  }

  Future<void> refresh() async {
    final auth = _ref.read(authProvider);
    if (!auth.isLoggedIn) {
      reset();
      return;
    }
    final list = await _ref.read(activeDevicesServiceProvider).listDevices();
    if (!mounted || list == null) return;
    state = ActiveDevicesState(
      devices: list,
      limit: kAsbActiveDevicesLimit,
      hasLoaded: true,
    );
  }
}

final activeDevicesServiceProvider = Provider<ActiveDevicesService>((ref) {
  return ActiveDevicesService(ref.watch(apiClientProvider));
});

final activeDevicesProvider =
    StateNotifierProvider<ActiveDevicesNotifier, ActiveDevicesState>((ref) {
  final notifier = ActiveDevicesNotifier(ref);
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  if (userId != null && userId.isNotEmpty) {
    unawaited(notifier.refresh());
  }
  return notifier;
});
