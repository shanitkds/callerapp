/// Call totals, as returned by `/stats/calls/` and inside each row of
/// `/stats/staff/` and `/stats/calls/timeline/` (backend core/statistics.py).
class CallStats {
  const CallStats({
    this.total = 0,
    this.incoming = 0,
    this.outgoing = 0,
    this.answered = 0,
    this.missed = 0,
    this.rejected = 0,
    this.completedForms = 0,
    this.pendingForms = 0,
    this.avgDuration = 0,
  });

  factory CallStats.fromJson(Map<String, dynamic> json) => CallStats(
        total: _int(json['total']),
        incoming: _int(json['incoming']),
        outgoing: _int(json['outgoing']),
        answered: _int(json['answered']),
        missed: _int(json['missed']),
        rejected: _int(json['rejected']),
        completedForms: _int(json['completed_forms']),
        pendingForms: _int(json['pending_forms']),
        avgDuration: (json['avg_duration'] as num?)?.toDouble() ?? 0,
      );

  final int total;
  final int incoming;
  final int outgoing;
  final int answered;
  final int missed;
  final int rejected;
  final int completedForms;
  final int pendingForms;

  /// Average length of answered calls, in seconds.
  final double avgDuration;

  /// Missed plus rejected: calls nobody talked on.
  int get unanswered => missed + rejected;

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;
}

/// Totals for one day (`2026-12-22`) or month (`2026-12`).
class TimelinePoint {
  const TimelinePoint({required this.period, required this.stats});

  factory TimelinePoint.fromJson(Map<String, dynamic> json) =>
      TimelinePoint(period: json['period'] as String, stats: CallStats.fromJson(json));

  final String period;
  final CallStats stats;
}

/// One staff member's totals (Admin report).
class StaffCallStats {
  const StaffCallStats({
    required this.staffId,
    required this.name,
    required this.username,
    required this.isActive,
    required this.stats,
  });

  factory StaffCallStats.fromJson(Map<String, dynamic> json) => StaffCallStats(
        staffId: json['staff_id'] as int,
        name: (json['name'] as String?) ?? '',
        username: (json['username'] as String?) ?? '',
        isActive: (json['is_active'] as bool?) ?? true,
        stats: CallStats.fromJson(json),
      );

  final int staffId;
  final String name;
  final String username;
  final bool isActive;
  final CallStats stats;

  String get displayName => name.trim().isEmpty ? username : name;
}

/// Customers per pipeline (Admin report).
class PipelineCount {
  const PipelineCount({required this.pipeline, required this.label, required this.leadCount});

  factory PipelineCount.fromJson(Map<String, dynamic> json) => PipelineCount(
        pipeline: (json['pipeline'] as num).toInt(),
        label: (json['label'] as String?) ?? '',
        leadCount: (json['lead_count'] as num?)?.toInt() ?? 0,
      );

  /// Pipeline id.
  final int pipeline;
  final String label;
  final int leadCount;
}

/// The date range the dashboard shows.
enum StatsPeriod {
  today('Today', 1),
  week('7 days', 7),
  month('30 days', 30);

  const StatsPeriod(this.label, this.days);

  final String label;
  final int days;
}
