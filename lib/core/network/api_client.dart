import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/creator_model.dart';
import '../models/preorder_model.dart';
import '../models/series_model.dart';
import '../models/work_detail.dart';
import '../models/work_summary.dart';

typedef AccessTokenProvider = String? Function();
typedef TokenExpiredChecker = bool Function();
typedef AccessTokenRefresher = Future<String?> Function();

/// Typed HTTP client for Asb Publishing static JSON feeds and `/api/*` Worker endpoints.
class AsbApiClient {
  AsbApiClient({
    Dio? dio,
    this.accessTokenProvider,
    this.isTokenExpired,
    this.refreshAccessToken,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                sendTimeout: const Duration(seconds: 15),
                headers: const {
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.uri.toString().startsWith(AppConfig.apiBaseUrl)) {
            var token = accessTokenProvider?.call();
            if (refreshAccessToken != null &&
                (isTokenExpired?.call() == true) &&
                options.extra['_skipAuthRefresh'] != true) {
              final fresh = await _ensureFreshToken();
              if (fresh != null && fresh.isNotEmpty) {
                token = fresh;
              }
            }
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final req = err.requestOptions;
          if (err.response?.statusCode == 401 &&
              req.uri.toString().startsWith(AppConfig.apiBaseUrl) &&
              req.extra['_retriedAuth'] != true &&
              refreshAccessToken != null) {
            final fresh = await _ensureFreshToken();
            if (fresh != null && fresh.isNotEmpty) {
              req.extra['_retriedAuth'] = true;
              req.extra['_skipAuthRefresh'] = true;
              req.headers['Authorization'] = 'Bearer $fresh';
              try {
                final retryRes = await _dio.fetch<dynamic>(req);
                return handler.resolve(retryRes);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              } catch (_) {}
            }
          }
          handler.next(err);
        },
      ),
    );
  }

  final Dio _dio;
  final AccessTokenProvider? accessTokenProvider;
  final TokenExpiredChecker? isTokenExpired;
  final AccessTokenRefresher? refreshAccessToken;
  Future<String?>? _refreshInFlight;

  bool get hasAuthToken => (accessTokenProvider?.call() ?? '').isNotEmpty;

  Future<String?> _ensureFreshToken() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    final refresher = refreshAccessToken;
    if (refresher == null) return Future.value(null);
    final future = refresher().whenComplete(() {
      _refreshInFlight = null;
    });
    _refreshInFlight = future;
    return future;
  }

  Dio get dio => _dio;

  Future<List<WorkSummary>> fetchBooks() async {
    final raw = await _getDecoded(AppConfig.booksJsonUrl);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(WorkSummary.fromJson)
        .toList(growable: false);
  }

  Future<List<SeriesModel>> fetchSeries() async {
    final raw = await _getDecoded(AppConfig.seriesJsonUrl);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SeriesModel.fromJson)
        .toList(growable: false);
  }

  Future<List<CreatorModel>> fetchCreators() async {
    final raw = await _getDecoded(AppConfig.creatorsJsonUrl);
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(CreatorModel.fromJson)
        .toList(growable: false);
  }

  Future<PreorderData> fetchPreorder() async {
    try {
      final raw = await _getDecoded(AppConfig.preorderJsonUrl);
      if (raw is Map<String, dynamic>) {
        return PreorderData.fromJson(raw);
      }
    } catch (_) {
      // Missing or unavailable preorder.json gracefully means no active preorder.
    }
    return PreorderData.empty;
  }

  Future<WorkDetail> fetchWorkDetail(String slug) async {
    final raw = await _getDecoded(AppConfig.workJsonUrl(slug));
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid work detail JSON payload');
    }
    return WorkDetail.fromJson(raw);
  }

  Future<Map<String, dynamic>> getApi(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final url = _apiUrl(path);
    final raw = await _getDecoded(url, queryParameters: queryParameters);
    if (raw is Map<String, dynamic>) return raw;
    return {'data': raw};
  }

  Future<Map<String, dynamic>> postApi(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    final response = await _dio.post<dynamic>(
      _apiUrl(path),
      data: data,
      queryParameters: queryParameters,
    );
    final decoded = _decode(response.data);
    if (decoded is Map<String, dynamic>) return decoded;
    return {'data': decoded};
  }

  Future<Map<String, dynamic>> deleteApi(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    final response = await _dio.delete<dynamic>(
      _apiUrl(path),
      data: data,
      queryParameters: queryParameters,
    );
    final decoded = _decode(response.data);
    if (decoded is Map<String, dynamic>) return decoded;
    return {'data': decoded};
  }

  String _apiUrl(String path) {
    final clean = path.startsWith('/') ? path.substring(1) : path;
    return '${AppConfig.apiBaseUrl}/$clean';
  }

  Future<dynamic> _getDecoded(
    String url, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final response = await _dio.get<dynamic>(
      url,
      queryParameters: queryParameters,
    );
    return _decode(response.data);
  }

  dynamic _decode(dynamic body) {
    if (body is String) {
      return jsonDecode(body);
    }
    return body;
  }
}
