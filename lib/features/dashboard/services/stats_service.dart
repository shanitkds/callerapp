import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/utils/date_format.dart';
import '../models/dashboard_stats.dart';

/// Statistics, all calculated by the backend. The backend scopes call totals
/// by role: Admin gets the whole organization, Staff only their own calls.
class StatsService {
  /// `GET /stats/calls/`: totals for the date range.
  Future<CallStats> callStats(DateTime from, DateTime to) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.statsCalls,
        queryParameters: _range(from, to),
      );
      return CallStats.fromJson(response.data!);
    });
  }

  /// `GET /stats/calls/timeline/?group=day`: one row per day that had calls.
  Future<List<TimelinePoint>> timeline(DateTime from, DateTime to) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.statsTimeline,
        queryParameters: {..._range(from, to), 'group': 'day'},
      );
      return _results(response.data!, TimelinePoint.fromJson);
    });
  }

  /// `GET /stats/staff/` (Admin only): totals per staff member.
  Future<List<StaffCallStats>> staffStats(DateTime from, DateTime to) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.statsStaff,
        queryParameters: _range(from, to),
      );
      return _results(response.data!, StaffCallStats.fromJson);
    });
  }

  /// `GET /stats/pipelines/` (Admin only): customers per pipeline.
  Future<List<PipelineCount>> pipelineStats() {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.statsPipelines);
      return _results(response.data!, PipelineCount.fromJson);
    });
  }

  /// Total customers: the `count` of `/leads/` (one row requested).
  Future<int> totalLeads() => _count(ApiEndpoints.leads, const {});

  /// Open follow-ups: the `count` of `/calls/?follow_up=pending`
  /// (Staff: their own calls only).
  Future<int> openFollowUps() => _count(ApiEndpoints.calls, const {'follow_up': 'pending'});

  Future<int> _count(String path, Map<String, dynamic> query) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        path,
        queryParameters: {...query, 'page_size': 1},
      );
      return response.data!['count'] as int;
    });
  }

  static Map<String, dynamic> _range(DateTime from, DateTime to) => {
        'date_from': AppDates.apiDate(from),
        'date_to': AppDates.apiDate(to),
      };

  static List<T> _results<T>(Map<String, dynamic> data, T Function(Map<String, dynamic>) parse) =>
      (data['results'] as List).map((row) => parse(row as Map<String, dynamic>)).toList();
}
