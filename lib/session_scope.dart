import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'features/calls/providers/call_provider.dart';
import 'features/dashboard/providers/dashboard_provider.dart';
import 'features/leads/providers/lead_provider.dart';
import 'features/monitoring/providers/monitoring_provider.dart';
import 'features/pipelines/providers/pipeline_provider.dart';
import 'features/staff/providers/staff_provider.dart';

/// Providers that hold one user's data.
///
/// `CallerApp` places this around every screen with the signed-in user's id
/// as its key, so a new set is created at each login and the old one is
/// disposed: data from one account can never show for the next. Providers
/// are lazy, so nothing is created while logged out.
class SessionScope extends StatelessWidget {
  const SessionScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final services = context.read<AppServices>();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DashboardProvider(services.stats, services.calls)),
        ChangeNotifierProvider(create: (_) => LeadProvider(services.leads)),
        ChangeNotifierProvider(create: (_) => PipelineProvider(services.pipelines)),
        ChangeNotifierProvider(create: (_) => CallProvider(services.calls)),
        ChangeNotifierProvider(create: (_) => StaffProvider(services.staff)),
        ChangeNotifierProvider(create: (_) => MonitoringProvider(services.monitoring, services.calls, services.outbox)),
      ],
      child: child,
    );
  }
}
