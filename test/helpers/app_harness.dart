import 'package:app/app.dart';
import 'package:app/app_services.dart';
import 'package:app/core/api/paginated.dart';
import 'package:app/core/permissions/role.dart';
import 'package:app/features/auth/models/user.dart';
import 'package:app/features/auth/providers/auth_provider.dart';
import 'package:app/features/auth/services/auth_service.dart';
import 'package:app/features/calls/models/call_completion.dart';
import 'package:app/features/calls/models/call_filters.dart';
import 'package:app/features/calls/models/call_record.dart';
import 'package:app/features/calls/services/call_service.dart';
import 'package:app/features/dashboard/models/dashboard_stats.dart';
import 'package:app/features/dashboard/services/stats_service.dart';
import 'package:app/features/leads/models/lead.dart';
import 'package:app/features/leads/services/lead_service.dart';
import 'package:app/features/monitoring/models/phone_access.dart';
import 'package:app/features/monitoring/models/monitoring_status.dart';
import 'package:app/features/monitoring/services/native_call_bridge.dart';
import 'package:app/features/pipelines/models/pipeline.dart';
import 'package:app/features/pipelines/services/pipeline_service.dart';
import 'package:app/features/staff/services/staff_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'fakes.dart';

class MockAuthService extends Mock implements AuthService {}

class MockStatsService extends Mock implements StatsService {}

class MockCallService extends Mock implements CallService {}

class MockStaffService extends Mock implements StaffService {}

class MockLeadService extends Mock implements LeadService {}

class MockNativeCallBridge extends Mock implements NativeCallBridge {}

class MockPipelineService extends Mock implements PipelineService {}

/// The pipelines the fake server lists by default.
const directCall = Pipeline(id: 5, name: 'Direct Call', isDefault: true, leadCount: 10);
const webinar = Pipeline(id: 1, name: 'Webinar', leadCount: 3);
const referral = Pipeline(id: 9, name: 'Referral');

const staffUser = User(
  id: 7,
  name: 'Asha Menon',
  username: 'asha',
  email: 'asha@example.com',
  phone: '+919876543210',
  role: Role.staff,
  isActive: true,
);

const adminUser = User(
  id: 1,
  name: 'Admin One',
  username: 'admin',
  email: 'admin@example.com',
  phone: '',
  role: Role.admin,
  isActive: true,
);

const otherStaff = User(
  id: 12,
  name: 'Ravi Kumar',
  username: 'ravi',
  email: 'ravi@example.com',
  phone: '',
  role: Role.staff,
  isActive: true,
);

/// Mocked services with sensible default answers, and a way to start the
/// whole app signed in as a given user (or signed out).
class AppHarness {
  final auth = MockAuthService();
  final stats = MockStatsService();
  final calls = MockCallService();
  final staff = MockStaffService();
  final leads = MockLeadService();
  final pipelines = MockPipelineService();
  final monitoring = MockNativeCallBridge();
  final outbox = InMemoryCallEventOutbox();

  static void registerFallbacks() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(PhoneAccess.phone);
    registerFallbackValue(const CallFilters());
    registerFallbackValue(const CallCompletion(callResult: 'INTERESTED', leadId: 0));
  }

  AppHarness() {
    when(() => auth.logout()).thenAnswer((_) async {});
    when(() => auth.clearSession()).thenAnswer((_) async {});
    when(() => auth.hasStoredSession()).thenAnswer((_) async => false);

    when(() => stats.callStats(any(), any())).thenAnswer(
      (_) async => const CallStats(total: 12, answered: 9, missed: 2, rejected: 1, pendingForms: 3, avgDuration: 95),
    );
    when(() => stats.timeline(any(), any())).thenAnswer((_) async => []);
    when(() => stats.totalLeads()).thenAnswer((_) async => 40);
    when(() => stats.openFollowUps()).thenAnswer((_) async => 5);
    when(() => stats.staffStats(any(), any())).thenAnswer(
      (_) async => [
        StaffCallStats(
          staffId: otherStaff.id,
          name: otherStaff.name,
          username: otherStaff.username,
          isActive: true,
          stats: const CallStats(total: 8, answered: 6, missed: 2),
        ),
      ],
    );
    when(() => stats.pipelineStats()).thenAnswer(
      (_) async => const [PipelineCount(pipeline: 1, label: 'Webinar', leadCount: 25)],
    );

    when(() => calls.list(
          page: any(named: 'page'),
          pageSize: any(named: 'pageSize'),
          filters: any(named: 'filters'),
        )).thenAnswer((_) async => const Paginated<CallRecord>(count: 0, results: []));

    when(() => staff.list(
          page: any(named: 'page'),
          search: any(named: 'search'),
          isActive: any(named: 'isActive'),
        )).thenAnswer((_) async => const Paginated(count: 1, results: [otherStaff]));
    when(() => staff.get(any())).thenAnswer((_) async => otherStaff);

    when(() => monitoring.events).thenAnswer((_) => const Stream.empty());
    when(() => monitoring.status()).thenAnswer((_) async => const MonitoringStatus.unsupported());
    when(() => monitoring.recentEvents()).thenAnswer((_) async => []);
    when(() => monitoring.stop()).thenAnswer((_) async {});
    when(() => monitoring.notificationRoutes).thenAnswer((_) => const Stream.empty());
    when(() => monitoring.takeLaunchRoute()).thenAnswer((_) async => null);
    when(() => monitoring.clearCallNotifications()).thenAnswer((_) async {});
    when(() => monitoring.dismissCallNotification(any())).thenAnswer((_) async {});

    when(() => leads.list(
          page: any(named: 'page'),
          search: any(named: 'search'),
          pipeline: any(named: 'pipeline'),
        )).thenAnswer((_) async => const Paginated<Lead>(count: 0, results: []));

    when(() => pipelines.list()).thenAnswer((_) async => const [directCall, webinar, referral]);
  }

  /// Starts the app. With [user], a stored session for that user is restored.
  Future<AuthProvider> start(WidgetTester tester, {User? user}) async {
    // A tall screen so long pages render fully without scrolling.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    if (user != null) {
      when(() => auth.hasStoredSession()).thenAnswer((_) async => true);
      when(() => auth.fetchCurrentUser()).thenAnswer((_) async => user);
    }
    final services = AppServices(auth: auth, stats: stats, calls: calls, staff: staff, leads: leads, pipelines: pipelines, monitoring: monitoring, outbox: outbox);
    final provider = AuthProvider(auth, sessionExpired: const Stream.empty(), beforeSignOut: services.stopMonitoring);
    await tester.pumpWidget(CallerApp(services: services, auth: provider));
    await provider.restoreSession();
    await tester.pumpAndSettle();
    return provider;
  }
}
