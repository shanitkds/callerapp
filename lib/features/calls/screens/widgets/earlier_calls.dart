import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/api/api_exception.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../shared/constants/app_choices.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../leads/providers/lead_provider.dart';
import '../../models/call_record.dart';
import '../../providers/call_provider.dart';

/// A saved customer's earlier calls, newest first: when, who attended, the
/// result and the notes. Shown on the call page so the staff member on the
/// call can see what was said before. Every call is its own record.
///
/// With [phone] it lists the other calls from that number instead (the call
/// details page, where call lists show each number once); each one opens.
class EarlierCalls extends StatefulWidget {
  const EarlierCalls({super.key, this.leadId, required this.currentCallId}) : phone = null, title = 'Earlier calls';

  const EarlierCalls.fromNumber({super.key, required String this.phone, this.leadId, required this.currentCallId})
    : title = 'Other calls from this number';

  /// The customer: their calls (without [phone]), and "View all" opens them.
  final int? leadId;

  final String? phone;
  final String title;

  /// This call; left out of the list.
  final String currentCallId;

  static const shown = 10;

  @override
  State<EarlierCalls> createState() => _EarlierCallsState();
}

class _EarlierCallsState extends State<EarlierCalls> {
  List<CallRecord>? _calls;
  int _total = 0;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final phone = widget.phone;
      final page = phone != null
          ? await context.read<CallProvider>().fetchByNumber(phone)
          : await context.read<LeadProvider>().fetchCalls(widget.leadId!);
      if (!mounted) return;
      final others = [
        for (final call in page.results)
          if (call.uniqueCallId != widget.currentCallId) call,
      ];
      setState(() {
        _calls = others;
        _total = page.count - (page.results.length - others.length);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final calls = _calls;
    Widget body;
    if (_error != null) {
      body = ListTile(
        leading: const Icon(Icons.error_outline, color: AppColors.danger),
        title: const Text("Couldn't load earlier calls"),
        trailing: TextButton(onPressed: _load, child: const Text('Retry')),
      );
    } else if (calls == null) {
      body = const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (calls.isEmpty) {
      body = ListTile(
        leading: const Icon(Icons.history),
        title: Text(widget.phone != null ? 'No other calls from this number' : 'No earlier calls with this customer'),
      );
    } else {
      body = Column(
        children: [
          for (final call in calls.take(EarlierCalls.shown)) ...[
            _EarlierCallItem(
              call: call,
              onTap: widget.phone == null
                  ? null
                  : () => context.push(AppRoutes.callDetail(call.uniqueCallId), extra: call),
            ),
            const Divider(height: 1),
          ],
          if (_total > EarlierCalls.shown || calls.length > EarlierCalls.shown)
            widget.leadId != null
                ? TextButton(
                    onPressed: () => context.push(AppRoutes.leadDetail(widget.leadId!)),
                    child: Text('View all $_total calls'),
                  )
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Text(
                      'Showing the latest ${EarlierCalls.shown} of $_total',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
          child: Text(
            calls == null || calls.isEmpty ? widget.title : '${widget.title} ($_total)',
            style: theme.textTheme.titleMedium,
          ),
        ),
        Card(child: body),
      ],
    );
  }
}

class _EarlierCallItem extends StatelessWidget {
  const _EarlierCallItem({required this.call, this.onTap});

  final CallRecord call;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outcome = call.callOutcome;
    final when = [
      AppDates.relativeDateTime(call.callStartedAt),
      if (outcome == 'ANSWERED') AppDates.duration(call.duration),
    ].join(' · ');
    final result = call.callResult;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(when, style: theme.textTheme.bodySmall)),
                if (result != null && result.isNotEmpty)
                  StatusChip(label: AppChoices.labelOf(AppChoices.callResults, result), color: AppColors.info)
                else if (outcome != null)
                  StatusChip(
                    label: AppChoices.labelOf(AppChoices.callOutcomes, outcome),
                    color: AppChoices.colorForOutcome(outcome),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                const Icon(Icons.support_agent, size: 16),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Attended by ${call.staff?.name.trim().isNotEmpty == true ? call.staff!.name : 'unknown'}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              call.notes.trim().isEmpty ? 'No notes' : call.notes.trim(),
              style: call.notes.trim().isEmpty
                  ? theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)
                  : theme.textTheme.bodyMedium,
            ),
            if (call.followUpRequired && call.followUpDate != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text('Follow-up: ${AppDates.date(call.followUpDate!)}', style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
