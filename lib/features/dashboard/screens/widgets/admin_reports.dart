import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../models/dashboard_stats.dart';

/// Calls per staff member for the selected period (Admin only).
class TeamPerformanceCard extends StatelessWidget {
  const TeamPerformanceCard({super.key, required this.rows, this.onTapStaff});

  final List<StaffCallStats> rows;
  final ValueChanged<StaffCallStats>? onTapStaff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (rows.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Text('No staff accounts yet.'),
        ),
      );
    }

    return Card(
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              onTap: onTapStaff == null ? null : () => onTapStaff!(rows[i]),
              title: Row(
                children: [
                  Flexible(
                    child: Text(rows[i].displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  if (!rows[i].isActive) ...[
                    const SizedBox(width: AppSpacing.sm),
                    const StatusChip(label: 'Inactive', color: AppColors.neutral),
                  ],
                ],
              ),
              subtitle: Text(
                '${rows[i].stats.answered} answered · ${rows[i].stats.unanswered} missed'
                '${rows[i].stats.pendingForms > 0 ? ' · ${rows[i].stats.pendingForms} forms pending' : ''}',
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${rows[i].stats.total}',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text('calls', style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Customers per pipeline (Admin only).
class PipelineBreakdownCard extends StatelessWidget {
  const PipelineBreakdownCard({super.key, required this.rows});

  final List<PipelineCount> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxCount = rows.fold<int>(0, (m, r) => math.max(m, r.leadCount));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(row.label, style: theme.textTheme.bodyMedium)),
                        Text(
                          '${row.leadCount}',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: maxCount == 0 ? 0 : row.leadCount / maxCount,
                        minHeight: 6,
                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
