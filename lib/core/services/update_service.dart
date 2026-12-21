import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';
import '../utils/platform_utils.dart';

/// Current native app build number & version (`pubspec.yaml` `1.0.0+20`).
const int kCurrentAppVersionCode = 24;
const String kCurrentAppVersionLabel = '۱.۰';

enum AsbUpdatePhase {
  idle,
  downloading,
  verifying,
  installing,
  error,
}

class AsbUpdateDownloadState {
  const AsbUpdateDownloadState({
    this.phase = AsbUpdatePhase.idle,
    this.progress,
    this.receivedBytes = 0,
    this.totalBytes = -1,
    this.versionName = '',
    this.info,
    this.errorMessage,
  });

  final AsbUpdatePhase phase;
  final double? progress;
  final int receivedBytes;
  final int totalBytes;
  final String versionName;
  final AppUpdateInfo? info;
  final String? errorMessage;

  bool get isVisible => phase != AsbUpdatePhase.idle;
  bool get isBusy =>
      phase == AsbUpdatePhase.downloading ||
      phase == AsbUpdatePhase.verifying ||
      phase == AsbUpdatePhase.installing;

  AsbUpdateDownloadState copyWith({
    AsbUpdatePhase? phase,
    double? progress,
    bool clearProgress = false,
    int? receivedBytes,
    int? totalBytes,
    String? versionName,
    AppUpdateInfo? info,
    bool clearInfo = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AsbUpdateDownloadState(
      phase: phase ?? this.phase,
      progress: clearProgress ? null : (progress ?? this.progress),
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      versionName: versionName ?? this.versionName,
      info: clearInfo ? null : (info ?? this.info),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.downloadUrl,
    this.notes = '',
    this.sha256,
  });

  final int versionCode;
  final String versionName;
  final String downloadUrl;
  final String notes;
  final String? sha256;

  bool get isNewer => versionCode > kCurrentAppVersionCode;

  factory AppUpdateInfo.fromJson(
    Map<String, dynamic> json, {
    List<String>? supportedAbis,
    String? desktopPlatformKey,
  }) {
    // On Windows/macOS, read the dedicated optional platform block so desktop
    // builds never attempt to download an Android APK.
    if (desktopPlatformKey != null && desktopPlatformKey.isNotEmpty) {
      final block = json[desktopPlatformKey];
      if (block is! Map) {
        return const AppUpdateInfo(
          versionCode: 0,
          versionName: '',
          downloadUrl: '',
        );
      }
      final url = (block['url'] ?? '').toString().trim();
      if (url.isEmpty) {
        return const AppUpdateInfo(
          versionCode: 0,
          versionName: '',
          downloadUrl: '',
        );
      }
      final sha = (block['sha256'] ?? '').toString().trim();
      return AppUpdateInfo(
        versionCode: block['versionCode'] is num
            ? (block['versionCode'] as num).round()
            : (int.tryParse((block['code'] ?? '0').toString()) ?? 0),
        versionName: (block['versionName'] ?? block['version'] ?? '').toString(),
        downloadUrl: AppConfig.resolveSiteUrl(url),
        notes: (block['notes'] ?? json['notes'] ?? '').toString(),
        sha256: sha.isEmpty ? null : sha,
      );
    }
    final rawUrls = json['urls'];
    var rawUrl = (json['url'] ?? '/download/asbpub.apk').toString();
    var preferredArch = '';
    if (rawUrls is Map) {
      final candidates = <String>[
        if (supportedAbis != null && supportedAbis.isNotEmpty) ...supportedAbis,
        'arm64-v8a',
        'universal',
        'armeabi-v7a',
      ];
      for (final arch in candidates) {
        final v = rawUrls[arch];
        if (v != null && v.toString().trim().isNotEmpty) {
          rawUrl = v.toString().trim();
          preferredArch = arch;
          break;
        }
      }
    }
    String? sha256;
    final rawShaMap = json['sha256s'];
    if (rawShaMap is Map && preferredArch.isNotEmpty) {
      final s = rawShaMap[preferredArch]?.toString().trim();
      if (s != null && s.isNotEmpty) sha256 = s;
    }
    sha256 ??= json['sha256']?.toString().trim();
    if (sha256 != null && sha256.isEmpty) sha256 = null;
    return AppUpdateInfo(
      versionCode: json['versionCode'] is num
          ? (json['versionCode'] as num).round()
          : (int.tryParse((json['code'] ?? '0').toString()) ?? 0),
      versionName: (json['versionName'] ?? json['version'] ?? '').toString(),
      downloadUrl: AppConfig.resolveSiteUrl(rawUrl),
      notes: (json['notes'] ?? '').toString(),
      sha256: sha256,
    );
  }
}

class UpdateService {
  UpdateService(this.api);

  final AsbApiClient api;
  static const MethodChannel _channel = MethodChannel('ir.asbpub.app/updater');
  static const EventChannel _progressChannel =
      EventChannel('ir.asbpub.app/updater_progress');

