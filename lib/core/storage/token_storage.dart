import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure, persistent storage for the JWT pair and the signed-in user.
///
/// Backed by the Android Keystore through flutter_secure_storage. The
/// background monitoring engine (phase 5) reads and writes the same keys, so
/// always read the current value from here instead of caching tokens.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _accessKey = 'auth.access';
  static const _refreshKey = 'auth.refresh';
  static const _userKey = 'auth.user';

  Future<String?> readAccessToken() => _storage.read(key: _accessKey);

  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);

  Future<void> saveTokens({required String access, required String refresh}) async {
    // Refresh first: if the app dies between the two writes, the stored
    // refresh token is still the live one and can mint a new access token.
    await _storage.write(key: _refreshKey, value: refresh);
    await _storage.write(key: _accessKey, value: access);
  }

  Future<Map<String, dynamic>?> readUserJson() async {
    final raw = await _storage.read(key: _userKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> saveUserJson(Map<String, dynamic> json) =>
      _storage.write(key: _userKey, value: jsonEncode(json));

  /// Removes the tokens and the cached user (logout or session expiry).
  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _userKey);
  }
}
