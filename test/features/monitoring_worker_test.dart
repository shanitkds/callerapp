import 'package:app/core/api/api_exception.dart';
import 'package:app/core/realtime/realtime_client.dart';
import 'package:app/features/leads/models/caller_lookup.dart';
import 'package:app/features/leads/models/lead.dart';
import 'package:app/features/monitoring/background/monitoring_host.dart';
import 'package:app/features/monitoring/background/monitoring_worker.dart';
import 'package:app/features/monitoring/models/monitoring_event.dart';
import 'package:app/features/monitoring/services/call_event_api.dart';
import 'package:app/features/monitoring/services/call_event_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

class MockCallEventApi extends Mock implements CallEventApi {}

class MockRealtimeClient extends Mock implements RealtimeClient {}

/// Records what the worker asks of the native service.
class FakeHost implements MonitoringHost {
  bool isReady = false;
  String? stoppedBecause;
  final reports = <Map<String, Object?>>[];

  @override
  set onEvent(void Function(MonitoringEvent event) handler) {}

  @override
  Future<void> ready() async => isReady = true;

  @override
  Future<void> report(String type, Map<String, Object?> fields) async => reports.add({'type': type, ...fields});

  @override
  Future<void> stopMonitoring(String reason) async => stoppedBecause = reason;

  List<Map<String, Object?>> ofType(String type) => reports.where((r) => r['type'] == type).toList();
}

