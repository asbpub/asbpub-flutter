import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';
import '../utils/persian_utils.dart';
import '../utils/platform_utils.dart';

/// Current native app build number & version (`pubspec.yaml`), injected at
/// release build time via `--dart-define=ASB_VERSION_CODE=<N>` and
/// `--dart-define=ASB_VERSION_NAME=<X.Y.Z>`.
const int kCurrentAppVersionCode = int.fromEnvironment(
  'ASB_VERSION_CODE',
  defaultValue: 52,
);
const String kCurrentAppVersionName = String.fromEnvironment(
  'ASB_VERSION_NAME',
  defaultValue: '0.2.14',
);
String get kCurrentAppVersionLabel =>
    PersianUtils.toPersianDigits(kCurrentAppVersionName);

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
    this.speedBytesPerSec = 0,
    this.usingFallback = false,
    this.downloadedFilePath,
    this.versionName = '',
    this.info,
    this.errorMessage,
  });

  final AsbUpdatePhase phase;
  final double? progress;
  final int receivedBytes;
  final int totalBytes;
  final int speedBytesPerSec;
  final bool usingFallback;
  final String? downloadedFilePath;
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
    int? speedBytesPerSec,
    bool? usingFallback,
    String? downloadedFilePath,
    bool clearDownloadedFilePath = false,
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
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      usingFallback: usingFallback ?? this.usingFallback,
      downloadedFilePath: clearDownloadedFilePath
          ? null
          : (downloadedFilePath ?? this.downloadedFilePath),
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
    this.fallbackUrl,
    this.notes = '',
    this.sha256,
  });

  final int versionCode;
  final String versionName;
  final String downloadUrl;
  final String? fallbackUrl;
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
      final rawFallback = (block['fallbackUrl'] ?? '').toString().trim();
      final sha = (block['sha256'] ?? '').toString().trim();
      return AppUpdateInfo(
        versionCode: block['versionCode'] is num
            ? (block['versionCode'] as num).round()
            : (int.tryParse((block['code'] ?? '0').toString()) ?? 0),
        versionName: (block['versionName'] ?? block['version'] ?? '').toString(),
        downloadUrl: AppConfig.resolveSiteUrl(url),
        fallbackUrl: rawFallback.isEmpty
            ? null
            : AppConfig.resolveSiteUrl(rawFallback),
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
    String? fallbackUrl;
    final rawFallbackMap = json['fallbackUrls'];
    if (rawFallbackMap is Map && preferredArch.isNotEmpty) {
      final f = rawFallbackMap[preferredArch]?.toString().trim();
      if (f != null && f.isNotEmpty) {
        fallbackUrl = AppConfig.resolveSiteUrl(f);
      }
    }
    if (fallbackUrl == null) {
      final f = (json['fallbackUrl'] ?? '').toString().trim();
      if (f.isNotEmpty) {
        fallbackUrl = AppConfig.resolveSiteUrl(f);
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
      fallbackUrl: fallbackUrl,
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

  final StreamController<Map<String, dynamic>> _desktopProgress =
      StreamController<Map<String, dynamic>>.broadcast();
  CancelToken? _desktopCancelToken;

  @visibleForTesting
  bool? forceDesktopMode;

  @visibleForTesting
  Future<Directory> Function()? tempDirProvider;

  @visibleForTesting
  Future<void> Function(String filePath)? desktopInstallerLauncher;

  bool get _isDesktop => forceDesktopMode ?? isDesktopNative;

  Stream<Map<String, dynamic>> watchDownloadProgress() {
    if (_isDesktop) {
      return _desktopProgress.stream;
    }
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
      final sep = AppConfig.versionJsonUrl.contains('?') ? '&' : '?';
      final freshUrl =
          '${AppConfig.versionJsonUrl}${sep}_t=${DateTime.now().millisecondsSinceEpoch}';
      final response = await api.dio.get<dynamic>(freshUrl);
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
    if (_isDesktop) {
      _desktopCancelToken?.cancel('user_cancelled');
      if (!_desktopProgress.isClosed) {
        _desktopProgress.add(const {'stage': 'cancelled'});
      }
      return;
    }
    try {
      await _channel.invokeMethod<bool>('cancelUpdate');
    } catch (_) {}
  }

  static Future<String> computeFileSha256(String filePath) async {
    final digest = SHA256Digest();
    final stream = File(filePath).openRead();
    await for (final chunk in stream) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      digest.update(bytes, 0, bytes.length);
    }
    final out = Uint8List(digest.digestSize);
    digest.doFinal(out, 0);
    final sb = StringBuffer();
    for (final b in out) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  Future<void> _defaultDesktopLaunch(String filePath) async {
    if (!kIsWeb && Platform.isWindows) {
      await Process.start(filePath, const [], mode: ProcessStartMode.detached);
      if (desktopInstallerLauncher == null) {
        Future<void>.delayed(
          const Duration(milliseconds: 450),
          () => exit(0),
        );
      }
      return;
    }
    if (!kIsWeb && Platform.isMacOS) {
      await Process.start('open', [filePath], mode: ProcessStartMode.detached);
      return;
    }
    await launchUrl(Uri.file(filePath), mode: LaunchMode.externalApplication);
  }

  Future<void> openDownloadedFile(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return;
    if (!await File(filePath).exists()) return;
    await (desktopInstallerLauncher ?? _defaultDesktopLaunch)(filePath);
  }

  String _safeInstallerFilename(String url) {
    final parsed = Uri.tryParse(url);
    final raw = (parsed != null && parsed.pathSegments.isNotEmpty)
        ? parsed.pathSegments.last.trim()
        : '';
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isNotEmpty &&
        (cleaned.endsWith('.exe') ||
            cleaned.endsWith('.dmg') ||
            cleaned.endsWith('.zip') ||
            cleaned.endsWith('.apk') ||
            cleaned.endsWith('.bin'))) {
      return cleaned;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      return 'asbpub-macos.dmg';
    }
    return 'AsbPub-Setup.exe';
  }

  Future<({bool cancelled, String? error})> _installUpdateDesktop(
    AppUpdateInfo info,
  ) async {
    final candidates = <String>[
      if (info.downloadUrl.trim().isNotEmpty) info.downloadUrl.trim(),
      if (info.fallbackUrl != null &&
          info.fallbackUrl!.trim().isNotEmpty &&
          info.fallbackUrl!.trim() != info.downloadUrl.trim())
        info.fallbackUrl!.trim(),
    ];
    if (candidates.isEmpty) {
      return (
        cancelled: false,
        error: 'نشانی دریافت نسخه معتبر نیست.',
      );
    }

    final baseDir = await (tempDirProvider ?? getTemporaryDirectory)();
    final updatesDir = Directory(p.join(baseDir.path, 'asbpub_updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    final savePath = p.join(
      updatesDir.path,
      _safeInstallerFilename(candidates.first),
    );

    var downloaded = false;
    var usingFallback = false;
    var lastReceived = 0;
    var lastTotal = -1;

    for (var idx = 0; idx < candidates.length; idx++) {
      final url = candidates[idx];
      usingFallback = idx > 0;
      final token = CancelToken();
      _desktopCancelToken = token;
      final sw = Stopwatch()..start();
      var lastEmitMs = -1000;
      lastReceived = 0;
      lastTotal = -1;

      try {
        await api.dio.download(
          url,
          savePath,
          cancelToken: token,
          deleteOnError: true,
          options: Options(
            receiveTimeout: const Duration(minutes: 10),
            sendTimeout: const Duration(seconds: 20),
          ),
          onReceiveProgress: (received, total) {
            lastReceived = received;
            lastTotal = total;
            final nowMs = sw.elapsedMilliseconds;
            final isDone = total > 0 && received >= total;
            if (!isDone && nowMs - lastEmitMs < 100) return;
            lastEmitMs = nowMs;
            final secs = nowMs / 1000.0;
            final speed = secs > 0.15 ? (received / secs).round() : 0;
            if (!_desktopProgress.isClosed) {
              _desktopProgress.add({
                'stage': 'downloading',
                'receivedBytes': received,
                'totalBytes': total,
                'progress': total > 0 ? (received / total).clamp(0.0, 1.0) : -1.0,
                'speedBytesPerSec': speed,
                'usingFallback': usingFallback,
              });
            }
          },
        );
        downloaded = true;
        break;
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) {
          if (!_desktopProgress.isClosed) {
            _desktopProgress.add(const {'stage': 'cancelled'});
          }
          return (cancelled: true, error: null);
        }
        debugPrint('[AsbUpdater] Desktop download failed ($url): ${e.message}');
      } catch (e) {
        debugPrint('[AsbUpdater] Desktop download error ($url): $e');
      } finally {
        if (identical(_desktopCancelToken, token)) {
          _desktopCancelToken = null;
        }
      }
    }

    if (!downloaded) {
      return (
        cancelled: false,
        error: 'خطا در دریافت فایل به‌روزرسانی. لطفاً اتصال اینترنت را بررسی کنید.',
      );
    }

    if (!_desktopProgress.isClosed) {
      _desktopProgress.add({
        'stage': 'verifying',
        'receivedBytes': lastReceived,
        'totalBytes': lastTotal,
        'progress': 1.0,
        'usingFallback': usingFallback,
      });
    }

    final expectedSha = info.sha256?.trim().toLowerCase();
    if (expectedSha != null && expectedSha.isNotEmpty) {
      final actualSha = await computeFileSha256(savePath);
      if (actualSha != expectedSha) {
        try {
          await File(savePath).delete();
        } catch (_) {}
        return (
          cancelled: false,
          error: 'بررسی اصالت فایل به‌روزرسانی ناموفق بود. لطفاً دوباره تلاش کنید.',
        );
      }
    }

    if (!_desktopProgress.isClosed) {
      _desktopProgress.add({
        'stage': 'installing',
        'receivedBytes': lastReceived,
        'totalBytes': lastTotal,
        'progress': 1.0,
        'filePath': savePath,
        'usingFallback': usingFallback,
      });
    }

    try {
      await (desktopInstallerLauncher ?? _defaultDesktopLaunch)(savePath);
    } catch (e) {
      debugPrint('[AsbUpdater] Desktop launch error: $e');
      return (
        cancelled: false,
        error: 'فایل دریافت شد اما اجرای نصب‌کننده ناموفق بود.',
      );
    }

    return (cancelled: false, error: null);
  }

  /// Downloads and invokes the platform installer in-app. On desktop, downloads
  /// directly with SHA-256 verification and automatic mirror fallback; on
  /// Android, delegates to the native package installer with fallback retry.
  Future<({bool cancelled, String? error})> installUpdate(
    AppUpdateInfo info,
  ) async {
    if (_isDesktop) {
      return _installUpdateDesktop(info);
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
      final fallback = info.fallbackUrl?.trim();
      if (fallback != null &&
          fallback.isNotEmpty &&
          fallback != info.downloadUrl.trim()) {
        debugPrint('[AsbUpdater] Primary Android URL failed; trying fallback.');
        try {
          final ok2 = await _channel.invokeMethod<bool>('installUpdate', {
            'url': fallback,
            if (info.sha256 != null) 'sha256': info.sha256,
          });
          if (ok2 == false) {
            return (cancelled: true, error: null);
          }
          return (cancelled: false, error: null);
        } on PlatformException catch (e2) {
          debugPrint('[AsbUpdater] Fallback PlatformException ${e2.code}: ${e2.message}');
          return (
            cancelled: false,
            error: e2.message ?? 'خطا در دریافت فایل به‌روزرسانی.',
          );
        }
      }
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
      speedBytesPerSec: 0,
      usingFallback: false,
      downloadedFilePath: null,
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
        speedBytesPerSec: 0,
        errorMessage: result.error,
      );
      return;
    }

    state = state.copyWith(
      phase: AsbUpdatePhase.installing,
      progress: 1.0,
      speedBytesPerSec: 0,
    );
    _hideTimer?.cancel();
    final linger = _service._isDesktop
        ? const Duration(seconds: 8)
        : const Duration(milliseconds: 1200);
    _hideTimer = Timer(linger, () {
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
    final speed = (event['speedBytesPerSec'] as num?)?.toInt() ?? 0;
    final fallback = event['usingFallback'] == true;
    final filePath = event['filePath']?.toString();

    switch (stage) {
      case 'downloading':
        state = state.copyWith(
          phase: AsbUpdatePhase.downloading,
          receivedBytes: received,
          totalBytes: total,
          speedBytesPerSec: speed,
          usingFallback: fallback,
          progress: rawProgress >= 0 ? rawProgress.clamp(0.0, 1.0) : null,
          clearProgress: rawProgress < 0,
        );
      case 'verifying':
        state = state.copyWith(
          phase: AsbUpdatePhase.verifying,
          receivedBytes: received > 0 ? received : state.receivedBytes,
          totalBytes: total > 0 ? total : state.totalBytes,
          speedBytesPerSec: 0,
          usingFallback: fallback || state.usingFallback,
          progress: 1.0,
        );
      case 'installing':
      case 'done':
        state = state.copyWith(
          phase: AsbUpdatePhase.installing,
          progress: 1.0,
          speedBytesPerSec: 0,
          usingFallback: fallback || state.usingFallback,
          downloadedFilePath:
              (filePath != null && filePath.isNotEmpty) ? filePath : null,
        );
      case 'cancelled':
        state = const AsbUpdateDownloadState();
    }
  }

  Future<void> reopenDownloadedInstaller() async {
    await _service.openDownloadedFile(state.downloadedFilePath);
  }

  Future<void> openInBrowser() async {
    final url = state.info?.downloadUrl.trim();
    dismiss();
    if (url == null || url.isEmpty) return;
    final parsed = Uri.tryParse(url);
    if (parsed != null) {
      await launchUrl(parsed, mode: LaunchMode.externalApplication);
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
