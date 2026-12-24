/// Every route path in one place. Screens navigate with these constants,
/// never with hand-written strings.
class AppRoutes {
  AppRoutes._();

  // Outside the main shell.
  static const splash = '/splash';
  static const login = '/login';

  // Main tabs (bottom navigation).
  static const dashboard = '/dashboard';
  static const leads = '/leads';
  static const calls = '/calls';
  static const monitoring = '/monitoring';

  /// Fifth tab: the "More" menu for Admin, the Profile screen for Staff.
  static const more = '/more';

  // Inside the fifth tab.
  static const profile = '/more/profile';

  /// Staff management: Admin only (see RoleGuard).
  static const staff = '/more/staff';
  static const staffNew = '/more/staff/new';
  static String staffDetail(int id) => '/more/staff/$id';
  static String staffEdit(int id) => '/more/staff/$id/edit';

  /// Pipeline management: Admin only (see RoleGuard).
  static const pipelines = '/more/pipelines';

  // Full-screen detail and form screens (above the tabs, reachable from any tab).
  static const leadNew = '/leads/new';
  static String leadDetail(int id) => '/leads/$id';
  static String leadEdit(int id) => '/leads/$id/edit';
  static String callDetail(String uniqueCallId) => '/calls/$uniqueCallId';
  static String callComplete(String uniqueCallId) => '/calls/$uniqueCallId/complete';

  static const initial = dashboard;
}