  Stream<Map<String, dynamic>> watchDownloadProgress() {
    return _progressChannel.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return const <String, dynamic>{};
    });
  }

  Future<List<String>> getSupportedAbis() async {
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('getSupportedAbis');
      if (res == null) return const [];
      return res
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      String? desktopKey;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        desktopKey = 'windows';
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
        desktopKey = 'macos';
      }
      final abis = desktopKey == null ? await getSupportedAbis() : const <String>[];
      final response = await api.dio.get<dynamic>(AppConfig.versionJsonUrl);
      final raw = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (raw is! Map<String, dynamic>) return null;
      final info = AppUpdateInfo.fromJson(
        raw,
        supportedAbis: abis,
        desktopPlatformKey: desktopKey,
      );
      return info.isNewer ? info : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> cancelUpdate() async {
    try {
      await _channel.invokeMethod<bool>('cancelUpdate');
    } catch (_) {}
  }

  /// Downloads and invokes Android's local package installer in-app, falling
  /// back to `https://dl.asbpub.ir/...` only if the native channel is absent.
  Future<({bool cancelled, String? error})> installUpdate(
    AppUpdateInfo info,
  ) async {
    if (isDesktopNative) {
      final parsed = Uri.tryParse(info.downloadUrl);
      if (parsed == null) {
        return (
          cancelled: false,
          error: 'نشانی دریافت نسخه معتبر نیست.',
        );
      }
      await launchUrl(parsed, mode: LaunchMode.externalApplication);
      return (cancelled: false, error: null);
    }
    try {
      final ok = await _channel.invokeMethod<bool>('installUpdate', {
        'url': info.downloadUrl,
        if (info.sha256 != null) 'sha256': info.sha256,
      });
      if (ok == false) {
        return (cancelled: true, error: null);
      }
      return (cancelled: false, error: null);
    } on PlatformException catch (e) {
      debugPrint('[AsbUpdater] PlatformException ${e.code}: ${e.message}');
      return (
        cancelled: false,
        error: e.message ?? 'خطا در دریافت فایل به‌روزرسانی.',
      );
    } on MissingPluginException {
      final parsed = Uri.tryParse(info.downloadUrl);
      if (parsed != null) {
        final host = parsed.host.toLowerCase();
        final target = (host == 'www.asbpub.org' ||
                host == 'asbpub.org' ||
                host == 'www.asbpub.ir' ||
                host == 'asbpub.ir')
            ? Uri.https('dl.asbpub.ir', parsed.path)
            : parsed;
        await launchUrl(target, mode: LaunchMode.externalApplication);
      }
      return (cancelled: false, error: null);
    }
  }
}

class AsbUpdateDownloadController
    extends StateNotifier<AsbUpdateDownloadState> {
  AsbUpdateDownloadController(this._service)
      : super(const AsbUpdateDownloadState());

  final UpdateService _service;
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _hideTimer;

  Future<void> startUpdate(AppUpdateInfo info) async {
    if (state.isBusy) return;
    _hideTimer?.cancel();
    final prevSub = _sub;
    _sub = null;

    state = AsbUpdateDownloadState(
      phase: AsbUpdatePhase.downloading,
      progress: null,
      receivedBytes: 0,
      totalBytes: -1,
      versionName: info.versionName,
      info: info,
    );

    if (prevSub != null) {
      await prevSub.cancel();
    }
    if (!mounted) return;

    _sub = _service.watchDownloadProgress().listen(
      _onProgressEvent,
      onError: (_) {},
    );

    final result = await _service.installUpdate(info);
    await _sub?.cancel();
    _sub = null;

    if (!mounted) return;
    if (result.cancelled) {
      state = const AsbUpdateDownloadState();
      return;
    }
    if (result.error != null) {
      state = state.copyWith(
        phase: AsbUpdatePhase.error,
        errorMessage: result.error,
      );
      return;
    }

    state = state.copyWith(
      phase: AsbUpdatePhase.installing,
      progress: 1.0,
    );
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted && state.phase == AsbUpdatePhase.installing) {
        state = const AsbUpdateDownloadState();
      }
    });
  }

  void _onProgressEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final stage = (event['stage'] ?? '').toString();
    final received = (event['receivedBytes'] as num?)?.toInt() ?? 0;
    final total = (event['totalBytes'] as num?)?.toInt() ?? -1;
    final rawProgress = (event['progress'] as num?)?.toDouble() ?? -1.0;

    switch (stage) {
      case 'downloading':
        state = state.copyWith(
          phase: AsbUpdatePhase.downloading,
          receivedBytes: received,
          totalBytes: total,
          progress: rawProgress >= 0 ? rawProgress.clamp(0.0, 1.0) : null,
          clearProgress: rawProgress < 0,
        );
      case 'verifying':
        state = state.copyWith(
          phase: AsbUpdatePhase.verifying,
          receivedBytes: received > 0 ? received : state.receivedBytes,
          totalBytes: total > 0 ? total : state.totalBytes,
          progress: 1.0,
        );
      case 'installing':
      case 'done':
        state = state.copyWith(
          phase: AsbUpdatePhase.installing,
          progress: 1.0,
        );
      case 'cancelled':
        state = const AsbUpdateDownloadState();
    }
  }

  Future<void> cancelUpdate() async {
    _hideTimer?.cancel();
    await _service.cancelUpdate();
    await _sub?.cancel();
    _sub = null;
    if (mounted) {
      state = const AsbUpdateDownloadState();
    }
  }

  void dismiss() {
    _hideTimer?.cancel();
    state = const AsbUpdateDownloadState();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    unawaited(_sub?.cancel());
    super.dispose();
  }
}

final updateServiceProvider = Provider<UpdateService>((ref) {
  return UpdateService(ref.watch(apiClientProvider));
});

final availableUpdateProvider = FutureProvider<AppUpdateInfo?>((ref) async {
  return ref.read(updateServiceProvider).checkForUpdate();
});

final asbUpdateDownloadProvider = StateNotifierProvider<
    AsbUpdateDownloadController, AsbUpdateDownloadState>((ref) {
  return AsbUpdateDownloadController(ref.watch(updateServiceProvider));
});
