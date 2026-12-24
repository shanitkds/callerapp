import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../features/auth/models/user.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/calls/models/call_record.dart';
import '../../features/calls/providers/call_provider.dart';
import '../../features/calls/screens/call_detail_screen.dart';
import '../../features/calls/screens/call_list_screen.dart';
import '../../features/calls/screens/post_call_form_screen.dart';
import '../../features/dashboard/providers/dashboard_provider.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/leads/models/lead.dart';
import '../../features/leads/screens/lead_detail_screen.dart';
import '../../features/leads/screens/lead_form_screen.dart';
import '../../features/leads/screens/lead_list_screen.dart';
import '../../features/monitoring/screens/monitoring_screen.dart';
import '../../features/pipelines/screens/pipeline_list_screen.dart';
import '../../features/profile/screens/more_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/staff/screens/staff_detail_screen.dart';
import '../../features/staff/screens/staff_form_screen.dart';
import '../../features/staff/screens/staff_list_screen.dart';
import '../../shared/widgets/state_views.dart';
import '../permissions/role_guard.dart';
import 'app_routes.dart';
import 'app_shell.dart';

/// Builds the app's single [GoRouter].
///
/// * [RoleGuard.redirect] runs on every navigation and whenever
///   [AuthProvider] changes, so login, logout, session expiry and
///   Admin-only paths are all handled in one place.
/// * The main tabs share one shell; each tab keeps its own stack, and
///   detail screens open inside their tab.
class AppRouter {
  AppRouter._();

  static GoRouter create(AuthProvider auth) {
    return GoRouter(
      initialLocation: AppRoutes.splash,
      refreshListenable: auth,
      redirect: (context, state) => RoleGuard.redirect(
        isRestoring: auth.status == AuthStatus.unknown,
        role: auth.role,
        location: state.matchedLocation,
      ),
      routes: [
        GoRoute(path: AppRoutes.splash, builder: (context, state) => const SplashScreen()),
        GoRoute(path: AppRoutes.login, builder: (context, state) => const LoginScreen()),
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppShell(
            navigationShell: navigationShell,
            items: RoleGuard.navItemsFor(auth.role),
            onBranchSelected: (shellContext, index) => _refreshBranch(shellContext, index, auth),
          ),
          branches: [
            _tab(AppRoutes.dashboard, const DashboardScreen()),
            _tab(AppRoutes.leads, const LeadListScreen()),
            _tab(AppRoutes.calls, const CallListScreen()),
            _tab(AppRoutes.monitoring, const MonitoringScreen()),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: AppRoutes.more,
                  // Admin gets the menu; Staff get their profile directly.
                  builder: (context, state) => auth.isAdmin ? const MoreScreen() : const ProfileScreen(),
                  routes: [
                    GoRoute(path: 'profile', builder: (context, state) => const ProfileScreen()),
                    // Admin only (RoleGuard).
                    GoRoute(path: 'pipelines', builder: (context, state) => const PipelineListScreen()),
                    // Admin only (RoleGuard).
                    GoRoute(
                      path: 'staff',
                      builder: (context, state) => const StaffListScreen(),
                      routes: [
                        GoRoute(path: 'new', builder: (context, state) => const StaffFormScreen()),
                        GoRoute(
                          path: ':id',
                          builder: (context, state) => _withId(
                            state,
                            (id) => StaffDetailScreen(staffId: id),
                          ),
                          routes: [
                            GoRoute(
                              path: 'edit',
                              builder: (context, state) => _withId(
                                state,
                                (id) => StaffFormScreen(staffId: id, initial: state.extra as User?),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        // Lead and call screens open full screen above the tabs, so they can
        // be reached from any tab (dashboard, lead history, call list) and
        // from a notification deep link. `new` is listed before `:id`.
        GoRoute(path: AppRoutes.leadNew, builder: (context, state) => const LeadFormScreen()),
        GoRoute(
          path: '${AppRoutes.leads}/:id',
          builder: (context, state) => _withId(state, (id) => LeadDetailScreen(leadId: id)),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (context, state) => _withId(
                state,
                (id) => LeadFormScreen(leadId: id, initial: state.extra as Lead?),
              ),
            ),
          ],
        ),
        GoRoute(
          path: '${AppRoutes.calls}/:uuid',
          builder: (context, state) => CallDetailScreen(
            uniqueCallId: state.pathParameters['uuid']!,
            initial: state.extra as CallRecord?,
          ),
          routes: [
            GoRoute(
              path: 'complete',
              builder: (context, state) => PostCallFormScreen(
                uniqueCallId: state.pathParameters['uuid']!,
                initial: state.extra as CallRecord?,
              ),
            ),
          ],
        ),
      ],
      errorBuilder: (context, state) => Scaffold(
        appBar: AppBar(),
        body: const EmptyView(icon: Icons.link_off, title: 'Page not found'),
      ),
    );
  }

  static void _refreshBranch(BuildContext context, int index, AuthProvider auth) {
    switch (index) {
      case 0:
        context.read<DashboardProvider>().load(isAdmin: auth.isAdmin);
      case 2:
        context.read<CallProvider>().refresh();
    }
  }

  static StatefulShellBranch _tab(String path, Widget screen) {
    return StatefulShellBranch(
      routes: [GoRoute(path: path, builder: (context, state) => screen)],
    );
  }

  /// Parses the `:id` path parameter; a malformed id shows "not found".
  static Widget _withId(GoRouterState state, Widget Function(int id) build) {
    final id = int.tryParse(state.pathParameters['id'] ?? '');
    if (id == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyView(icon: Icons.link_off, title: 'Page not found'),
      );
    }
    return build(id);
  }
}
