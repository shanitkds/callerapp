import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/widgets/message_banner.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/stat_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../auth/providers/auth_provider.dart';
import '../../calls/screens/widgets/call_tile.dart';
import '../models/dashboard_stats.dart';
import '../providers/dashboard_provider.dart';
import 'widgets/admin_reports.dart';
import 'widgets/calls_bar_chart.dart';
import 'widgets/stat_grid.dart';

/// Shared dashboard. Every figure comes from the backend, which scopes it by
/// role. The Admin-only reports are chosen here, in one place.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  bool get _isAdmin => context.read<AuthProvider>().isAdmin;

  Future<void> _load() => context.read<DashboardProvider>().load(isAdmin: _isAdmin);

  @override
  Widget build(BuildContext context) {
    final dashboard = context.watch<DashboardProvider>();
    final auth = context.watch<AuthProvider>();
    final data = dashboard.data;

    Widget body;
    if (data == null && dashboard.error != null) {
      body = ErrorView(message: dashboard.error!.message, onRetry: _load);
    } else if (data == null) {
      body = const LoadingView();
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: AppSpacing.screen,
          children: [
            if (dashboard.error != null) ...[
              MessageBanner(message: "Couldn't refresh: ${dashboard.error!.message}"),
              const SizedBox(height: AppSpacing.sm),
            ],
            _PeriodSelector(
              value: dashboard.period,
              enabled: !dashboard.isLoading,
              onChanged: (period) =>
                  context.read<DashboardProvider>().setPeriod(period, isAdmin: auth.isAdmin),
            ),
            if (dashboard.isLoading) const LinearProgressIndicator(minHeight: 2),
            SectionHeader(
              title: auth.isAdmin ? 'Team calls' : 'My calls',
              subtitle: _rangeLabel(data),
            ),
            StatGrid(
              children: [
                StatCard(label: 'Total calls', value: '${data.callStats.total}', icon: Icons.call),
                StatCard(
                  label: 'Answered',
                  value: '${data.callStats.answered}',
                  icon: Icons.call_received,
                  color: AppColors.success,
                ),
                StatCard(
                  label: 'Missed / rejected',
                  value: '${data.callStats.unanswered}',
                  icon: Icons.call_missed,
                  color: AppColors.danger,
                ),
                StatCard(
                  label: 'Forms pending',
                  value: '${data.callStats.pendingForms}',
                  icon: Icons.edit_note,
                  color: AppColors.warning,
                ),
                StatCard(
                  label: 'Total leads',
                  value: '${data.totalLeads}',
                  icon: Icons.people,
                  color: AppColors.info,
                ),
                StatCard(
                  label: 'Open follow-ups',
                  value: '${data.openFollowUps}',
                  icon: Icons.event_repeat,
                  color: AppColors.warning,
                ),
              ],
            ),
            if (data.callStats.answered > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  'Average answered call: ${AppDates.duration(data.callStats.avgDuration.round())}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (dashboard.period != StatsPeriod.today) ...[
              const SectionHeader(title: 'Calls per day'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: CallsBarChart(points: data.timeline),
                ),
              ),
            ],
            if (data.staffStats != null) ...[
              SectionHeader(title: 'Team performance', subtitle: _rangeLabel(data)),
              TeamPerformanceCard(
                rows: data.staffStats!,
                onTapStaff: (row) => context.push(AppRoutes.staffDetail(row.staffId)),
              ),
            ],
            if (data.pipelineStats != null) ...[
              const SectionHeader(title: 'Leads by pipeline'),
              PipelineBreakdownCard(rows: data.pipelineStats!),
            ],
            const SectionHeader(title: 'Recent calls'),
            Card(
              child: data.recentCalls.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Text('No calls recorded yet.'),
                    )
                  : Column(
                      children: [
                        for (final call in data.recentCalls)
                          CallTile(call: call, showStaff: auth.isAdmin),
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(auth.user == null ? 'Dashboard' : 'Hello, ${auth.user!.displayName.split(' ').first}'),
      ),
      body: body,
    );
  }

  String _rangeLabel(DashboardData data) {
    if (data.from == data.to) return 'Today';
    return '${AppDates.date(data.from)} – ${AppDates.date(data.to)}';
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.value, required this.onChanged, required this.enabled});

  final StatsPeriod value;
  final ValueChanged<StatsPeriod> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<StatsPeriod>(
      segments: [
        for (final period in StatsPeriod.values)
          ButtonSegment(value: period, label: Text(period.label)),
      ],
      selected: {value},
      showSelectedIcon: false,
      onSelectionChanged: enabled ? (selection) => onChanged(selection.first) : null,
    );
  }
}
