import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/api_endpoints.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/api_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

const _protected = '/protected/';

void main() {
  late InMemoryTokenStorage storage;
  late int sessionExpiredCount;

  /// Refresh token the fake server accepts, and the pair it hands back.
  var validRefresh = 'r1';
  var acceptedAccess = 'a2';

  Dio buildDio(FakeAdapter adapter) => ApiClient.create(
        baseUrl: 'http://test/api',
        storage: storage,
        onSessionExpired: () => sessionExpiredCount++,
        adapter: adapter,
      );

  FakeReply server(RequestOptions options) {
    if (options.path == ApiEndpoints.refresh) {
      final sent = (options.data as Map)['refresh'];
      return sent == validRefresh
          ? const FakeReply(200, {'access': 'a2', 'refresh': 'r2'})
          : FakeReply(401, errorBody(ApiErrorCode.invalidToken));
    }
    return options.headers['Authorization'] == 'Bearer $acceptedAccess'
        ? const FakeReply(200, {'ok': true})
        : FakeReply(401, errorBody(ApiErrorCode.notAuthenticated));
  }

  setUp(() {
    storage = InMemoryTokenStorage(access: 'a1', refresh: 'r1');
    sessionExpiredCount = 0;
    validRefresh = 'r1';
    acceptedAccess = 'a2';
  });

  test('attaches the stored access token', () async {
    acceptedAccess = 'a1';
    final adapter = FakeAdapter(server);

    final response = await buildDio(adapter).get<dynamic>(_protected);

    expect(response.statusCode, 200);
    expect(adapter.requests.single.headers['Authorization'], 'Bearer a1');
  });

  test('on 401 refreshes once, stores the new pair and retries', () async {
    final adapter = FakeAdapter(server);

    final response = await buildDio(adapter).get<dynamic>(_protected);

    expect(response.statusCode, 200);
    expect(adapter.countFor(ApiEndpoints.refresh), 1);
    expect(adapter.countFor(_protected), 2);
    expect(storage.access, 'a2');
    expect(storage.refresh, 'r2');
    expect(sessionExpiredCount, 0);
  });

  test('concurrent 401s share a single refresh', () async {
    final adapter = FakeAdapter(server);
    final dio = buildDio(adapter);

    final responses = await Future.wait([
      dio.get<dynamic>(_protected),
      dio.get<dynamic>(_protected),
      dio.get<dynamic>(_protected),
    ]);

    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(adapter.countFor(ApiEndpoints.refresh), 1);
  });

  test('rejected refresh token ends the session and passes the 401 on', () async {
    validRefresh = 'something-else';
    final adapter = FakeAdapter(server);

    final error = await ApiClient.guard(() => buildDio(adapter).get<dynamic>(_protected))
        .then<ApiException?>((_) => null, onError: (Object e) => e as ApiException);

    expect(error?.statusCode, 401);
    expect(sessionExpiredCount, 1);
  });

  test('retries with a token another engine rotated meanwhile', () async {
    // The stored r1 is already blacklisted; while our refresh is in flight the
    // background engine stores the live token r9.
    validRefresh = 'r9';
    final adapter = FakeAdapter((options) {
      if (options.path == ApiEndpoints.refresh && (options.data as Map)['refresh'] == 'r1') {
        storage.refresh = 'r9';
      }
      return server(options);
    });

    final response = await buildDio(adapter).get<dynamic>(_protected);

    expect(response.statusCode, 200);
    expect(adapter.countFor(ApiEndpoints.refresh), 2);
    expect(sessionExpiredCount, 0);
  });

  test('a network failure while refreshing keeps the session', () async {
    final adapter = FakeAdapter((options) {
      if (options.path == ApiEndpoints.refresh) return const FakeReply.offline();
      return server(options);
    });

    final error = await ApiClient.guard(() => buildDio(adapter).get<dynamic>(_protected))
        .then<ApiException?>((_) => null, onError: (Object e) => e as ApiException);

    expect(error?.code, ApiErrorCode.network);
    expect(sessionExpiredCount, 0);
    expect(storage.refresh, 'r1');
  });

  test('requests marked skipAuth never trigger a refresh', () async {
    final adapter = FakeAdapter((_) => FakeReply(401, errorBody(ApiErrorCode.invalidCredentials)));

    await expectLater(
      buildDio(adapter).post<dynamic>(
        ApiEndpoints.login,
        data: {'username': 'x', 'password': 'y'},
        options: Options(extra: {AuthInterceptor.skipAuthKey: true}),
      ),
      throwsA(isA<DioException>()),
    );
    expect(adapter.countFor(ApiEndpoints.refresh), 0);
    expect(adapter.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('without a stored session a 401 is passed on quietly', () async {
    storage = InMemoryTokenStorage();
    final adapter = FakeAdapter(server);

    await expectLater(buildDio(adapter).get<dynamic>(_protected), throwsA(isA<DioException>()));
    expect(adapter.countFor(ApiEndpoints.refresh), 0);
    expect(sessionExpiredCount, 0);
  });
}
