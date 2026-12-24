/// Every backend path, relative to `AppConfig.apiBaseUrl` (which ends in `/api`).
///
/// These match the Django routes in backend/*/urls.py. Calls are addressed by
/// their `unique_call_id` (a UUID), not their numeric id.
class ApiEndpoints {
  ApiEndpoints._();

  // Auth
  static const login = '/auth/login/';
  static const refresh = '/auth/refresh/';
  static const logout = '/auth/logout/';
  static const me = '/auth/me/';

  // Staff (Admin only)
  static const staff = '/staff/';
  static String staffDetail(int id) => '/staff/$id/';
  static String staffStatus(int id) => '/staff/$id/status/';

  // Leads (customers)
  static const leads = '/leads/';
  static String leadDetail(int id) => '/leads/$id/';
  static String leadCalls(int id) => '/leads/$id/calls/';

  // Pipelines (everyone reads; Admin creates, renames, deletes)
  static const pipelines = '/pipelines/';
  static String pipelineDetail(int id) => '/pipelines/$id/';

  // Incoming-call lookup and call lifecycle
  static const callerLookup = '/caller/lookup/';
  static const calls = '/calls/';
  static const callStart = '/calls/start/';
  static String callDetail(String uniqueCallId) => '/calls/$uniqueCallId/';
  static String callAnswer(String uniqueCallId) => '/calls/$uniqueCallId/answer/';
  static String callCallerDetails(String uniqueCallId) => '/calls/$uniqueCallId/caller-details/';
  static String callEnd(String uniqueCallId) => '/calls/$uniqueCallId/end/';
  static String callComplete(String uniqueCallId) => '/calls/$uniqueCallId/complete/';

  // Statistics
  static const statsCalls = '/stats/calls/';
  static const statsTimeline = '/stats/calls/timeline/';
  static const statsStaff = '/stats/staff/';
  static const statsPipelines = '/stats/pipelines/';

  static const health = '/health/';
}
