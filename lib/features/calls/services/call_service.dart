import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/api/paginated.dart';
import '../models/call_completion.dart';
import '../models/call_filters.dart';
import '../models/call_record.dart';

/// Call history. The backend limits Staff to their own calls; Admin sees all.
class CallService {
  /// `GET /calls/` (newest first).
  Future<Paginated<CallRecord>> list({int page = 1, int pageSize = 20, CallFilters filters = const CallFilters()}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.calls,
        queryParameters: {'page': page, 'page_size': pageSize, ...filters.toQuery()},
      );
      return Paginated.fromJson(response.data!, CallRecord.fromJson);
    });
  }

  /// `GET /calls/{uuid}/`
  Future<CallRecord> get(String uniqueCallId) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.callDetail(uniqueCallId));
      return CallRecord.fromJson(response.data!);
    });
  }

  /// `POST /calls/{uuid}/complete/`: the post-call form. Saved in one
  /// transaction (a new customer is created there too). Sending it again
  /// after success returns the same record.
  Future<CallRecord> complete(String uniqueCallId, CallCompletion form) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(
        ApiEndpoints.callComplete(uniqueCallId),
        data: form.toJson(),
      );
      return CallRecord.fromJson(response.data!);
    });
  }
}
