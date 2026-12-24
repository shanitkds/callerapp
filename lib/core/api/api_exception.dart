import 'dart:io';

import 'package:dio/dio.dart';

/// Error codes the app reacts to.
///
/// Server codes come from the backend envelope
/// `{"error": {"code", "message", "details"}}` (backend/core/exceptions.py).
/// The app-side codes describe failures that never reached the server.
class ApiErrorCode {
  ApiErrorCode._();

  // Server
  static const validation = 'VALIDATION_ERROR';
  static const invalidCredentials = 'INVALID_CREDENTIALS';
  static const accountDisabled = 'ACCOUNT_DISABLED';
  static const invalidToken = 'INVALID_TOKEN';
  static const notAuthenticated = 'NOT_AUTHENTICATED';
  static const permissionDenied = 'PERMISSION_DENIED';
  static const notFound = 'NOT_FOUND';
  static const invalidPhone = 'INVALID_PHONE';
  static const phoneAlreadyExists = 'PHONE_ALREADY_EXISTS';
  static const leadModified = 'LEAD_MODIFIED';
  static const invalidCallTransition = 'INVALID_CALL_TRANSITION';
  static const pipelineInUse = 'PIPELINE_IN_USE';
  static const defaultPipeline = 'DEFAULT_PIPELINE';
  static const throttled = 'THROTTLED';
  static const serverError = 'SERVER_ERROR';

  // App side
  static const network = 'NETWORK_ERROR';
  static const timeout = 'TIMEOUT';
  static const cancelled = 'CANCELLED';
  static const badResponse = 'BAD_RESPONSE';
  static const unknown = 'UNKNOWN';
}

/// The one error type that services throw. Screens and providers never see
/// a [DioException].
class ApiException implements Exception {
  ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    Map<String, dynamic>? details,
  })  : details = details ?? const {},
        fieldErrors = _flattenFieldErrors(details ?? const {});

  /// Maps any Dio failure to an [ApiException].
  factory ApiException.fromDio(DioException error) {
    final inner = error.error;
    if (inner is ApiException) return inner;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException(
          code: ApiErrorCode.timeout,
          message: 'The server took too long to respond. Check your connection and try again.',
        );
      case DioExceptionType.connectionError:
        return _networkError();
      case DioExceptionType.cancel:
        return ApiException(code: ApiErrorCode.cancelled, message: 'The request was cancelled.');
      case DioExceptionType.badCertificate:
        return ApiException(
          code: ApiErrorCode.network,
          message: 'The server certificate is not trusted.',
        );
      case DioExceptionType.badResponse:
        return _fromResponse(error.response);
      case DioExceptionType.unknown:
        if (inner is SocketException || inner is HttpException) return _networkError();
        return ApiException(
          code: ApiErrorCode.unknown,
          message: 'Something went wrong. Please try again.',
        );
    }
  }

  /// The response body had an unexpected shape.
  factory ApiException.badResponse() => ApiException(
        code: ApiErrorCode.badResponse,
        message: 'The server sent an unexpected response.',
      );

  final String code;
  final String message;
  final int? statusCode;

  /// Raw `details` from the error envelope (e.g. matching leads for
  /// PHONE_ALREADY_EXISTS).
  final Map<String, dynamic> details;

  /// For VALIDATION_ERROR: one message per field. Nested serializer fields use
  /// dotted names, e.g. `new_lead.name`. Errors that belong to no single field
  /// are under `non_field_errors`.
  final Map<String, String> fieldErrors;

  /// The request never got an answer from the server.
  bool get isNetworkError => code == ApiErrorCode.network || code == ApiErrorCode.timeout;

  bool get isValidationError => code == ApiErrorCode.validation;

  String? fieldError(String field) => fieldErrors[field];

  @override
  String toString() => 'ApiException($code, $statusCode): $message';

  static ApiException _networkError() => ApiException(
        code: ApiErrorCode.network,
        message: "Can't reach the server. Check your internet connection and try again.",
      );

  static ApiException _fromResponse(Response<dynamic>? response) {
    final status = response?.statusCode;
    final data = response?.data;
    if (data is Map && data['error'] is Map) {
      final error = data['error'] as Map;
      final details = error['details'];
      return ApiException(
        code: (error['code'] as String?) ?? ApiErrorCode.unknown,
        message: (error['message'] as String?) ?? 'The request could not be completed.',
        statusCode: status,
        details: details is Map ? Map<String, dynamic>.from(details) : null,
      );
    }
    // Not our envelope: a proxy error page, a crash before Django, etc.
    return ApiException(
      code: status != null && status >= 500 ? ApiErrorCode.serverError : ApiErrorCode.unknown,
      message: status != null && status >= 500
          ? 'The server had a problem ($status). Please try again later.'
          : 'The request could not be completed${status == null ? '' : ' ($status)'}.',
      statusCode: status,
    );
  }

  static Map<String, String> _flattenFieldErrors(Map<String, dynamic> details, [String prefix = '']) {
    final result = <String, String>{};
    details.forEach((key, value) {
      final name = prefix.isEmpty ? key : '$prefix.$key';
      if (value is String) {
        result[name] = value;
      } else if (value is List && value.isNotEmpty) {
        if (value.every((item) => item is String)) {
          result[name] = value.join(' ');
        } else if (value.first is Map) {
          result.addAll(_flattenFieldErrors(Map<String, dynamic>.from(value.first as Map), name));
        }
      } else if (value is Map) {
        result.addAll(_flattenFieldErrors(Map<String, dynamic>.from(value), name));
      }
    });
    return result;
  }
}
