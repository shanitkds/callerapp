import 'package:app/core/permissions/role.dart';
import 'package:app/features/auth/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shape of accounts.serializers.UserSerializer.
const _apiUser = {
  'id': 7,
  'name': 'Asha Menon',
  'username': 'asha',
  'email': 'asha@example.com',
  'phone': '+919876543210',
  'role': 'STAFF',
  'is_active': true,
  'last_login': '2026-12-20T09:15:00+05:30',
  'created_at': '2026-12-01T04:00:00Z',
  'updated_at': '2026-12-01T04:00:00Z',
};

void main() {
  test('parses the API user', () {
    final user = User.fromJson(_apiUser);

    expect(user.id, 7);
    expect(user.role, Role.staff);
    expect(user.isAdmin, isFalse);
    expect(user.initials, 'AM');
    expect(user.createdAt!.toUtc(), DateTime.utc(2026, 12, 1, 4));
  });

  test('round-trips through the cached JSON', () {
    final user = User.fromJson(_apiUser);
    final again = User.fromJson(user.toJson());

    expect(again.username, user.username);
    expect(again.role, user.role);
    expect(again.lastLogin, user.lastLogin);
  });

  test('falls back to the username when the name is empty', () {
    final user = User.fromJson({..._apiUser, 'name': '', 'role': 'ADMIN'});

    expect(user.displayName, 'asha');
    expect(user.initials, 'A');
    expect(user.isAdmin, isTrue);
  });
}
