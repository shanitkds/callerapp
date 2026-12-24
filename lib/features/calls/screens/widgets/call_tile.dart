import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../shared/constants/app_choices.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../models/call_record.dart';

/// One call in a list: who called, when, and how it went. In a per-number
/// list the row is the number's newest call and shows how many calls it had.
class CallTile extends StatelessWidget {
  const CallTile({super.key, required this.call, this.showStaff = false, this.onTap});

  final CallRecord call;

  /// Adds the attending staff member's name (Admin views of all calls).
  final bool showStaff;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final outcome = call.callOutcome;
    final missed = outcome == 'MISSED' || outcome == 'REJECTED';
    final subtitle = [
      AppDates.relativeDateTime(call.callStartedAt),
      if (outcome == 'ANSWERED') AppDates.duration(call.duration),
      if (showStaff && call.staff != null) call.staff!.name,
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: (missed ? AppColors.danger : AppColors.success).withValues(alpha: 0.12),
        child: Icon(
          call.callType == 'OUTGOING'
              ? Icons.call_made
              : missed
              ? Icons.call_missed
              : Icons.call_received,
          color: missed ? AppColors.danger : AppColors.success,
          size: 20,
        ),
      ),
      title: Row(
        children: [
          Flexible(child: Text(call.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if ((call.numberCallCount ?? 1) > 1)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xs),
              child: Text(
                '(${call.numberCallCount})',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.neutral),
              ),
            ),
        ],
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: call.isFormPending
          ? StatusChip(label: 'Form pending', color: AppChoices.colorForStatus(call.callStatus))
          : outcome == null
          ? null
          : StatusChip(
              label: AppChoices.labelOf(AppChoices.callOutcomes, outcome),
              color: AppChoices.colorForOutcome(outcome),
            ),
    );
  }
}
