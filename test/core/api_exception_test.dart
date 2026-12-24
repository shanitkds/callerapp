import 'package:app/core/api/api_exception.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

DioException _badResponse(int status, Object? data) {
  final options = RequestOptions(path: '/x/');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(requestOptions: options, statusCode: status, data: data),
  );
}

void main() {
  test('reads the backend error envelope', () {
    final e = ApiException.fromDio(
      _badResponse(409, errorBody('PHONE_ALREADY_EXISTS', 'Exists.', {
        'matches': [
          {'id': 3, 'name': 'Asha'},
        ],
      })),
    );

    expect(e.code, ApiErrorCode.phoneAlreadyExists);
    expect(e.message, 'Exists.');
    expect(e.statusCode, 409);
    expect(e.details['matches'], isA<List<dynamic>>());
    expect(e.isNetworkError, isFalse);
  });

  test('flattens validation errors per field, including nested ones', () {
    final e = ApiException.fromDio(
      _badResponse(400, errorBody(ApiErrorCode.validation, 'Invalid input.', {
        'email': ['This email is already used.'],
        'new_lead': {
          'name': ['This field is required.'],
        },
        'non_field_errors': ['Send either lead_id or new_lead.'],
      })),
    );

    expect(e.isValidationError, isTrue);
    expect(e.fieldError('email'), 'This email is already used.');
    expect(e.fieldError('new_lead.name'), 'This field is required.');
    expect(e.fieldError('non_field_errors'), 'Send either lead_id or new_lead.');
  });

  test('a non-envelope 5xx becomes SERVER_ERROR', () {
    final e = ApiException.fromDio(_badResponse(502, '<html>Bad gateway</html>'));

    expect(e.code, ApiErrorCode.serverError);
    expect(e.statusCode, 502);
  });

  test('connection failures are network errors', () {
    final options = RequestOptions(path: '/x/');

    final offline = ApiException.fromDio(
      DioException.connectionError(requestOptions: options, reason: 'offline'),
    );
    final timeout = ApiException.fromDio(
      DioException.receiveTimeout(timeout: const Duration(seconds: 1), requestOptions: options),
    );

    expect(offline.code, ApiErrorCode.network);
    expect(offline.isNetworkError, isTrue);
    expect(timeout.code, ApiErrorCode.timeout);
    expect(timeout.isNetworkError, isTrue);
  });
}
