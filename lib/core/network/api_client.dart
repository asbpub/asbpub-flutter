import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/creator_model.dart';
import '../models/preorder_model.dart';
import '../models/series_model.dart';
import '../models/work_detail.dart';
import '../models/work_summary.dart';

typedef AccessTokenProvider = String? Function();

/// Typed HTTP client for Asb Publishing static JSON feeds and `/api/*` Worker endpoints.
class AsbApiClient {
  AsbApiClient({
    Dio? dio,
    this.accessTokenProvider,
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
        onRequest: (options, handler) {
          final token = accessTokenProvider?.call();
          if (token != null &&
              token.isNotEmpty &&
              options.uri.toString().startsWith(AppConfig.apiBaseUrl)) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final AccessTokenProvider? accessTokenProvider;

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
