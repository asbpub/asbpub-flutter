import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';

/// Current native app build number & version (`pubspec.yaml` `0.7.0+12`).
const int kCurrentAppVersionCode = 12;
const String kCurrentAppVersionLabel = '۰.۷';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.downloadUrl,
    this.notes = '',
  });

  final int versionCode;
  final String versionName;
  final String downloadUrl;
  final String notes;

  bool get isNewer => versionCode > kCurrentAppVersionCode;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawUrl = (json['url'] ?? '/download/asbpub.apk').toString();
    return AppUpdateInfo(
      versionCode: json['versionCode'] is num
          ? (json['versionCode'] as num).round()
          : (int.tryParse((json['code'] ?? '0').toString()) ?? 0),
      versionName: (json['versionName'] ?? json['version'] ?? '').toString(),
      downloadUrl: AppConfig.resolveSiteUrl(rawUrl),
      notes: (json['notes'] ?? '').toString(),
    );
  }
}

class UpdateService {
  UpdateService(this.api);

  final AsbApiClient api;
  static const MethodChannel _channel = MethodChannel('ir.asbpub.app/updater');

  Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      final response = await api.dio.get<dynamic>(AppConfig.versionJsonUrl);
      final raw = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (raw is! Map<String, dynamic>) return null;
      final info = AppUpdateInfo.fromJson(raw);
      return info.isNewer ? info : null;
    } catch (_) {
      return null;
    }
  }

  /// Downloads and invokes Android's local package installer in-app, falling
  /// back to `https://dl.asbpub.ir/...` only if the native channel is absent.
  Future<String?> installUpdate(AppUpdateInfo info) async {
    try {
      await _channel.invokeMethod<bool>('installUpdate', {
        'url': info.downloadUrl,
      });
      return null;
    } on PlatformException catch (e) {
      debugPrint('[AsbUpdater] PlatformException ${e.code}: ${e.message}');
      return e.message ?? 'خطا در دریافت فایل به‌روزرسانی.';
    } on MissingPluginException {
      final parsed = Uri.tryParse(info.downloadUrl);
      if (parsed != null) {
        final fallback = Uri.https('dl.asbpub.ir', parsed.path);
        await launchUrl(fallback, mode: LaunchMode.externalApplication);
      }
      return null;
    }
  }
}

final updateServiceProvider = Provider<UpdateService>((ref) {
  return UpdateService(ref.watch(apiClientProvider));
});

final availableUpdateProvider = FutureProvider<AppUpdateInfo?>((ref) async {
  return ref.read(updateServiceProvider).checkForUpdate();
});
