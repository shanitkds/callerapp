/// The only two roles in the system (PROJECT_PLAN.md, section 3).
enum Role {
  admin('ADMIN', 'Admin'),
  staff('STAFF', 'Staff');

  const Role(this.apiValue, this.label);

  /// The value the backend sends in `role`.
  final String apiValue;
  final String label;

  /// Throws [FormatException] for an unknown role, so an unexpected value
  /// never silently gets access.
  static Role fromApi(String? value) {
    for (final role in Role.values) {
      if (role.apiValue == value) return role;
    }
    throw FormatException('Unknown role: $value');
  }
}
