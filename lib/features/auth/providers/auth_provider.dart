import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/permissions/role.dart';
import '../models/user.dart';
import '../services/auth_service.dart';

enum AuthStatus {
  /// Checking the stored session at startup.
  unknown,
  authenticated,
  unauthenticated,
}

/// Holds who is logged in. The router listens to it to redirect between the
/// login screen and the app.
class AuthProvider extends ChangeNotifier {
  /// [beforeSignOut] runs before the tokens are removed, at logout and when
  /// the session expires. It stops call monitoring, so monitoring never
  /// outlives a session.
  AuthProvider(this._service, {Stream<void>? sessionExpired, this._beforeSignOut}) {
    _sessionSub = (sessionExpired ?? ApiClient.sessionExpired).listen((_) => _onSessionExpired());
  }

  final AuthService _service;
  final Future<void> Function()? _beforeSignOut;
  late final StreamSubscription<void> _sessionSub;

  AuthStatus _status = AuthStatus.unknown;
  User? _user;
  bool _isSubmitting = false;
  String? _loginError;
  String? _notice;

  AuthStatus get status => _status;
  User? get user => _user;
  Role? get role => _user?.role;
  bool get isAdmin => _user?.isAdmin ?? false;
  bool get isSubmitting => _isSubmitting;

  /// Why the last login attempt failed.
  String? get loginError => _loginError;

  /// Information for the login screen, e.g. "your session expired".
  String? get notice => _notice;

  /// Checks the stored session at startup.
  ///
  /// * No stored tokens → logged out.
  /// * `/auth/me/` succeeds → logged in with fresh user data.
  /// * 401/403 (expired, revoked or deactivated) → session cleared.
  /// * Offline or a server error → logged in with the cached user if there is
  ///   one, so staff can still reach their screens; requests retry later.
  Future<void> restoreSession() async {
    if (!await _service.hasStoredSession()) {
      _setLoggedOut();
      return;
    }
    try {
      _user = await _service.fetchCurrentUser();
      _status = AuthStatus.authenticated;
    } on ApiException catch (e) {
      final rejected = e.statusCode == 401 || e.statusCode == 403;
      final cached = rejected ? null : await _service.cachedUser();
      if (cached != null) {
        _user = cached;
        _status = AuthStatus.authenticated;
      } else {
        if (rejected) await _service.clearSession();
        _setLoggedOut(notice: rejected ? _sessionEndedMessage : e.message, notify: false);
      }
    }
    notifyListeners();
  }

  /// Returns `true` on success. On failure [loginError] explains why.
  Future<bool> login(String email, String password) async {
    if (_isSubmitting) return false;
    _isSubmitting = true;
    _loginError = null;
    _notice = null;
    notifyListeners();
    try {
      _user = await _service.login(email: email, password: password);
      _status = AuthStatus.authenticated;
      return true;
    } on ApiException catch (e) {
      _loginError = _loginMessage(e);
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    if (_status == AuthStatus.unauthenticated) return;
    await _runBeforeSignOut();
    await _service.logout();
    _setLoggedOut();
  }

  /// Re-reads the user from the server (e.g. after pull-to-refresh on Profile).
  Future<void> reloadUser() async {
    try {
      _user = await _service.fetchCurrentUser();
      notifyListeners();
    } on ApiException {
      // A rejected session is handled through the sessionExpired stream.
    }
  }

  static const _sessionEndedMessage = 'Your session has ended. Please log in again.';

  Future<void> _onSessionExpired() async {
    if (_status == AuthStatus.unauthenticated) return;
    await _runBeforeSignOut();
    await _service.clearSession();
    _setLoggedOut(notice: _sessionEndedMessage);
  }

  /// Signing out must never fail because of it.
  Future<void> _runBeforeSignOut() async {
    try {
      await _beforeSignOut?.call();
    } on Object catch (e) {
      debugPrint('[Auth] before sign-out step failed: $e');
    }
  }

  void _setLoggedOut({String? notice, bool notify = true}) {
    _user = null;
    _status = AuthStatus.unauthenticated;
    _notice = notice;
    if (notify) notifyListeners();
  }

  String _loginMessage(ApiException e) {
    switch (e.code) {
      case ApiErrorCode.invalidCredentials:
        return 'Incorrect email or password.';
      case ApiErrorCode.accountDisabled:
        return 'This account has been deactivated. Contact your admin.';
      case ApiErrorCode.throttled:
        return 'Too many login attempts. Wait a minute and try again.';
      default:
        return e.message;
    }
  }

  @override
  void dispose() {
    _sessionSub.cancel();
    super.dispose();
  }
}
