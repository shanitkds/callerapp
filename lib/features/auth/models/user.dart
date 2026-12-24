import '../../../core/permissions/role.dart';

/// The signed-in account, as returned by `/auth/login/` and `/auth/me/`
/// (accounts.serializers.UserSerializer).
class User {
  const User({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    required this.phone,
    required this.role,
    required this.isActive,
    this.lastLogin,
    this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int,
      name: (json['name'] as String?) ?? '',
      username: json['username'] as String,
      email: (json['email'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      role: Role.fromApi(json['role'] as String?),
      isActive: (json['is_active'] as bool?) ?? true,
      lastLogin: _parseDate(json['last_login']),
      createdAt: _parseDate(json['created_at']),
    );
  }

  final int id;
  final String name;
  final String username;
  final String email;
  final String phone;
  final Role role;
  final bool isActive;
  final DateTime? lastLogin;
  final DateTime? createdAt;

  bool get isAdmin => role == Role.admin;

  /// The name to show; falls back to the username.
  String get displayName => name.trim().isEmpty ? username : name;

  /// Up to two initials for an avatar.
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Same keys as the API, so a cached copy can be read with [User.fromJson].
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'email': email,
        'phone': phone,
        'role': role.apiValue,
        'is_active': isActive,
        'last_login': lastLogin?.toUtc().toIso8601String(),
        'created_at': createdAt?.toUtc().toIso8601String(),
      };

  static DateTime? _parseDate(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}
