import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../routing/app_shell.dart';
import 'role.dart';

/// The single place that decides what each role may open.
///
/// * The router calls [redirect] on every navigation and whenever the auth
///   state changes.
/// * The bottom navigation is built from [navItemsFor].
///
/// Screens never check roles themselves. This only controls what the app
/// shows: the backend enforces every permission again on each request.
class RoleGuard {
  RoleGuard._();

  /// Paths only Admin may open (each prefix covers its sub-paths).
  static const _adminOnly = [AppRoutes.staff, AppRoutes.pipelines];

  /// Returns the path to send the user to, or `null` to allow [location].
  ///
  /// [isRestoring] is true while the stored session is being checked at
  /// startup. [role] is `null` when nobody is logged in.
  static String? redirect({
    required bool isRestoring,
    required Role? role,
    required String location,
  }) {
    if (isRestoring) {
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    }

    if (role == null) {
      return location == AppRoutes.login ? null : AppRoutes.login;
    }

    if (location == AppRoutes.login || location == AppRoutes.splash) {
      return AppRoutes.initial;
    }

    if (!canOpen(role, location)) return AppRoutes.initial;
    return null;
  }

  static bool canOpen(Role role, String location) {
    if (role == Role.admin) return true;
    return !_adminOnly.any((path) => location == path || location.startsWith('$path/'));
  }

  /// Bottom-navigation tabs, in the order of the router's shell branches.
  static List<NavItem> navItemsFor(Role? role) {
    return [
      const NavItem(label: 'Dashboard', icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard),
      const NavItem(label: 'Leads', icon: Icons.people_outline, selectedIcon: Icons.people),
      const NavItem(label: 'Calls', icon: Icons.call_outlined, selectedIcon: Icons.call),
      const NavItem(label: 'Monitor', icon: Icons.sensors_outlined, selectedIcon: Icons.sensors),
      if (role == Role.admin)
        const NavItem(label: 'More', icon: Icons.menu, selectedIcon: Icons.menu_open)
      else
        const NavItem(label: 'Profile', icon: Icons.person_outline, selectedIcon: Icons.person),
    ];
  }
}
