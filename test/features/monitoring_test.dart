import 'dart:async';

import 'package:app/core/api/paginated.dart';
import 'package:app/features/auth/providers/auth_provider.dart';
import 'package:app/features/calls/models/call_record.dart';
import 'package:app/features/monitoring/models/monitoring_event.dart';
import 'package:app/features/monitoring/models/monitoring_status.dart';
import 'package:app/features/monitoring/models/phone_access.dart';
import 'package:app/features/monitoring/providers/monitoring_provider.dart';
import 'package:app/features/monitoring/services/native_call_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

/// The Dart side of call monitoring. The Kotlin side is checked on a real
/// phone (PROJECT_PLAN.md, phase 5a device test).
void main() {
  setUpAll(AppHarness.registerFallbacks);

  Map<Object?, Object?> statusMap({
    bool phone = true,
    bool running = false,
    bool callLog = false,
    List<String> blocked = const [],
  }) =>
      {
        'running': running,
        'enabled': running,
        'phoneStatePermission': phone,
        'callLogPermission': callLog,
        'blockedPermissions': blocked,
        'notificationPermission': true,
        'screeningRoleAvailable': true,
        'screeningRoleHeld': false,
        'batteryOptimizationIgnored': false,
        'overlayPermission': false,
        'sdkInt': 34,
        'androidVersion': '14',
        'device': 'Google Pixel 7',
      };

  group('models', () {
    test('status from the native map', () {
      final status = MonitoringStatus.fromMap({
        ...statusMap(phone: false),
        'blockedPermissions': ['READ_PHONE_STATE'],
      });
      expect(status.supported, isTrue);
      expect(status.canStart, isFalse);
      expect(status.allPermissionsGranted, isFalse);
      expect(status.blockedPermissions, ['READ_PHONE_STATE']);
      expect(status.deviceLabel, 'Google Pixel 7 · Android 14 (API 34)');
      expect(const MonitoringStatus.unsupported().canStart, isFalse);
    });

    test('a call that ended, with where each value came from', () {
      final event = MonitoringEvent.fromMap({
        'type': 'call_ended',
        'at': 1766400000000,
        'callId': '0b6f3c1e-2d55-4d8e-9a39-5b1f4d1d7a10',
        'number': '+919811112222',
        'numberSource': 'screening',
        'outcome': 'REJECTED',
        'outcomeSource': 'call_log',
        'duration': 0,
      });
      expect(event.isCallEvent, isTrue);
      expect(event.title, 'Call ended: Rejected');
      expect(event.detail, '+919811112222 (caller ID service) · result from call log');
    });

    test('a hidden number while ringing', () {
      final event = MonitoringEvent.fromMap({'type': 'call_started', 'at': 0, 'callId': 'x', 'number': null});
      expect(event.title, 'Incoming call');
      expect(event.detail, 'Number not known');
    });

    test('an outgoing call started event', () {
      final event = MonitoringEvent.fromMap({
        'type': 'call_started',
        'at': 0,
        'callId': 'x',
        'callType': 'OUTGOING',
        'number': '+919811112222',
        'numberSource': 'screening',
      });
      expect(event.callType, 'OUTGOING');
      expect(event.title, 'Outgoing call');
      expect(event.detail, '+919811112222 (caller ID service)');
    });

    test('caller details loaded, and how', () {
      final event = MonitoringEvent.fromMap({
        'type': 'caller_details',
        'at': 0,
        'callId': 'x',
        'lookupStatus': 'EXISTING_USER',
        'customerName': 'Priya Nair',
        'message': 'via WebSocket',
        'customer': {'id': 30},
      });
      expect(event.title, 'Caller details loaded');
      expect(event.detail, 'Priya Nair · via WebSocket');
    });

    test('a call waiting for its form', () {
      final event = MonitoringEvent.fromMap({'type': 'form_pending', 'at': 0, 'callId': 'x', 'customerName': 'Priya Nair'});
      expect(event.title, 'Form to complete');
      expect(event.detail, 'Priya Nair');
      expect(MonitoringEvent.fromMap({'type': 'form_pending', 'at': 0, 'callId': 'y'}).detail, 'Hidden number');
    });
  });

  group('MonitoringProvider', () {
    late MockNativeCallBridge bridge;
    late MockCallService calls;
    late InMemoryCallEventOutbox outbox;
    late StreamController<MonitoringEvent> events;

    setUp(() {
      bridge = MockNativeCallBridge();
      calls = MockCallService();
      outbox = InMemoryCallEventOutbox();
      when(() => calls.list(page: any(named: 'page'), pageSize: any(named: 'pageSize'), filters: any(named: 'filters')))
          .thenAnswer((_) async => const Paginated<CallRecord>(count: 0, results: []));
      events = StreamController<MonitoringEvent>.broadcast();
      when(() => bridge.events).thenAnswer((_) => events.stream);
      when(() => bridge.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => bridge.recentEvents()).thenAnswer(
        (_) async => [MonitoringEvent(type: 'monitoring_started', at: DateTime(2026, 12, 22, 9))],
      );
    });

    tearDown(() => events.close());

    test('loads the status and earlier events, then adds live ones on top', () async {
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();
      expect(provider.status!.canStart, isTrue);
      expect(provider.events.single.type, 'monitoring_started');

      events.add(MonitoringEvent(type: 'call_started', at: DateTime(2026, 12, 22, 9, 5), callId: 'a'));
      await Future<void>.delayed(Duration.zero);
      expect(provider.events.map((e) => e.type), ['call_started', 'monitoring_started']);
    });

    test('a refused start is shown, not thrown', () async {
      when(() => bridge.requestPermissions()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => bridge.requestScreeningRole()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => bridge.start()).thenThrow(const MonitoringException('The phone permission is needed to detect calls.'));
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();
      await provider.start();
      expect(provider.error, 'The phone permission is needed to detect calls.');
      expect(provider.isBusy, isFalse);
    });

    test('start asks for the permissions and caller ID, starts, then the popup and battery settings', () async {
      when(() => bridge.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(phone: false)));
      when(() => bridge.requestPermissions()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => bridge.requestScreeningRole()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => bridge.start()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(running: true)));
      when(() => bridge.requestOverlayPermission()).thenAnswer((_) async {});
      when(() => bridge.requestBatteryExemption()).thenAnswer((_) async {});
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();

      await provider.start();

      verifyInOrder([
        () => bridge.requestPermissions(),
        () => bridge.requestScreeningRole(),
        () => bridge.start(),
        () => bridge.requestOverlayPermission(),
        () => bridge.requestBatteryExemption(),
      ]);
      expect(provider.status!.running, isTrue);
      expect(provider.error, isNull);
    });

    test('a denied phone permission does not start', () async {
      when(() => bridge.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(phone: false)));
      when(() => bridge.requestPermissions())
          .thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(phone: false)));
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();

      await provider.start();

      verifyNever(() => bridge.start());
      verifyNever(() => bridge.openAppSettings());
      expect(provider.error, 'Monitoring needs the Phone permission to detect calls.');
    });

    test('a permission blocked with "don\'t ask again" opens the app settings', () async {
      final blocked = MonitoringStatus.fromMap({
        ...statusMap(phone: false),
        'blockedPermissions': ['android.permission.READ_PHONE_STATE'],
      });
      when(() => bridge.status()).thenAnswer((_) async => blocked);
      when(() => bridge.requestPermissions()).thenAnswer((_) async => blocked);
      when(() => bridge.openAppSettings()).thenAnswer((_) async {});
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();

      await provider.start();

      verify(() => bridge.openAppSettings()).called(1);
      verifyNever(() => bridge.start());
      expect(provider.error, contains('Turn on the Phone permission'));
    });

    test('switching an access on asks for it in the app', () async {
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();
      when(() => bridge.requestAccess(PhoneAccess.callLog))
          .thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(callLog: true)));

      await provider.setAccess(PhoneAccess.callLog, true);

      expect(PhoneAccess.callLog.isOn(provider.status!), isTrue);
      verifyNever(() => bridge.openAccessSettings(any()));
      provider.dispose();
    });

    test('an access blocked with "don\'t ask again" opens its settings page', () async {
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();
      when(() => bridge.requestAccess(PhoneAccess.callLog))
          .thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(blocked: ['READ_CALL_LOG'])));
      when(() => bridge.openAccessSettings(PhoneAccess.callLog)).thenAnswer((_) async {});

      await provider.setAccess(PhoneAccess.callLog, true);
      verify(() => bridge.openAccessSettings(PhoneAccess.callLog)).called(1);
      provider.dispose();
    });

    test('switching an access off opens its settings page, and says where if it is still on', () async {
      when(() => bridge.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(callLog: true)));
      final provider = MonitoringProvider(bridge, calls, outbox);
      await provider.load();
      when(() => bridge.openAccessSettings(PhoneAccess.callLog)).thenAnswer((_) async {});

      await provider.setAccess(PhoneAccess.callLog, false);
      verify(() => bridge.openAccessSettings(PhoneAccess.callLog)).called(1);
      verifyNever(() => bridge.requestAccess(any()));

      // Back without changing it: the hint appears.
      await provider.refreshStatus();
      expect(provider.notice, 'Call log is still on. Open Permissions, then switch Call log.');

      // Switched off this time: no hint.
      await provider.setAccess(PhoneAccess.callLog, false);
      when(() => bridge.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      await provider.refreshStatus();
      expect(provider.notice, isNull);
      expect(PhoneAccess.callLog.isOn(provider.status!), isFalse);
      provider.dispose();
    });
  });

  group('sign-out stops monitoring', () {
    test('when the session expires', () async {
      final h = AppHarness();
      final expired = StreamController<void>();
      when(() => h.auth.hasStoredSession()).thenAnswer((_) async => true);
      when(() => h.auth.fetchCurrentUser()).thenAnswer((_) async => staffUser);
      final auth = AuthProvider(h.auth, sessionExpired: expired.stream, beforeSignOut: h.monitoring.stop);
      await auth.restoreSession();

      expired.add(null);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      verify(() => h.monitoring.stop()).called(1);
      expect(auth.status, AuthStatus.unauthenticated);
      await expired.close();
    });

    test('a failing stop does not block logout', () async {
      final h = AppHarness();
      when(() => h.monitoring.stop()).thenThrow(StateError('native side gone'));
      when(() => h.auth.hasStoredSession()).thenAnswer((_) async => true);
      when(() => h.auth.fetchCurrentUser()).thenAnswer((_) async => staffUser);
      final auth = AuthProvider(h.auth, sessionExpired: const Stream.empty(), beforeSignOut: h.monitoring.stop);
      await auth.restoreSession();

      await auth.logout();

      expect(auth.status, AuthStatus.unauthenticated);
      verify(() => h.auth.logout()).called(1);
    });

    testWidgets('logout also removes the call notifications', (tester) async {
      final h = AppHarness();
      final auth = await h.start(tester, user: staffUser);
      await auth.logout();
      await tester.pumpAndSettle();
      verify(() => h.monitoring.stop()).called(1);
      verify(() => h.monitoring.clearCallNotifications()).called(1);
    });
  });

  group('Monitoring screen', () {
    late AppHarness h;
    setUp(() => h = AppHarness());

    Future<void> openMonitor(WidgetTester tester) async {
      await h.start(tester, user: staffUser);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Monitor')));
      await tester.pumpAndSettle();
    }

    testWidgets('off Android it explains that a phone is needed', (tester) async {
      await openMonitor(tester);
      expect(find.text('Call monitoring needs an Android phone'), findsOneWidget);
    });

    testWidgets('Start asks for the permissions, then monitoring is on', (tester) async {
      when(() => h.monitoring.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(phone: false)));
      when(() => h.monitoring.requestPermissions()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => h.monitoring.requestScreeningRole()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap()));
      when(() => h.monitoring.start()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(running: true)));
      when(() => h.monitoring.requestOverlayPermission()).thenAnswer((_) async {});
      when(() => h.monitoring.requestBatteryExemption()).thenAnswer((_) async {});
      await openMonitor(tester);

      expect(find.text('Monitoring is off'), findsOneWidget);
      expect(find.text('Google Pixel 7 · Android 14 (API 34)'), findsOneWidget);
      expect(find.text('Phone setup'), findsNothing);
      expect(find.text('Recent activity'), findsNothing);

      await tester.tap(find.text('Start monitoring'));
      await tester.pumpAndSettle();

      verify(() => h.monitoring.requestPermissions()).called(1);
      expect(find.text('Monitoring is on'), findsOneWidget);
      expect(find.text('Stop monitoring'), findsOneWidget);
    });

    testWidgets('each access has a switch; off opens its settings page', (tester) async {
      when(() => h.monitoring.status()).thenAnswer((_) async => MonitoringStatus.fromMap(statusMap(running: true)));
      when(() => h.monitoring.openAccessSettings(PhoneAccess.phone)).thenAnswer((_) async {});
      await openMonitor(tester);

      for (final access in PhoneAccess.values) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('access-${access.name}')), 100);
      }
      final phone = find.byKey(const ValueKey('access-phone'));
      await tester.scrollUntilVisible(phone, -100);
      expect(tester.widget<SwitchListTile>(phone).value, isTrue);
      expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('access-callLog'))).value, isFalse);

      await tester.tap(phone);
      await tester.pumpAndSettle();
      verify(() => h.monitoring.openAccessSettings(PhoneAccess.phone)).called(1);
    });
  });
}
