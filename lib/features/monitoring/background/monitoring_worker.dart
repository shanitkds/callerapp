import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/storage/token_storage.dart';
import '../../leads/models/caller_lookup.dart';
import '../models/monitoring_event.dart';
import '../services/call_event_api.dart';
import '../services/call_event_outbox.dart';
import 'monitoring_host.dart';

/// Runs in the background engine while monitoring is on: turns native call
/// events into backend calls (`/calls/start|answer|end/`).
///
/// * Every event goes into the outbox first, then the outbox is sent in
///   order. If the phone is offline or the server is down, sending stops and
///   is retried later with a growing delay. Nothing is lost while the
///   monitor keeps running.
/// * A request the server refuses for good (e.g. a validation error) is
///   dropped and reported, so it can't block the calls after it.
/// * A call that starts ringing without a number waits up to
///   [numberGrace] for one, because the number may arrive just after.
/// * If nobody is signed in, or the session ends, monitoring is switched off.
/// * Reports `caller_identified` after the start and `form_pending` after the
///   end; the native side turns these into the caller-ID card or
///   notification and the "complete the call record" notification.
/// * After the answer, reports `caller_details` (the customer's full details
///   for the popup over the call): pushed by the server over the WebSocket
///   ([realtime]), or fetched over HTTP when nothing arrives in
///   [detailsTimeout].
class MonitoringWorker {
  MonitoringWorker({
    required this.storage,
    required this.outbox,
    required this.api,
    required this.host,
    this.realtime,
    this.numberGrace = const Duration(seconds: 3),
    this.detailsTimeout = const Duration(seconds: 3),
    this.retryDelays = const [
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ],
  });

  final TokenStorage storage;
  final CallEventOutbox outbox;
  final CallEventApi api;
  final MonitoringHost host;
  final RealtimeClient? realtime;
  final Duration numberGrace;
  final Duration detailsTimeout;

  /// An answer sent later than this (from the offline queue) is no longer a
  /// live call: no popup.
  static const liveCallWindow = Duration(minutes: 2);
  final List<Duration> retryDelays;

  static const _batch = 50;

  /// Calls ringing without a number yet, by call id.
  final _waitingForNumber = <String, ({MonitoringEvent event, Timer timer})>{};

  /// Who is on the call, from the start's lookup, for the post-call notification.
  final _callers = <String, ({String? number, String? name, String callType})>{};

  /// Events are handled one at a time, in arrival order.
  Future<void> _queue = Future.value();

  bool _flushing = false;
  bool _flushAgain = false;
  bool _stopped = false;
  Timer? _retryTimer;
  int _retryStep = 0;

  Future<void> start() async {
    host.onEvent = handle;
    if (await _userId() == null) {
      await _stop('Monitoring stopped: nobody is signed in.');
      return;
    }
    await host.ready();
    realtime?.start();
    unawaited(flush());
  }

  /// Takes one native event (also called directly in tests).
  void handle(MonitoringEvent event) {
    _queue = _queue.then((_) => _handle(event)).catchError((Object e) {
      debugPrint('[Monitor] could not queue ${event.type}: $e');
    });
  }

  /// Resolves when every event received so far has been queued.
  @visibleForTesting
  Future<void> get idle => _queue;

  Future<void> _handle(MonitoringEvent event) async {
    final callId = event.callId;
    if (callId == null || _stopped) return;
    switch (event.type) {
      case 'call_started':
        if (event.number == null) {
          _waitingForNumber[callId] = (
            event: event,
            timer: Timer(numberGrace, () => handle(MonitoringEvent(type: '_number_timeout', at: event.at, callId: callId))),
          );
          return;
        }
        await _queueStart(event);
      case 'number_updated':
        final waiting = _waitingForNumber.remove(callId);
        if (waiting == null) return; // already sent; the server keeps the first number
        waiting.timer.cancel();
        await _queueStart(waiting.event.withNumber(event.number, event.numberSource));
      case '_number_timeout':
        await _releaseStart(callId);
      case 'call_answered':
        await _releaseStart(callId);
        await _add(callId, 'answer', {'call_answered_at': _iso(event.at)});
      case 'call_ended':
        await _releaseStart(callId);
        await _add(callId, 'end', {
          'call_ended_at': _iso(event.endedAt ?? event.at),
          'outcome': event.outcome ?? 'MISSED',
          if (event.outcome == 'ANSWERED' && event.duration != null) 'duration': event.duration,
        });
      default:
        return;
    }
    unawaited(flush());
  }

