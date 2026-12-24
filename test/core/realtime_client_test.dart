import 'dart:async';
import 'dart:convert';

import 'package:app/core/realtime/realtime_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../helpers/fakes.dart';

/// A socket the test drives: what the client sent, and server messages.
class FakeSocket implements WebSocketChannel {
  final incoming = StreamController<dynamic>();
  final sent = <Map<String, dynamic>>[];
  int? code;
  late final FakeSink _sink = FakeSink(this);

  void serverSends(Map<String, Object?> message) => incoming.add(jsonEncode(message));

  Future<void> serverCloses([int? closeCode]) async {
    code = closeCode;
    await incoming.close();
  }

  List<String?> get sentTypes => [for (final m in sent) m['type'] as String?];

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  Future<void> get ready => Future.value();

  @override
  int? get closeCode => code;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSink implements WebSocketSink {
  FakeSink(this.socket);
  final FakeSocket socket;
  bool closed = false;

  @override
  void add(dynamic data) => socket.sent.add(jsonDecode(data as String) as Map<String, dynamic>);

  @override
  Future<void> close([int? closeCode, String? closeReason]) async => closed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late InMemoryTokenStorage storage;
  late List<FakeSocket> sockets;
  late List<bool> refreshAnswers;
  late int refreshCalls;

  const callId = '0b6f3c1e-2d55-4d8e-9a39-5b1f4d1d7a10';
  final details = {
    'type': 'caller_details',
    'call_id': callId,
    'status': 'EXISTING_USER',
    'phone': '+919811112222',
    'customer': {'id': 30, 'name': 'Priya Nair'},
  };

  setUp(() {
    storage = InMemoryTokenStorage(access: 'access-1', refresh: 'r');
    sockets = [];
    refreshAnswers = [true];
    refreshCalls = 0;
  });

  RealtimeClient client({Duration ping = const Duration(hours: 1)}) => RealtimeClient(
        uri: Uri.parse('ws://10.0.2.2:8000/ws/calls/'),
        storage: storage,
        refreshSession: () async {
          refreshCalls++;
          return refreshAnswers.isEmpty ? true : refreshAnswers.removeAt(0);
        },
        connect: (uri) {
          final socket = FakeSocket();
          sockets.add(socket);
          return socket;
        },
        pingEvery: ping,
        reconnectDelays: const [Duration(milliseconds: 10)],
      );

  Future<void> settle([Duration wait = Duration.zero]) async {
    await Future<void>.delayed(wait);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<RealtimeClient> connected({Duration ping = const Duration(hours: 1)}) async {
    final c = client(ping: ping)..start();
    await settle();
    sockets.last.serverSends({'type': 'auth_ok'});
    await settle();
    return c;
  }

  test('authenticates with the stored token in the first message, then pings', () async {
    final c = await connected(ping: const Duration(milliseconds: 20));
    expect(sockets.single.sent.first, {'type': 'auth', 'token': 'access-1'});
    expect(c.isConnected, isTrue);
    await settle(const Duration(milliseconds: 50));
    expect(sockets.single.sentTypes, contains('ping'));
    await c.stop();
  });

  test('nobody signed in: no connection', () async {
    storage = InMemoryTokenStorage();
    client().start();
    await settle();
    expect(sockets, isEmpty);
  });

  test('details pushed before anyone asked are returned at once', () async {
    final c = await connected();
    sockets.single.serverSends(details);
    await settle();
    expect(await c.callerDetails(callId), details);
    expect(sockets.single.sentTypes, isNot(contains('caller_details')));
    await c.stop();
  });

  test('asking sends a request and waits for the reply', () async {
    final c = await connected();
    final future = c.callerDetails(callId);
    await settle();
    expect(sockets.single.sent.last, {'type': 'caller_details', 'call_id': callId});
    sockets.single.serverSends(details);
    expect(await future, details);
    await c.stop();
  });

  test('not connected, not found, or too slow: null', () async {
    expect(await client().callerDetails(callId), isNull);

    final c = await connected();
    final notFound = c.callerDetails(callId);
    await settle();
    sockets.single.serverSends({'type': 'error', 'code': 'NOT_FOUND', 'call_id': callId});
    expect(await notFound, isNull);
    expect(await c.callerDetails(callId, timeout: const Duration(milliseconds: 20)), isNull);
    await c.stop();
  });

  test('a dropped socket reconnects', () async {
    final c = await connected();
    await sockets.single.serverCloses(1006);
    await settle(const Duration(milliseconds: 30));
    expect(sockets.length, 2);
    expect(refreshCalls, 0);
    await c.stop();
  });

  test('4401: refreshes the session and reconnects with the new token', () async {
    final c = await connected();
    // The refresh writes a new token into the stored session.
    await storage.saveTokens(access: 'access-2', refresh: 'r2');
    await sockets.single.serverCloses(4401);
    await settle(const Duration(milliseconds: 30));
    expect(refreshCalls, 1);
    expect(sockets.length, 2);
    expect(sockets.last.sent.first, {'type': 'auth', 'token': 'access-2'});
    await c.stop();
  });

  test('4401 after the session ended: stops for good', () async {
    refreshAnswers = [false];
    final c = await connected();
    await sockets.single.serverCloses(4401);
    await settle(const Duration(milliseconds: 30));
    expect(sockets.length, 1);
    expect(c.isConnected, isFalse);
  });

  test('reauth sends a new token only when it changed', () async {
    final c = await connected();
    await c.reauth();
    expect(sockets.single.sentTypes.where((t) => t == 'auth').length, 1);
    await storage.saveTokens(access: 'access-2', refresh: 'r2');
    await c.reauth();
    expect(sockets.single.sent.last, {'type': 'auth', 'token': 'access-2'});
    await c.stop();
  });

  test('stop closes the socket and answers waiting callers with null', () async {
    final c = await connected();
    final waiting = c.callerDetails(callId, timeout: const Duration(seconds: 5));
    await c.stop();
    expect(await waiting, isNull);
    expect((sockets.single.sink as FakeSink).closed, isTrue);
  });
}
