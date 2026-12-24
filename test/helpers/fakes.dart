import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/storage/token_storage.dart';
import 'package:app/features/monitoring/services/call_event_outbox.dart';
import 'package:dio/dio.dart';

/// [TokenStorage] kept in memory instead of the Android Keystore.
class InMemoryTokenStorage extends TokenStorage {
  InMemoryTokenStorage({this.access, this.refresh});

  String? access;
  String? refresh;
  Map<String, dynamic>? user;

  @override
  Future<String?> readAccessToken() async => access;

  @override
  Future<String?> readRefreshToken() async => refresh;

  @override
  Future<void> saveTokens({required String access, required String refresh}) async {
    this.refresh = refresh;
    this.access = access;
  }

  @override
  Future<Map<String, dynamic>?> readUserJson() async => user;

  @override
  Future<void> saveUserJson(Map<String, dynamic> json) async => user = json;

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
    user = null;
  }
}

/// What the fake server answers.
class FakeReply {
  const FakeReply(this.status, [this.body]);

  /// The request fails as if the device were offline.
  const FakeReply.offline()
      : status = 0,
        body = null;

  final int status;
  final Object? body;

  bool get isOffline => status == 0;
}

/// A fake backend: [handler] decides the reply for each request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final FakeReply Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  int countFor(String path) => requests.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    // Yield so concurrent requests really overlap.
    await Future<void>.delayed(Duration.zero);
    final reply = handler(options);
    if (reply.isOffline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    return ResponseBody.fromString(
      jsonEncode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The backend's error envelope.
Map<String, dynamic> errorBody(String code, [String message = 'error', Object? details]) => {
      'error': {'code': code, 'message': message, 'details': details ?? {}},
    };

/// [CallEventOutbox] in memory instead of SQLite.
class InMemoryCallEventOutbox implements CallEventOutbox {
  final items = <OutboxItem>[];
  int _nextId = 1;

  @override
  Future<void> add(OutboxItem item) async => items.add(OutboxItem(
        id: _nextId++,
        userId: item.userId,
        callId: item.callId,
        kind: item.kind,
        payload: item.payload,
        createdAt: item.createdAt,
      ));

  @override
  Future<List<OutboxItem>> pending({int limit = 50}) async => items.take(limit).toList();

  @override
  Future<void> remove(int id) async => items.removeWhere((i) => i.id == id);

  @override
  Future<void> markFailed(int id, String error) async {
    final index = items.indexWhere((i) => i.id == id);
    if (index < 0) return;
    final old = items[index];
    items[index] = OutboxItem(
      id: old.id,
      userId: old.userId,
      callId: old.callId,
      kind: old.kind,
      payload: old.payload,
      createdAt: old.createdAt,
      attempts: old.attempts + 1,
      lastError: error,
    );
  }

  @override
  Future<int> count() async => items.length;

  @override
  Future<void> clear() async => items.clear();
}