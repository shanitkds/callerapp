import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/paginated.dart';
import '../../../core/utils/date_format.dart';
import '../../calls/models/call_filters.dart';
import '../../calls/models/call_record.dart';
import '../../calls/services/call_service.dart';
import '../models/dashboard_stats.dart';
import '../services/stats_service.dart';

/// Everything the dashboard shows for one period.
class DashboardData {
  const DashboardData({
    required this.from,
    required this.to,
    required this.callStats,
    required this.timeline,
    required this.totalLeads,
    required this.openFollowUps,
    required this.recentCalls,
    this.staffStats,
    this.pipelineStats,
  });

  final DateTime from;
  final DateTime to;
  final CallStats callStats;

  /// One entry per day in the range, including days without calls.
  final List<TimelinePoint> timeline;
  final int totalLeads;
  final int openFollowUps;
  final List<CallRecord> recentCalls;

  /// Admin only; `null` for Staff.
  final List<StaffCallStats>? staffStats;
  final List<PipelineCount>? pipelineStats;
}

class DashboardProvider extends ChangeNotifier {
  DashboardProvider(this._stats, this._calls);

  final StatsService _stats;
  final CallService _calls;

  StatsPeriod _period = StatsPeriod.week;
  DashboardData? _data;
  bool _isLoading = false;
  ApiException? _error;
  int _generation = 0;

  StatsPeriod get period => _period;
  DashboardData? get data => _data;
  bool get isLoading => _isLoading;

  /// The last load failed. Earlier [data] is kept and still shown.
  ApiException? get error => _error;

  Future<void> setPeriod(StatsPeriod period, {required bool isAdmin}) async {
    if (period == _period) return;
    _period = period;
    await load(isAdmin: isAdmin);
  }

  /// Loads every dashboard figure in parallel. [isAdmin] adds the
  /// Admin-only reports (the backend refuses them for Staff anyway).
  Future<void> load({required bool isAdmin}) async {
    final generation = ++_generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    final to = AppDates.today();
    final from = to.subtract(Duration(days: _period.days - 1));
    try {
      final results = await Future.wait<Object>([
        _stats.callStats(from, to),
        _stats.timeline(from, to),
        _stats.totalLeads(),
        _stats.openFollowUps(),
        _calls.list(pageSize: 5, filters: const CallFilters(perNumber: true)),
        if (isAdmin) _stats.staffStats(from, to),
        if (isAdmin) _stats.pipelineStats(),
      ]);
      if (generation != _generation) return;

      _data = DashboardData(
        from: from,
        to: to,
        callStats: results[0] as CallStats,
        timeline: _fillDays(results[1] as List<TimelinePoint>, from, to),
        totalLeads: results[2] as int,
        openFollowUps: results[3] as int,
        recentCalls: (results[4] as Paginated<CallRecord>).results,
        staffStats: isAdmin ? results[5] as List<StaffCallStats> : null,
        pipelineStats: isAdmin ? results[6] as List<PipelineCount> : null,
      );
    } on ApiException catch (e) {
      if (generation != _generation) return;
      _error = e;
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// The backend only returns days that had calls; add the empty days so
  /// the chart has one bar per day.
  static List<TimelinePoint> _fillDays(List<TimelinePoint> points, DateTime from, DateTime to) {
    final byDay = {for (final point in points) point.period: point};
    final days = <TimelinePoint>[];
    for (var day = from; !day.isAfter(to); day = DateTime(day.year, day.month, day.day + 1)) {
      final key = AppDates.apiDate(day);
      days.add(byDay[key] ?? TimelinePoint(period: key, stats: const CallStats()));
    }
    return days;
  }
}
