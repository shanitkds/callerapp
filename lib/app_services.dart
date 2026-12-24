import 'features/auth/services/auth_service.dart';
import 'features/calls/services/call_service.dart';
import 'features/dashboard/services/stats_service.dart';
import 'features/leads/services/lead_service.dart';
import 'features/monitoring/services/call_event_outbox.dart';
import 'features/monitoring/services/native_call_bridge.dart';
import 'features/pipelines/services/pipeline_service.dart';
import 'features/staff/services/staff_service.dart';

/// Every feature service, created once in `main()`.
///
/// Providers get their services from here, so tests can swap any of them
/// for a fake. All services share the single `ApiClient`.
class AppServices {
  AppServices({
    required this.auth,
    StatsService? stats,
    CallService? calls,
    StaffService? staff,
    LeadService? leads,
    PipelineService? pipelines,
    NativeCallBridge? monitoring,
    CallEventOutbox? outbox,
  })  : stats = stats ?? StatsService(),
        calls = calls ?? CallService(),
        staff = staff ?? StaffService(),
        leads = leads ?? LeadService(),
        pipelines = pipelines ?? PipelineService(),
        monitoring = monitoring ?? NativeCallBridge(),
        outbox = outbox ?? SqfliteCallEventOutbox();

  final AuthService auth;
  final StatsService stats;
  final CallService calls;
  final StaffService staff;
  final LeadService leads;
  final PipelineService pipelines;

  /// The Android call monitor. On/off is device-only.
  final NativeCallBridge monitoring;

  /// Call events waiting to be sent by the background monitor.
  final CallEventOutbox outbox;

  /// Run at logout and session expiry: stops monitoring and removes the
  /// call notifications. Unsent call events stay in the outbox: each is
  /// tagged with its user, is sent when that user signs in again, and is
  /// dropped (never sent) under anyone else's login.
  Future<void> stopMonitoring() async {
    await monitoring.stop();
    await monitoring.clearCallNotifications();
  }
}
