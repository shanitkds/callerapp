import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../storage/token_storage.dart';

/// Opens the WebSocket to [uri]; replaced in tests.
typedef SocketConnector = WebSocketChannel Function(Uri uri);

/// The live connection to the backend (`ws/calls/`, see
/// `backend/calls/consumers.py`), used by the background monitor.
///
/// * Authenticates with the stored JWT access token in its first message.
/// * Pings every [pingEvery] and reconnects after a drop, waiting longer
///   each time ([reconnectDelays]).
/// * Closed with 4401 (token expired or refused): asks [refreshSession] for
///   a fresh token and reconnects; stops for good if the session has ended.
/// * [callerDetails] waits for the caller's details for one call, whether the
///   server pushed them (after `/answer/`) or answers a request.
class RealtimeClient {
  RealtimeClient({
    required this.uri,
    required this.storage,
    required this.refreshSession,
    SocketConnector? connect,
    this.pingEvery = const Duration(seconds: 25),
    this.reconnectDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
  }) : _connect = connect ?? WebSocketChannel.connect;

  static const closeUnauthorized = 4401;

  final Uri uri;
  final TokenStorage storage;

  /// Refreshes the stored tokens; `false` when the session has ended.
  final Future<bool> Function() refreshSession;
  final Duration pingEvery;
  final List<Duration> reconnectDelays;
  final SocketConnector _connect;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _attempt = 0;
  bool _running = false;
  bool _authed = false;
  String? _sentToken;

  /// Details pushed before anyone asked, by call id (kept briefly).
  final _received = <String, ({Map<String, dynamic> payload, DateTime at})>{};
  final _waiting = <String, List<Completer<Map<String, dynamic>?>>>{};

  /// Authenticated and ready.
  bool get isConnected => _authed;

  void start() {
    if (_running) return;
    _running = true;
    unawaited(_open());
  }

  Future<void> stop() async {
    _running = false;
    _reconnectTimer?.cancel();
    _closeSocket();
    for (final waiters in _waiting.values) {
      for (final c in waiters) {
        if (!c.isCompleted) c.complete(null);
      }
    }
    _waiting.clear();
  }

  /// Sends the current access token again if it changed (e.g. after the
  /// HTTP client refreshed it), so the socket doesn't expire mid-call.
  Future<void> reauth() async {
    if (!_authed) return;
    final token = await storage.readAccessToken();
    if (token != null && token != _sentToken) _send({'type': 'auth', 'token': token}, token: token);
  }

  /// The caller's details for [callId]: a push already received, or one
  /// that arrives within [timeout] (a request is sent too). `null` when the
  /// socket is down, the call isn't found, or nothing came in time.
  Future<Map<String, dynamic>?> callerDetails(String callId, {Duration timeout = const Duration(seconds: 3)}) {
    _forgetOld();
    final ready = _received.remove(callId);
    if (ready != null) return Future.value(ready.payload);
    if (!_authed) return Future.value(null);
    final completer = Completer<Map<String, dynamic>?>();
    _waiting.putIfAbsent(callId, () => []).add(completer);
    _send({'type': 'caller_details', 'call_id': callId});
    return completer.future.timeout(timeout, onTimeout: () {
      _waiting[callId]?.remove(completer);
      return null;
    });
  }

  Future<void> _open() async {
    if (!_running) return;
    final token = await storage.readAccessToken();
    if (token == null) {
      await stop(); // nobody is signed in
      return;
    }
    try {
      final channel = _connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(_onMessage, onDone: () => _onClosed(channel), onError: (Object _) {});
      await channel.ready;
      _send({'type': 'auth', 'token': token}, token: token);
    } catch (e) {
      debugPrint('[Realtime] connect failed: $e');
      _closeSocket();
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    final Map<String, dynamic> message;
    try {
      message = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (message['type']) {
      case 'auth_ok':
        _authed = true;
        _attempt = 0;
        _pingTimer ??= Timer.periodic(pingEvery, (_) => _send({'type': 'ping'}));
      case 'caller_details':
        final callId = message['call_id'] as String?;
        if (callId == null) return;
        final waiters = _waiting.remove(callId);
        if (waiters == null || waiters.isEmpty) {
          _received[callId] = (payload: message, at: DateTime.now());
        } else {
          for (final c in waiters) {
            if (!c.isCompleted) c.complete(message);
          }
        }
      case 'error':
        final callId = message['call_id'] as String?;
        if (callId != null) {
          for (final c in _waiting.remove(callId) ?? const <Completer<Map<String, dynamic>?>>[]) {
            if (!c.isCompleted) c.complete(null);
          }
        }
    }
  }

  Future<void> _onClosed(WebSocketChannel channel) async {
    if (!identical(channel, _channel)) return; // an older socket
    final code = channel.closeCode;
    _closeSocket();
    if (!_running) return;
    if (code == closeUnauthorized) {
      if (!await refreshSession()) {
        debugPrint('[Realtime] session ended; live connection stopped');
        await stop();
        return;
      }
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_running) return;
    final delay = reconnectDelays[_attempt.clamp(0, reconnectDelays.length - 1)];
    _attempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () => unawaited(_open()));
  }

  void _send(Map<String, Object?> message, {String? token}) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.sink.add(jsonEncode(message));
      if (token != null) _sentToken = token;
    } catch (_) {
      // The socket is closing; the reconnect handles it.
    }
  }

  void _closeSocket() {
    _authed = false;
    _pingTimer?.cancel();
    _pingTimer = null;
    _sub?.cancel();
    _sub = null;
    final channel = _channel;
    _channel = null;
    if (channel != null) unawaited(channel.sink.close().catchError((Object _) {}));
  }

  void _forgetOld() {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 2));
    _received.removeWhere((_, v) => v.at.isBefore(cutoff));
  }
}
