import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../storage/token_storage.dart';
import 'api_exception.dart';
import 'api_interceptor.dart';

/// The app's single HTTP client.
///
/// Every feature service sends requests through [ApiClient.dio] inside
/// [ApiClient.guard]:
///
/// ```dart
/// Future<User> me() => ApiClient.guard(() async {
///   final response = await ApiClient.dio.get(ApiEndpoints.me);
///   return User.fromJson(response.data);
/// });
/// ```
///
/// No other code creates a [Dio] instance.
class ApiClient {
  ApiClient._();

  static Dio? _dio;
  static final _sessionExpired = StreamController<void>.broadcast();

  /// Fires when the refresh token is rejected and the user must log in again.
  static Stream<void> get sessionExpired => _sessionExpired.stream;

  static Dio get dio {
    final dio = _dio;
    if (dio == null) throw StateError('ApiClient.init() must be called before any request.');
    return dio;
  }

  /// Called once in `main()`.
  static void init({
    required String baseUrl,
    required TokenStorage storage,
    bool enableLogging = false,
  }) {
    _dio = create(
      baseUrl: baseUrl,
      storage: storage,
      enableLogging: enableLogging,
      onSessionExpired: () => _sessionExpired.add(null),
    );
  }

  /// Builds a configured [Dio]. Used by [init]; tests pass their own
  /// [adapter] to fake the server.
  @visibleForTesting
  static Dio create({
    required String baseUrl,
    required TokenStorage storage,
    required VoidCallback onSessionExpired,
    bool enableLogging = false,
    HttpClientAdapter? adapter,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        contentType: Headers.jsonContentType,
        responseType: ResponseType.json,
        headers: {'Accept': 'application/json'},
      ),
    );
    if (adapter != null) dio.httpClientAdapter = adapter;

    dio.interceptors.add(
      AuthInterceptor(dio: dio, storage: storage, onSessionExpired: onSessionExpired),
    );
    if (enableLogging) dio.interceptors.add(DevLogInterceptor());
    return dio;
  }

  /// Runs [request] and turns every failure into an [ApiException], including
  /// a response body that does not have the expected shape.
  static Future<T> guard<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on TypeError catch (e) {
      debugPrint('[API] unexpected response shape: $e');
      throw ApiException.badResponse();
    } on FormatException catch (e) {
      debugPrint('[API] unexpected response format: $e');
      throw ApiException.badResponse();
    }
  }
}
