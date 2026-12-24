import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/api/api_exception.dart';
import '../../leads/models/caller_lookup.dart';

/// The call-lifecycle endpoints the monitor uses. Each is safe to repeat
/// with the same `unique_call_id`.
class CallEventApi {
  /// `POST /calls/start/`: records the call (RINGING) and looks up the caller.
  Future<CallerLookup> start(Map<String, dynamic> payload) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(ApiEndpoints.callStart, data: payload);
      return CallerLookup.fromJson(response.data!['lookup'] as Map<String, dynamic>);
    });
  }

  /// `GET /calls/{uuid}/caller-details/`: the popup data, when the
  /// WebSocket didn't deliver it. Same JSON as the socket message.
  Future<Map<String, dynamic>> callerDetails(String callId) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.callCallerDetails(callId));
      return response.data!;
    });
  }

  /// Makes sure a valid access token is stored, refreshing it if needed (the
  /// API client refreshes on a 401). `false` only when the session has ended.
  Future<bool> checkSession() async {
    try {
      await ApiClient.guard(() => ApiClient.dio.get<void>(ApiEndpoints.me));
      return true;
    } on ApiException catch (e) {
      return e.statusCode != 401 && e.statusCode != 403;
    }
  }

  /// `POST /calls/{uuid}/answer/`
  Future<void> answer(String callId, Map<String, dynamic> payload) {
    return ApiClient.guard(() => ApiClient.dio.post<void>(ApiEndpoints.callAnswer(callId), data: payload));
  }

  /// `POST /calls/{uuid}/end/`. Returns the call's status afterwards,
  /// normally `FORM_PENDING` (waiting for its post-call form).
  Future<String?> end(String callId, Map<String, dynamic> payload) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(ApiEndpoints.callEnd(callId), data: payload);
      return response.data?['status'] as String?;
    });
  }
}
