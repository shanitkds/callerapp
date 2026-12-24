import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../models/dashboard_stats.dart';

/// Calls per day as simple bars: answered calls in the solid colour,
/// the rest in a lighter shade. Long-press a bar for its numbers.
class CallsBarChart extends StatelessWidget {
  const CallsBarChart({super.key, required this.points});

  final List<TimelinePoint> points;

  static final _shortDate = DateFormat('d MMM');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    final maxTotal = points.fold<int>(0, (m, p) => math.max(m, p.stats.total));

    if (maxTotal == 0) {
      return SizedBox(
        height: 80,
        child: Center(child: Text('No calls in this period', style: textStyle)),
      );
    }

    String label(int index) {
      final date = DateTime.tryParse(points[index].period);
      return date == null ? points[index].period : _shortDate.format(date);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 140,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < points.length; i++)
                Expanded(
                  child: Tooltip(
                    message: '${label(i)}: ${points[i].stats.total} calls, '
                        '${points[i].stats.answered} answered',
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: points.length > 14 ? 1 : 4),
                      child: _Bar(
                        fraction: points[i].stats.total / maxTotal,
                        answeredShare: points[i].stats.total == 0
                            ? 0
                            : points[i].stats.answered / points[i].stats.total,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label(0), style: textStyle),
            if (points.length > 2) Text(label(points.length ~/ 2), style: textStyle),
            Text(label(points.length - 1), style: textStyle),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            _Legend(color: scheme.primary, label: 'Answered', style: textStyle),
            const SizedBox(width: AppSpacing.md),
            _Legend(color: scheme.primary.withValues(alpha: 0.3), label: 'Missed / rejected', style: textStyle),
          ],
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.answeredShare, required this.color});

  final double fraction;
  final double answeredShare;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // A tiny stub marks days with no calls.
        final height = math.max(2.0, constraints.maxHeight * fraction);
        return Align(
          alignment: Alignment.bottomCenter,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            child: SizedBox(
              height: height,
              child: Column(
                children: [
                  Expanded(
                    flex: math.max(1, ((1 - answeredShare) * 100).round()),
                    child: ColoredBox(color: color.withValues(alpha: 0.3), child: const SizedBox.expand()),
                  ),
                  if (answeredShare > 0)
                    Expanded(
                      flex: (answeredShare * 100).round(),
                      child: ColoredBox(color: color, child: const SizedBox.expand()),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.style});

  final Color color;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: style),
      ],
    );
  }
}