  /// Sends a call still waiting for its number, without one.
  Future<void> _releaseStart(String callId) async {
    final waiting = _waitingForNumber.remove(callId);
    if (waiting == null) return;
    waiting.timer.cancel();
    await _queueStart(waiting.event);
  }

  Future<void> _queueStart(MonitoringEvent event) => _add(event.callId!, 'start', {
        'unique_call_id': event.callId,
        'phone_number': event.number,
        'call_started_at': _iso(event.startedAt ?? event.at),
        'call_type': event.callType == 'OUTGOING' ? 'OUTGOING' : 'INCOMING',
      });

  Future<void> _add(String callId, String kind, Map<String, dynamic> payload) async {
    final userId = await _userId();
    if (userId == null) {
      await _stop('Monitoring stopped: nobody is signed in.');
      return;
    }
    await outbox.add(OutboxItem(
      userId: userId,
      callId: callId,
      kind: kind,
      payload: payload,
      createdAt: DateTime.now(),
    ));
  }

  /// Sends the outbox in order. Safe to call at any time.
  Future<void> flush() async {
    if (_stopped) return;
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
        final userId = await _userId();
        final items = await outbox.pending(limit: _batch);
        for (final item in items) {
          if (item.userId != userId) {
            // Left from another account: never send it with this login.
            await outbox.remove(item.id!);
            continue;
          }
          if (!await _send(item)) {
            if (!_stopped) _scheduleRetry();
            return;
          }
        }
        if (items.length == _batch) _flushAgain = true;
      } while (_flushAgain && !_stopped);
      _retryTimer?.cancel();
      _retryStep = 0;
      await host.report('sync_status', {'pending': 0});
    } finally {
      _flushing = false;
    }
  }

  /// `true` when the item is done (sent or dropped), `false` to retry later.
  Future<bool> _send(OutboxItem item) async {
    try {
      switch (item.kind) {
        case 'start':
          final lookup = await api.start(item.payload);
          final fields = _lookupFields(item, lookup);
          _rememberCaller(item.callId, fields);
          await host.report('caller_identified', fields);
          // The HTTP call may have refreshed the token: keep the socket valid.
          unawaited(realtime?.reauth());
          // Outgoing calls have no separate "answered" event on Android, so
          // load full customer details (or shared-number matches) while dialing.
          if (item.payload['call_type'] == 'OUTGOING' &&
              lookup.status != LookupStatus.newUser &&
              DateTime.now().difference(item.createdAt) < liveCallWindow) {
            unawaited(_reportCallerDetails(item.callId, callType: 'OUTGOING', preferHttp: true));
          }
        case 'answer':
          await api.answer(item.callId, item.payload);
          if (DateTime.now().difference(item.createdAt) < liveCallWindow) {
            unawaited(_reportCallerDetails(item.callId));
          }
        case 'end':
          final status = await api.end(item.callId, item.payload);
          final caller = _callers.remove(item.callId);
          if (status == 'FORM_PENDING') {
            await host.report('form_pending', {
              'callId': item.callId,
              'callType': caller?.callType ?? 'INCOMING',
              'outcome': item.payload['outcome'],
              'number': caller?.number,
              'customerName': caller?.name,
            });
          }
      }
      await outbox.remove(item.id!);
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await _stop('Monitoring stopped: your session has ended. Log in again and restart it.');
        return false;
      }
      if (_isTemporary(e)) {
        await outbox.markFailed(item.id!, e.message);
        await host.report('sync_waiting', {
          'callId': item.callId,
          'message': e.message,
          'pending': await outbox.count(),
        });
        return false;
      }
      // The server will never accept it: drop it so later calls still go out.
      await outbox.remove(item.id!);
      await host.report('sync_failed', {'callId': item.callId, 'message': '${item.kind}: ${e.message}'});
      return true;
    }
  }

  static bool _isTemporary(ApiException e) =>
      e.isNetworkError ||
      e.code == ApiErrorCode.throttled ||
      e.code == ApiErrorCode.badResponse ||
      e.statusCode == null ||
      e.statusCode! >= 500;

  Map<String, Object?> _lookupFields(OutboxItem item, CallerLookup lookup) => {
        'callId': item.callId,
        'callType': item.payload['call_type'] as String? ?? 'INCOMING',
        'number': lookup.phone ?? item.payload['phone_number'],
        'lookupStatus': switch (lookup.status) {
          LookupStatus.existingUser => 'EXISTING_USER',
          LookupStatus.multipleMatches => 'MULTIPLE_MATCHES',
          LookupStatus.newUser => 'NEW_USER',
        },
        'customerName': lookup.matches.isEmpty ? null : lookup.matches.first.name,
        'matchCount': lookup.matches.length,
      };

  /// The popup data: from the WebSocket, else over HTTP. Failing is harmless
  /// (the ringing card or notification stays).
  Future<void> _reportCallerDetails(String callId, {String callType = 'INCOMING', bool preferHttp = false}) async {
    Map<String, dynamic>? details;
    var source = 'via WebSocket';
    if (!preferHttp) {
      details = await realtime?.callerDetails(callId, timeout: detailsTimeout);
    }
    if (details == null) {
      source = preferHttp ? 'via HTTP' : 'via HTTP fallback';
      try {
        details = await api.callerDetails(callId);
      } catch (e) {
        // Offline or refused: the ringing card or notification stays as it is.
        debugPrint('[Monitor] caller details for $callId not loaded: $e');
        return;
      }
    }
    if (_stopped) return;
    final lookup = CallerLookup.fromJson(details);
    await host.report('caller_details', {
      'callId': callId,
      'callType': callType,
      'message': source, // shown on the Monitoring screen for the device test
      'lookupStatus': details['status'],
      'number': lookup.phone,
      'customerName': lookup.status == LookupStatus.existingUser ? lookup.matches.first.name : null,
      'matchCount': lookup.matches.length,
      'customer': details['customer'],
      'results': details['results'],
    });
  }

  void _rememberCaller(String callId, Map<String, Object?> fields) {
    _callers[callId] = (
      number: fields['number'] as String?,
      // Only a single match is named; several matches are chosen in the form.
      name: fields['lookupStatus'] == 'EXISTING_USER' ? fields['customerName'] as String? : null,
      callType: fields['callType'] as String? ?? 'INCOMING',
    );
    while (_callers.length > 20) {
      _callers.remove(_callers.keys.first);
    }
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    final delay = retryDelays[_retryStep.clamp(0, retryDelays.length - 1)];
    _retryStep++;
    _retryTimer = Timer(delay, () => unawaited(flush()));
  }

  Future<void> _stop(String reason) async {
    if (_stopped) return;
    _stopped = true;
    _retryTimer?.cancel();
    for (final waiting in _waitingForNumber.values) {
      waiting.timer.cancel();
    }
    _waitingForNumber.clear();
    await realtime?.stop();
    await host.stopMonitoring(reason);
  }

  Future<int?> _userId() async {
    if (await storage.readRefreshToken() == null) return null;
    final user = await storage.readUserJson();
    return user?['id'] as int?;
  }

  static String _iso(DateTime time) => time.toUtc().toIso8601String();
}
