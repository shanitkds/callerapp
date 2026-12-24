import 'package:app/core/permissions/role.dart';
import 'package:app/core/permissions/role_guard.dart';
import 'package:app/core/routing/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? go(String location, {bool restoring = false, Role? role}) =>
      RoleGuard.redirect(isRestoring: restoring, role: role, location: location);

  test('while the session is being checked everything goes to splash', () {
    expect(go(AppRoutes.dashboard, restoring: true), AppRoutes.splash);
    expect(go(AppRoutes.splash, restoring: true), isNull);
  });

  test('logged out users can only open login', () {
    expect(go(AppRoutes.dashboard), AppRoutes.login);
    expect(go(AppRoutes.staff), AppRoutes.login);
    expect(go(AppRoutes.login), isNull);
  });

  test('logged in users skip login and splash', () {
    for (final role in Role.values) {
      expect(go(AppRoutes.login, role: role), AppRoutes.dashboard);
      expect(go(AppRoutes.splash, role: role), AppRoutes.dashboard);
      expect(go(AppRoutes.leads, role: role), isNull);
      expect(go(AppRoutes.more, role: role), isNull);
      expect(go(AppRoutes.profile, role: role), isNull);
    }
  });

  test('staff and pipeline management are Admin only, including every sub-path', () {
    final adminPaths = [
      AppRoutes.staff,
      AppRoutes.staffNew,
      AppRoutes.staffDetail(3),
      AppRoutes.staffEdit(3),
      AppRoutes.pipelines,
    ];
    for (final path in adminPaths) {
      expect(go(path, role: Role.staff), AppRoutes.dashboard, reason: path);
      expect(go(path, role: Role.admin), isNull, reason: path);
    }
    // A path that merely starts with the same letters is not caught.
    expect(RoleGuard.canOpen(Role.staff, '/more/staffing'), isTrue);
  });

  test('navigation: Admin gets More, Staff gets Profile', () {
    expect(RoleGuard.navItemsFor(Role.admin).map((i) => i.label).last, 'More');
    expect(RoleGuard.navItemsFor(Role.staff).map((i) => i.label).last, 'Profile');
    expect(RoleGuard.navItemsFor(Role.admin), hasLength(5));
    expect(RoleGuard.navItemsFor(Role.staff), hasLength(5));
  });

  test('unknown roles from the API are rejected', () {
    expect(() => Role.fromApi('SUPERUSER'), throwsFormatException);
    expect(Role.fromApi('ADMIN'), Role.admin);
    expect(Role.fromApi('STAFF'), Role.staff);
  });
}