/// The background sender: outbox order, retries, dropped requests and the
/// signed-in user.
void main() {
  late InMemoryTokenStorage storage;
  late InMemoryCallEventOutbox outbox;
  late MockCallEventApi api;
  late FakeHost host;
  late List<String> sent;

  const callId = '0b6f3c1e-2d55-4d8e-9a39-5b1f4d1d7a10';
  final rang = DateTime.utc(2026, 12, 22, 9);
  final answered = DateTime.utc(2026, 12, 22, 9, 0, 6);
  final ended = DateTime.utc(2026, 12, 22, 9, 1, 11);

  MonitoringEvent started({String? number = '+919811112222', String id = callId, String callType = 'INCOMING'}) =>
      MonitoringEvent(
        type: 'call_started',
        at: rang,
        callId: id,
        callType: callType,
        number: number,
        numberSource: 'screening',
      );
  MonitoringEvent answer({String id = callId}) => MonitoringEvent(type: 'call_answered', at: answered, callId: id);
  MonitoringEvent end({String id = callId, String outcome = 'ANSWERED'}) => MonitoringEvent(
        type: 'call_ended',
        at: ended.add(const Duration(seconds: 2)), // sent after the call-log check
        endedAt: ended,
        callId: id,
        outcome: outcome,
        duration: 65,
      );

  final httpDetails = {
    'type': 'caller_details',
    'call_id': callId,
    'status': 'EXISTING_USER',
    'phone': '+919811112222',
    'customer': {'id': 30, 'name': 'Priya Nair', 'location': 'Kochi'},
  };

  MonitoringWorker worker({Duration grace = const Duration(milliseconds: 30), RealtimeClient? realtime}) =>
      MonitoringWorker(
        storage: storage,
        outbox: outbox,
        api: api,
        host: host,
        realtime: realtime,
        numberGrace: grace,
        detailsTimeout: const Duration(milliseconds: 20),
        retryDelays: const [Duration(milliseconds: 20)],
      );

  /// Lets queued events and sends finish.
  Future<void> settle([Duration wait = Duration.zero]) async {
    await Future<void>.delayed(wait);
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  const priya = Lead(id: 30, name: 'Priya Nair');

  setUp(() {
    storage = InMemoryTokenStorage(access: 'a', refresh: 'r')..user = {'id': 7, 'name': 'Asha Menon'};
    outbox = InMemoryCallEventOutbox();
    api = MockCallEventApi();
    host = FakeHost();
    sent = [];
    when(() => api.start(any())).thenAnswer((inv) async {
      sent.add('start ${(inv.positionalArguments.first as Map)['unique_call_id']}');
      return const CallerLookup(status: LookupStatus.existingUser, phone: '+919811112222', matches: [priya]);
    });
    when(() => api.answer(any(), any())).thenAnswer((inv) async => sent.add('answer ${inv.positionalArguments.first}'));
    when(() => api.callerDetails(any())).thenAnswer((_) async => httpDetails);
    when(() => api.end(any(), any())).thenAnswer((inv) async {
      sent.add('end ${inv.positionalArguments.first}');
      return 'FORM_PENDING';
    });
  });

  test('nobody signed in: monitoring is switched off', () async {
    storage = InMemoryTokenStorage();
    await worker().start();
    expect(host.stoppedBecause, contains('nobody is signed in'));
    expect(host.isReady, isFalse);
  });

  test('a call is sent as start, answer, end with the backend fields', () async {
    final w = worker();
    await w.start();
    expect(host.isReady, isTrue);

    w
      ..handle(started())
      ..handle(answer())
      ..handle(end());
    await settle();

    expect(sent, ['start $callId', 'answer $callId', 'end $callId']);
    expect(verify(() => api.start(captureAny())).captured.single, {
      'unique_call_id': callId,
      'phone_number': '+919811112222',
      'call_started_at': '2026-12-22T09:00:00.000Z',
      'call_type': 'INCOMING',
    });
    expect(verify(() => api.answer(callId, captureAny())).captured.single, {
      'call_answered_at': '2026-12-22T09:00:06.000Z',
    });
    expect(verify(() => api.end(callId, captureAny())).captured.single, {
      'call_ended_at': '2026-12-22T09:01:11.000Z', // the real end, not when the event was sent
      'outcome': 'ANSWERED',
      'duration': 65,
    });
    expect(outbox.items, isEmpty);
    final identified = host.ofType('caller_identified').single;
    expect(identified['lookupStatus'], 'EXISTING_USER');
    expect(identified['customerName'], 'Priya Nair');
    expect(host.reports.last, {'type': 'sync_status', 'pending': 0});
    // The post-call notification: who called and how it ended.
    expect(host.ofType('form_pending').single, {
      'type': 'form_pending',
      'callId': callId,
      'callType': 'INCOMING',
      'outcome': 'ANSWERED',
      'number': '+919811112222',
      'customerName': 'Priya Nair',
    });
  });

  test('an outgoing call sends OUTGOING, loads details immediately, and triggers post-call notification', () async {
    final w = worker();
    await w.start();

    w
      ..handle(started(callType: 'OUTGOING'))
      ..handle(end(outcome: 'ANSWERED'));
    await settle();

    expect(sent, ['start $callId', 'end $callId']);
    expect(verify(() => api.start(captureAny())).captured.single, {
      'unique_call_id': callId,
      'phone_number': '+919811112222',
      'call_started_at': '2026-12-22T09:00:00.000Z',
      'call_type': 'OUTGOING',
    });
    final identified = host.ofType('caller_identified').single;
    expect(identified['callType'], 'OUTGOING');
    expect(identified['lookupStatus'], 'EXISTING_USER');
    expect(identified['customerName'], 'Priya Nair');

    verify(() => api.callerDetails(callId)).called(1);
    final details = host.ofType('caller_details').single;
    expect(details['callType'], 'OUTGOING');
    expect(details['message'], 'via HTTP');
    expect((details['customer'] as Map)['location'], 'Kochi');

    expect(host.ofType('form_pending').single, {
      'type': 'form_pending',
      'callId': callId,
      'callType': 'OUTGOING',
      'outcome': 'ANSWERED',
      'number': '+919811112222',
      'customerName': 'Priya Nair',
    });
  });

  test('an outgoing call to a new number skips the extra caller-details request', () async {
    when(() => api.start(any())).thenAnswer((inv) async {
      sent.add('start ${(inv.positionalArguments.first as Map)['unique_call_id']}');
      return const CallerLookup(status: LookupStatus.newUser, phone: '+919811112222', matches: []);
    });
    final w = worker();
    await w.start();

    w
      ..handle(started(callType: 'OUTGOING'))
      ..handle(end(outcome: 'MISSED'));
    await settle();

    verifyNever(() => api.callerDetails(any()));
    expect(host.ofType('caller_identified').single['callType'], 'OUTGOING');
    expect(host.ofType('form_pending').single['callType'], 'OUTGOING');
  });

  test('an outgoing call number arriving after offhook is preserved with OUTGOING', () async {
    final w = worker(grace: const Duration(seconds: 5));
    await w.start();
    w
      ..handle(started(number: null, callType: 'OUTGOING'))
      ..handle(MonitoringEvent(
        type: 'number_updated',
        at: rang.add(const Duration(milliseconds: 300)),
        callId: callId,
        callType: 'OUTGOING',
        number: '+919822223333',
        numberSource: 'screening',
      ));
    await settle();

    final payload = verify(() => api.start(captureAny())).captured.single as Map;
    expect(payload['call_type'], 'OUTGOING');
    expect(payload['phone_number'], '+919822223333');
  });

  test('no post-call notification when the server does not wait for a form', () async {
    when(() => api.end(any(), any())).thenAnswer((_) async => 'COMPLETED');
    final w = worker();
    await w.start();
    w
      ..handle(started())
      ..handle(end());
    await settle();
    expect(host.ofType('form_pending'), isEmpty);
  });

  test('a post-call notification for several matches names nobody', () async {
    when(() => api.start(any())).thenAnswer((_) async => const CallerLookup(
          status: LookupStatus.multipleMatches,
          phone: '+919811112222',
          matches: [priya, Lead(id: 31, name: 'Priya Menon')],
        ));
    final w = worker();
    await w.start();
    w
      ..handle(started())
      ..handle(end(outcome: 'MISSED'));
    await settle();
    final pending = host.ofType('form_pending').single;
    expect(pending['customerName'], isNull);
    expect(pending['number'], '+919811112222');
    expect(pending['outcome'], 'MISSED');
  });

  test('a missed call sends no duration', () async {
    final w = worker();
    await w.start();
    w
      ..handle(started())
      ..handle(end(outcome: 'MISSED'));
    await settle();
    expect(verify(() => api.end(callId, captureAny())).captured.single, {
      'call_ended_at': '2026-12-22T09:01:11.000Z',
      'outcome': 'MISSED',
    });
  });

  test('offline: events wait in order and go out on the retry', () async {
    var online = false;
    when(() => api.start(any())).thenAnswer((inv) async {
      if (!online) throw ApiException(code: ApiErrorCode.network, message: 'No internet connection.');
      sent.add('start');
      return const CallerLookup(status: LookupStatus.newUser, phone: '+919811112222', matches: []);
    });
    final w = worker();
    await w.start();
    w
      ..handle(started())
      ..handle(answer())
      ..handle(end());
    await settle();

    expect(sent, isEmpty);
    expect(outbox.items.map((i) => i.kind), ['start', 'answer', 'end']);
    expect(outbox.items.first.attempts, greaterThan(0));
    expect(host.ofType('sync_waiting').last['pending'], 3);
    verifyNever(() => api.answer(any(), any())); // never sent before its start

    online = true;
    await settle(const Duration(milliseconds: 60));

    expect(sent, ['start', 'answer $callId', 'end $callId']);
    expect(outbox.items, isEmpty);
    expect(host.ofType('caller_identified').single['lookupStatus'], 'NEW_USER');
  });

  test('a request the server refuses is dropped so later calls still go out', () async {
    when(() => api.end(callId, any())).thenThrow(ApiException(
      code: ApiErrorCode.invalidCallTransition,
      message: 'An answered call cannot end as missed or rejected.',
      statusCode: 409,
    ));
    final w = worker();
    await w.start();
    w
      ..handle(started())
      ..handle(answer())
      ..handle(end(outcome: 'MISSED'))
      ..handle(started(id: 'second-call'));
    await settle();

    expect(sent, ['start $callId', 'answer $callId', 'start second-call']);
    expect(host.ofType('sync_failed').single['message'], contains('end: An answered call'));
    expect(outbox.items, isEmpty);
  });

  test('an ended session stops monitoring and keeps the event', () async {
    when(() => api.start(any())).thenThrow(
      ApiException(code: ApiErrorCode.invalidToken, message: 'Session ended.', statusCode: 401),
    );
    final w = worker();
    await w.start();
    w.handle(started());
    await settle();

    expect(host.stoppedBecause, contains('session has ended'));
    expect(outbox.items.single.kind, 'start');
  });

  group('number arriving after the ring', () {
    test('is used when it comes within the grace period', () async {
      final w = worker(grace: const Duration(seconds: 5));
      await w.start();
      w
        ..handle(started(number: null))
        ..handle(MonitoringEvent(
          type: 'number_updated',
          at: rang.add(const Duration(milliseconds: 400)),
          callId: callId,
          number: '+919822223333',
          numberSource: 'phone_state',
        ));
      await settle();

      final payload = verify(() => api.start(captureAny())).captured.single as Map;
      expect(payload['phone_number'], '+919822223333');
      expect(payload['call_started_at'], '2026-12-22T09:00:00.000Z');
    });

    test('otherwise the call is sent without one (hidden number)', () async {
      final w = worker();
      await w.start();
      w.handle(started(number: null));
      await settle();
      verifyNever(() => api.start(any()));

      await settle(const Duration(milliseconds: 60));
      final payload = verify(() => api.start(captureAny())).captured.single as Map;
      expect(payload['phone_number'], isNull);
    });

    test('an answer before the number still goes out after the start', () async {
      final w = worker(grace: const Duration(seconds: 5));
      await w.start();
      w
        ..handle(started(number: null))
        ..handle(answer());
      await settle();
      expect(sent, ['start $callId', 'answer $callId']);
    });
  });

  test("another account's leftover events are dropped, never sent", () async {
    await outbox.add(OutboxItem(
      userId: 12,
      callId: 'ravis-call',
      kind: 'start',
      payload: const {'unique_call_id': 'ravis-call'},
      createdAt: DateTime(2026, 12, 21),
    ));
    await worker().start();
    await settle();

    verifyNever(() => api.start(any()));
    expect(outbox.items, isEmpty);
  });

  test('the same user\'s leftover events are sent when monitoring starts', () async {
    await outbox.add(OutboxItem(
      userId: 7,
      callId: 'earlier',
      kind: 'start',
      payload: const {'unique_call_id': 'earlier'},
      createdAt: DateTime(2026, 12, 21),
    ));
    await worker().start();
    await settle();

    expect(sent, ['start earlier']);
  });

  group('caller details for the popup', () {
    late MockRealtimeClient realtime;

    setUpAll(() => registerFallbackValue(Duration.zero));

    setUp(() {
      realtime = MockRealtimeClient();
      when(() => realtime.start()).thenReturn(null);
      when(() => realtime.stop()).thenAnswer((_) async {});
      when(() => realtime.reauth()).thenAnswer((_) async {});
    });

    Future<MonitoringWorker> answered(RealtimeClient? socket) async {
      final w = worker(realtime: socket);
      await w.start();
      w
        ..handle(started())
        ..handle(answer());
      await settle(const Duration(milliseconds: 40));
      return w;
    }

    test('pushed over the WebSocket after the answer', () async {
      when(() => realtime.callerDetails(callId, timeout: any(named: 'timeout'))).thenAnswer((_) async => {
            ...httpDetails,
            'customer': {'id': 30, 'name': 'Priya Nair', 'location': 'Calicut'},
          });
      await answered(realtime);

      verify(() => realtime.start()).called(1);
      verify(() => realtime.reauth()).called(1); // after the start, with a possibly refreshed token
      verifyNever(() => api.callerDetails(any()));
      final report = host.ofType('caller_details').single;
      expect(report['callId'], callId);
      expect(report['message'], 'via WebSocket');
      expect(report['lookupStatus'], 'EXISTING_USER');
      expect(report['customerName'], 'Priya Nair');
      expect((report['customer'] as Map)['location'], 'Calicut');
    });

    test('nothing over the socket: fetched over HTTP', () async {
      when(() => realtime.callerDetails(callId, timeout: any(named: 'timeout'))).thenAnswer((_) async => null);
      await answered(realtime);
      verify(() => api.callerDetails(callId)).called(1);
      final report = host.ofType('caller_details').single;
      expect(report['message'], 'via HTTP fallback');
      expect((report['customer'] as Map)['location'], 'Kochi');
    });

    test('without a socket, HTTP is used', () async {
      await answered(null);
      expect(host.ofType('caller_details').single['message'], 'via HTTP fallback');
    });

    test('the HTTP fallback failing changes nothing else', () async {
      when(() => api.callerDetails(any())).thenThrow(ApiException(code: ApiErrorCode.network, message: 'offline'));
      await answered(null);
      expect(host.ofType('caller_details'), isEmpty);
      expect(sent, ['start $callId', 'answer $callId']);
    });

    test('several customers: the matches are passed on, nobody is named', () async {
      when(() => api.callerDetails(any())).thenAnswer((_) async => {
            'type': 'caller_details',
            'call_id': callId,
            'status': 'MULTIPLE_MATCHES',
            'phone': '+919811112222',
            'results': [
              {'id': 30, 'name': 'Priya Nair'},
              {'id': 31, 'name': 'Priya Menon'},
            ],
          });
      await answered(null);
      final report = host.ofType('caller_details').single;
      expect(report['customerName'], isNull);
      expect(report['matchCount'], 2);
      expect((report['results'] as List).length, 2);
    });

    test('an answer replayed long after the call: no popup', () async {
      await outbox.add(OutboxItem(
        userId: 7,
        callId: callId,
        kind: 'answer',
        payload: const {'call_answered_at': '2026-12-22T09:00:06.000Z'},
        createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
      ));
      await worker(realtime: realtime).start();
      await settle(const Duration(milliseconds: 40));
      expect(sent, ['answer $callId']);
      expect(host.ofType('caller_details'), isEmpty);
      verifyNever(() => api.callerDetails(any()));
    });

    test('monitoring stopping closes the socket', () async {
      when(() => api.start(any())).thenThrow(ApiException(code: 'NOT_AUTHENTICATED', message: 'expired', statusCode: 401));
      final w = worker(realtime: realtime);
      await w.start();
      w.handle(started());
      await settle();
      expect(host.stoppedBecause, contains('session has ended'));
      verify(() => realtime.stop()).called(1);
    });
  });
}
