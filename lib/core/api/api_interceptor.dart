import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../storage/token_storage.dart';
import 'api_endpoints.dart';

/// Attaches the access token and refreshes it once when a request gets 401.
///
/// * Only one refresh runs at a time; other failed requests wait for it.
/// * Refresh tokens rotate on the backend and the old one is blacklisted. The
///   background monitoring engine shares [TokenStorage] and may rotate the
///   token at the same moment, so a failed refresh is retried once with the
///   token now in storage if it has changed.
/// * If the session cannot be renewed, [onSessionExpired] is called and the
///   original 401 is passed on.
/// * A network failure while refreshing is passed on without ending the session.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._dio,
    required this._storage,
    required this._onSessionExpired,
  });

  /// Put `true` under this key in `Options.extra` for requests that must not
  /// carry a token or trigger a refresh (login, refresh).
  static const skipAuthKey = 'skipAuth';
  static const _retriedKey = 'authRetried';

  final Dio _dio;
  final TokenStorage _storage;
  final VoidCallback _onSessionExpired;

  Future<String?>? _refreshing;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[skipAuthKey] != true) {
      final token = await _storage.readAccessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final canRenew = err.response?.statusCode == 401 &&
        options.extra[skipAuthKey] != true &&
        options.extra[_retriedKey] != true;
    if (!canRenew || await _storage.readRefreshToken() == null) {
      return handler.next(err);
    }

    final String? token;
    try {
      token = await _validAccessToken(usedHeader: options.headers['Authorization'] as String?);
    } on DioException catch (refreshError) {
      // Could not reach the server to refresh. Keep the session.
      return handler.next(refreshError);
    }

    if (token == null) {
      _onSessionExpired();
      return handler.next(err);
    }

    options.extra[_retriedKey] = true;
    options.headers['Authorization'] = 'Bearer $token';
    try {
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  /// A token to retry with, or `null` when the session cannot be renewed.
  Future<String?> _validAccessToken({String? usedHeader}) async {
    // Another request may already have refreshed while this one was in flight.
    final current = await _storage.readAccessToken();
    if (current != null && 'Bearer $current' != usedHeader) return current;

    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _refresh() async {
    final refresh = await _storage.readRefreshToken();
    if (refresh == null) return null;

    final access = await _requestNewTokens(refresh);
    if (access != null) return access;

    // The background engine may have rotated the token meanwhile.
    final latest = await _storage.readRefreshToken();
    if (latest != null && latest != refresh) return _requestNewTokens(latest);
    return null;
  }

  /// Returns the new access token, or `null` if the refresh token was rejected.
  /// Throws [DioException] for network failures.
  Future<String?> _requestNewTokens(String refresh) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.refresh,
        data: {'refresh': refresh},
        options: Options(extra: {skipAuthKey: true}),
      );
      final data = response.data;
      final access = data?['access'];
      final newRefresh = data?['refresh'];
      if (access is! String || newRefresh is! String) return null;
      await _storage.saveTokens(access: access, refresh: newRefresh);
      return access;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) return null;
      rethrow;
    }
  }
}

/// Development-only request log. Prints method, URL, status and timing; never
/// headers or bodies, so tokens and passwords stay out of the log.
class DevLogInterceptor extends Interceptor {
  static const _startKey = 'logStartedAt';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now();
    debugPrint('[API] → ${options.method} ${options.uri}');
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final options = response.requestOptions;
    debugPrint('[API] ← ${response.statusCode} ${options.method} ${options.uri} ${_elapsed(options)}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final data = err.response?.data;
    final code = data is Map && data['error'] is Map ? ' ${(data['error'] as Map)['code']}' : '';
    debugPrint(
      '[API] ✕ ${err.response?.statusCode ?? err.type.name}$code ${options.method} ${options.uri} ${_elapsed(options)}',
    );
    handler.next(err);
  }

  String _elapsed(RequestOptions options) {
    final started = options.extra[_startKey];
    if (started is! DateTime) return '';
    return '(${DateTime.now().difference(started).inMilliseconds} ms)';
  }
}
