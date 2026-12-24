import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/permissions/record_rules.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/constants/app_choices.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/call_record.dart';
import '../providers/call_provider.dart';
import 'widgets/earlier_calls.dart';

/// One call: when, who, how it went, the post-call form result, and the
/// other calls from the same number (call lists show each number once).
///
/// Opened with the record already loaded ([initial]) from a list. Without
/// it (e.g. a notification link) the call is fetched.
class CallDetailScreen extends StatefulWidget {
  const CallDetailScreen({super.key, required this.uniqueCallId, this.initial});

  final String uniqueCallId;
  final CallRecord? initial;

  @override
  State<CallDetailScreen> createState() => _CallDetailScreenState();
}

class _CallDetailScreenState extends State<CallDetailScreen> {
  CallRecord? _call;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null && initial.uniqueCallId == widget.uniqueCallId) {
      _call = initial;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final call = await context.read<CallProvider>().fetch(widget.uniqueCallId);
      if (mounted) setState(() => _call = call);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_call == null) {
        setState(() => _error = e);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _complete() async {
    final updated = await context.push<CallRecord>(AppRoutes.callComplete(widget.uniqueCallId), extra: _call);
    if (updated != null && mounted) setState(() => _call = updated);
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    return Scaffold(
      appBar: AppBar(title: const Text('Call details')),
      body: call == null
          ? (_error != null ? ErrorView(message: _error!.message, onRetry: _load) : const LoadingView())
          : RefreshIndicator(onRefresh: _load, child: _buildBody(call)),
    );
  }

  Widget _buildBody(CallRecord call) {
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().user;
    final canComplete =
        user != null &&
        RecordRules.canFillCallForm(userId: user.id, callStaffId: call.staff?.id, callStatus: call.callStatus);
    final completed = call.callStatus == 'COMPLETED';
    final followUpOverdue = call.followUpDate != null && call.followUpDate!.isBefore(AppDates.today());

    return ListView(
      padding: AppSpacing.screen,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Text(call.title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                if (call.lead != null && call.phoneNumber != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  SelectableText(call.phoneNumber!, style: theme.textTheme.titleMedium),
                ],
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    StatusChip(
                      label: AppChoices.labelOf(AppChoices.callTypes, call.callType),
                      color: AppColors.neutral,
                    ),
                    if (call.callOutcome != null)
                      StatusChip(
                        label: AppChoices.labelOf(AppChoices.callOutcomes, call.callOutcome),
                        color: AppChoices.colorForOutcome(call.callOutcome),
                      ),
                    StatusChip(
                      label: AppChoices.labelOf(AppChoices.callStatuses, call.callStatus),
                      color: AppChoices.colorForStatus(call.callStatus),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Column(
            children: [
              _Info(icon: Icons.schedule, label: 'Started', value: AppDates.relativeDateTime(call.callStartedAt)),
              if (call.callAnsweredAt != null)
                _Info(icon: Icons.call, label: 'Answered', value: AppDates.relativeDateTime(call.callAnsweredAt!)),
              if (call.callEndedAt != null)
                _Info(icon: Icons.call_end, label: 'Ended', value: AppDates.relativeDateTime(call.callEndedAt!)),
              _Info(icon: Icons.timer_outlined, label: 'Duration', value: AppDates.duration(call.duration)),
              _Info(icon: Icons.support_agent, label: 'Attended by', value: call.staff?.name ?? 'Unknown'),
            ],
          ),
        ),
        const SectionHeader(title: 'Customer'),
        Card(
          child: call.lead == null
              ? ListTile(
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text(call.phoneNumber == null ? 'Hidden number' : 'Not linked to a customer yet'),
                  subtitle: canComplete ? const Text('Complete the call record to save the customer.') : null,
                )
              : ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(call.lead!.name),
                  subtitle: call.lead!.location.isEmpty ? null : Text(call.lead!.location),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.leadDetail(call.lead!.id)),
                ),
        ),
        const SectionHeader(title: 'Post-call record'),
        if (completed)
          Card(
            child: Column(
              children: [
                _Info(
                  icon: Icons.flag_outlined,
                  label: 'Result',
                  value: AppChoices.labelOf(AppChoices.callResults, call.callResult),
                ),
                _Info(icon: Icons.notes, label: 'Notes', value: call.notes.isEmpty ? 'No notes' : call.notes),
                if (call.followUpRequired && call.followUpDate != null)
                  ListTile(
                    leading: Icon(Icons.event_repeat, color: followUpOverdue ? AppColors.danger : AppColors.warning),
                    title: const Text('Follow-up'),
                    subtitle: Text(AppDates.date(call.followUpDate!)),
                    trailing: followUpOverdue ? const StatusChip(label: 'Overdue', color: AppColors.danger) : null,
                  ),
              ],
            ),
          )
        else if (canComplete)
          AppButton(
            label: RecordRules.isCallOpenForForm(call.callStatus)
                ? 'Complete call record'
                : 'Add customer details & notes',
            icon: Icons.edit_note,
            onPressed: _complete,
          )
        else
          Card(
            child: ListTile(
              leading: const Icon(Icons.hourglass_empty),
              title: Text(
                RecordRules.isCallOpenForForm(call.callStatus)
                    ? 'Waiting for ${call.staff?.name ?? 'the attending staff member'} to complete it.'
                    : 'The call is still in progress.',
              ),
            ),
          ),
        if (call.phoneNumber != null)
          EarlierCalls.fromNumber(
            key: ValueKey('number-${call.uniqueCallId}'),
            phone: call.phoneNumber!,
            leadId: call.lead?.id,
            currentCallId: call.uniqueCallId,
          ),
        const SizedBox(height: AppSpacing.lg),
      ],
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
    return ListTile(leading: Icon(icon), title: Text(label), subtitle: Text(value));
  }
}
