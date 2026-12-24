import 'package:dio/dio.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/api/api_interceptor.dart';
import '../../../core/storage/token_storage.dart';
import '../models/user.dart';

/// Login, logout and the current user. Throws `ApiException` on failure.
class AuthService {
  AuthService(this._storage);

  final TokenStorage _storage;

  /// `POST /auth/login/` with email + password → stores the tokens and the
  /// user. The backend matches the email without regard to case.
  Future<User> login({required String email, required String password}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(
        ApiEndpoints.login,
        data: {'email': email.trim(), 'password': password},
        options: Options(extra: {AuthInterceptor.skipAuthKey: true}),
      );
      final data = response.data!;
      final user = User.fromJson(data['user'] as Map<String, dynamic>);
      await _storage.saveTokens(
        access: data['access'] as String,
        refresh: data['refresh'] as String,
      );
      await _storage.saveUserJson(user.toJson());
      return user;
    });
  }

  /// `GET /auth/me/` → refreshes the cached user (role, active flag, name).
  Future<User> fetchCurrentUser() {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.me);
      final user = User.fromJson(response.data!);
      await _storage.saveUserJson(user.toJson());
      return user;
    });
  }

  /// Whether tokens from an earlier login are stored on this device.
  Future<bool> hasStoredSession() async => await _storage.readRefreshToken() != null;

  /// The user saved at the last login or `/me` call, for starting offline.
  Future<User?> cachedUser() async {
    final json = await _storage.readUserJson();
    if (json == null) return null;
    try {
      return User.fromJson(json);
    } on Object {
      return null;
    }
  }

  /// `POST /auth/logout/` (blacklists the refresh token), then clears the
  /// device. The local session is always cleared, even when offline.
  Future<void> logout() async {
    final refresh = await _storage.readRefreshToken();
    try {
      if (refresh != null) {
        await ApiClient.dio.post<void>(ApiEndpoints.logout, data: {'refresh': refresh});
      }
    } on DioException {
      // Best effort: the token is removed from the device below either way.
    } finally {
      await _storage.clear();
    }
  }

  /// Removes the local session without calling the server.
  Future<void> clearSession() => _storage.clear();
}
