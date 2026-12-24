import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/constants/app_choices.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../calls/models/call_record.dart';
import '../../calls/screens/widgets/call_tile.dart';
import '../models/lead.dart';
import '../providers/lead_provider.dart';

/// A customer's details, follow-up status and full call history (calls with
/// every staff member).
class LeadDetailScreen extends StatefulWidget {
  const LeadDetailScreen({super.key, required this.leadId});

  final int leadId;

  @override
  State<LeadDetailScreen> createState() => _LeadDetailScreenState();
}

class _LeadDetailScreenState extends State<LeadDetailScreen> {
  Lead? _lead;
  ApiException? _error;

  final List<CallRecord> _calls = [];
  int _callsPage = 0;
  int _callsCount = 0;
  bool _callsHasMore = false;
  bool _callsLoading = false;
  String? _callsError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final provider = context.read<LeadProvider>();
    try {
      final lead = await provider.fetch(widget.leadId);
      if (!mounted) return;
      setState(() {
        _lead = lead;
        _calls.clear();
        _callsPage = 0;
      });
      await _loadCalls();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadCalls() async {
    if (_callsLoading) return;
    setState(() {
      _callsLoading = true;
      _callsError = null;
    });
    try {
      final page = await context.read<LeadProvider>().fetchCalls(widget.leadId, page: _callsPage + 1);
      if (!mounted) return;
      setState(() {
        _calls.addAll(page.results);
        _callsPage += 1;
        _callsCount = page.count;
        _callsHasMore = page.hasMore;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _callsError = e.message);
    } finally {
      if (mounted) setState(() => _callsLoading = false);
    }
  }

  Future<void> _edit() async {
    final updated = await context.push<Lead>(AppRoutes.leadEdit(widget.leadId), extra: _lead);
    if (updated != null && mounted) setState(() => _lead = updated);
  }

  @override
  Widget build(BuildContext context) {
    final lead = _lead;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer'),
        actions: [
          if (lead != null) IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
        ],
      ),
      body: lead == null
          ? (_error != null ? ErrorView(message: _error!.message, onRetry: _load) : const LoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: AppSpacing.screen,
                children: [
                  _Header(lead: lead),
                  const SizedBox(height: AppSpacing.md),
                  _Summary(lead: lead),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Column(
                      children: [
                        _Info(icon: Icons.place_outlined, label: 'Location', value: lead.location),
                        _Info(icon: Icons.home_outlined, label: 'Address', value: lead.address),
                        if (lead.phone.isNotEmpty && lead.phone != lead.normalizedPhone)
                          _Info(icon: Icons.dialpad, label: 'Number as entered', value: lead.phone),
                        if (lead.createdAt != null)
                          _Info(
                            icon: Icons.calendar_today_outlined,
                            label: 'Created',
                            value: AppDates.date(lead.createdAt!),
                          ),
                      ],
                    ),
                  ),
                  if (lead.otherDetails.isNotEmpty) ...[
                    const SectionHeader(title: 'Other details'),
                    Card(
                      child: Column(
                        children: [
                          for (final detail in lead.otherDetails)
                            _Info(icon: Icons.label_outline, label: detail.key, value: detail.value),
                        ],
                      ),
                    ),
                  ],
                  SectionHeader(
                    title: 'Call history',
                    subtitle: _callsPage == 0 ? null : '$_callsCount ${_callsCount == 1 ? 'call' : 'calls'}',
                  ),
                  _buildCalls(),
                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
    );
  }

  Widget _buildCalls() {
    if (_calls.isEmpty && _callsLoading) {
      return const Padding(padding: EdgeInsets.all(AppSpacing.lg), child: LoadingView());
    }
    if (_calls.isEmpty && _callsError != null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.error_outline, color: AppColors.danger),
          title: Text(_callsError!),
          trailing: TextButton(onPressed: _loadCalls, child: const Text('Retry')),
        ),
      );
    }
    if (_calls.isEmpty) {
      return const Card(
        child: Padding(padding: EdgeInsets.all(AppSpacing.md), child: Text('No calls with this customer yet.')),
      );
    }
    return Card(
      child: Column(
        children: [
          for (final call in _calls)
            CallTile(
              call: call,
              showStaff: true,
              // The record is passed along: Staff may read a customer's calls
              // with colleagues here, but not fetch them one by one.
              onTap: () => context.push(AppRoutes.callDetail(call.uniqueCallId), extra: call),
            ),
          if (_callsHasMore || _callsError != null)
            TextButton(
              onPressed: _callsLoading ? null : _loadCalls,
              child: Text(_callsError != null ? "Couldn't load more. Retry" : 'Show more calls'),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.lead});

  final Lead lead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: const Icon(Icons.person, size: 32),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(lead.name, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.xs),
            SelectableText(lead.displayPhone, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            StatusChip(label: lead.pipelineLabel, color: AppColors.info),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.lead});

  final Lead lead;

  @override
  Widget build(BuildContext context) {
    final followUp = lead.pendingFollowUpDate;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.call_outlined),
            title: const Text('Calls'),
            trailing: Text('${lead.totalCalls ?? 0}', style: Theme.of(context).textTheme.titleMedium),
          ),
          if (lead.lastCallAt != null)
            _Info(icon: Icons.history, label: 'Last call', value: AppDates.relativeDateTime(lead.lastCallAt!)),
          if (lead.lastCallResult != null)
            _Info(
              icon: Icons.flag_outlined,
              label: 'Last result',
              value: AppChoices.labelOf(AppChoices.callResults, lead.lastCallResult),
            ),
          if (followUp != null)
            ListTile(
              leading: Icon(
                Icons.event_repeat,
                color: lead.isFollowUpOverdue ? AppColors.danger : AppColors.warning,
              ),
              title: const Text('Follow-up'),
              subtitle: Text(AppDates.date(followUp)),
              trailing: StatusChip(
                label: lead.isFollowUpOverdue ? 'Overdue' : 'Pending',
                color: lead.isFollowUpOverdue ? AppColors.danger : AppColors.warning,
              ),
            ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value.isEmpty ? 'Not set' : value),
    );
  }
}
