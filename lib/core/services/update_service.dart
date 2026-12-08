import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';

/// Current native app build number (matches `pubspec.yaml` `1.0.0+12`).
const int kCurrentAppVersionCode = 12;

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
      versionName: (json['version'] ?? json['versionName'] ?? '').toString(),
      downloadUrl: AppConfig.resolveSiteUrl(rawUrl),
      notes: (json['notes'] ?? '').toString(),
    );
  }
}

class UpdateService {
  UpdateService(this.api);

  final AsbApiClient api;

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
}

final updateServiceProvider = Provider<UpdateService>((ref) {
  return UpdateService(ref.watch(apiClientProvider));
});
