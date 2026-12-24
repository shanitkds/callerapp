import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/message_banner.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../calls/models/call_record.dart';
import '../../calls/screens/widgets/call_tile.dart';
import '../models/monitoring_status.dart';
import '../models/phone_access.dart';
import '../providers/monitoring_provider.dart';

/// Start and stop call monitoring (permissions are asked for on start), and
/// switch each phone access on or off.
///
/// Detected calls are sent to the server by the background monitor; each
/// then waits for its post-call form, listed here.
class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({super.key});

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<MonitoringProvider>().load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from a system screen (settings, battery dialog): re-check.
    if (state == AppLifecycleState.resumed) context.read<MonitoringProvider>().refreshStatus();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MonitoringProvider>();
    final status = provider.status;

    return Scaffold(
      appBar: AppBar(title: const Text('Call monitoring')),
      body: switch (status) {
        null => const LoadingView(),
        MonitoringStatus(supported: false) => const EmptyView(
            icon: Icons.phone_android,
            title: 'Call monitoring needs an Android phone',
            message: 'Install the Caller app on the Android phone that receives customer calls.',
          ),
        _ => RefreshIndicator(
            onRefresh: provider.refreshStatus,
            child: ListView(
              padding: AppSpacing.screen,
              children: [
                if (provider.error != null) ...[
                  MessageBanner(message: provider.error!),
                  const SizedBox(height: AppSpacing.md),
                ],
                _StatusCard(status: status, provider: provider),
                if (provider.pendingFormCount > 0) ...[
                  SectionHeader(
                    title: 'Forms to complete (${provider.pendingFormCount})',
                    action: provider.pendingFormCount > provider.pendingForms.length
                        ? TextButton(onPressed: () => context.go(AppRoutes.calls), child: const Text('See all'))
                        : null,
                  ),
                  for (final call in provider.pendingForms)
                    CallTile(
                      call: call,
                      onTap: () async {
                        await context.push<CallRecord>(AppRoutes.callComplete(call.uniqueCallId), extra: call);
                        if (context.mounted) await context.read<MonitoringProvider>().loadPendingForms();
                      },
                    ),
                ],
                const SectionHeader(title: 'Phone access'),
                if (provider.notice != null) ...[
                  MessageBanner(message: provider.notice!, type: MessageBannerType.info),
                  const SizedBox(height: AppSpacing.sm),
                ],
                _AccessCard(status: status, provider: provider),
              ],
            ),
          ),
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.provider});

  final MonitoringStatus status;
  final MonitoringProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final running = status.running;
    final color = running ? AppColors.success : AppColors.neutral;

    return Card(
      child: Padding(
        padding: AppSpacing.screen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(running ? Icons.sensors : Icons.sensors_off, color: color),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(running ? 'Monitoring is on' : 'Monitoring is off', style: theme.textTheme.titleMedium),
                      if (status.deviceLabel.isNotEmpty)
                        Text(status.deviceLabel, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (running || provider.unsent > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Icon(
                    provider.unsent > 0 ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
                    size: 18,
                    color: provider.unsent > 0 ? AppColors.warning : AppColors.success,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      provider.unsent > 0
                          ? '${provider.unsent} call ${provider.unsent == 1 ? 'event' : 'events'} waiting to be sent. '
                              'They go out automatically when the connection is back${running ? '' : ' and monitoring is on'}.'
                          : 'Calls are saved to the server automatically.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (running)
              AppButton(
                label: 'Stop monitoring',
                icon: Icons.stop_circle_outlined,
                variant: AppButtonVariant.secondary,
                isLoading: provider.isBusy,
                onPressed: provider.stop,
              )
            else ...[
              AppButton(
                label: 'Start monitoring',
                icon: Icons.play_circle_outline,
                isLoading: provider.isBusy,
                onPressed: provider.start,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'The phone asks for the permissions monitoring needs.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One switch per access. On asks for it in the app; off opens that item's
/// Android settings page, because an app can't revoke its own access. The
/// switches follow the phone's real state when the user is back.
class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.status, required this.provider});

  final MonitoringStatus status;
  final MonitoringProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = PhoneAccess.values.where((a) => a.isAvailable(status));

    return Card(
      child: Column(
        children: [
          for (final access in items)
            SwitchListTile(
              key: ValueKey('access-${access.name}'),
              secondary: Icon(access.icon),
              title: Text(access.title),
              subtitle: Text(access.purpose),
              value: access.isOn(status),
              onChanged: provider.isBusy ? null : (on) => provider.setAccess(access, on),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
            child: Text(
              'Switching an item off opens its Android settings page: turn it off there, then come back.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
