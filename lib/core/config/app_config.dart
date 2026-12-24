import 'package:flutter/foundation.dart';

/// Build-time configuration.
///
/// Values come from `--dart-define-from-file=env/<name>.json`, for example:
///
///     flutter run --dart-define-from-file=env/dev.json
///
/// Copy `env/example.json` to `env/dev.json` and set `API_BASE_URL`.
/// Never hardcode a server address anywhere else in the app.
class AppConfig {
  AppConfig._();

  /// Base URL of the Django API, including the `/api` prefix,
  /// e.g. `http://10.0.2.2:8000/api` (Android emulator → host machine).
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Optional: the WebSocket address. Normally derived from [apiBaseUrl]
  /// (see [wsUri]).
  static const String wsUrlOverride = String.fromEnvironment('WS_URL');

  /// The phone's live connection, `ws/calls/` on the same server:
  /// `http://host:8000/api` → `ws://host:8000/ws/calls/`.
  static Uri get wsUri => deriveWsUri(baseUrl, wsUrlOverride);

  @visibleForTesting
  static Uri deriveWsUri(String apiBase, String override) {
    if (override.isNotEmpty) return Uri.parse(override);
    final api = Uri.parse(apiBase);
    var path = api.path.endsWith('/') ? api.path.substring(0, api.path.length - 1) : api.path;
    if (path.endsWith('/api')) path = path.substring(0, path.length - 4);
    return api.replace(scheme: api.scheme == 'https' ? 'wss' : 'ws', path: '$path/ws/calls/');
  }

  /// `dev`, `staging` or `prod`.
  static const String environment = String.fromEnvironment('ENV', defaultValue: 'dev');

  static bool get isDev => environment == 'dev';

  /// [apiBaseUrl] without a trailing slash; endpoint paths start with `/`.
  static String get baseUrl =>
      apiBaseUrl.endsWith('/') ? apiBaseUrl.substring(0, apiBaseUrl.length - 1) : apiBaseUrl;

  /// Returns a message describing what is wrong, or `null` when the
  /// configuration is usable. Checked once at startup.
  static String? validate() {
    if (apiBaseUrl.isEmpty) {
      return 'API_BASE_URL is not set.\n\n'
          'Run the app with:\n'
          'flutter run --dart-define-from-file=env/dev.json';
    }
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'API_BASE_URL is not a valid URL: "$apiBaseUrl"';
    }
    final apiProblem = checkScheme(uri, isRelease: kReleaseMode);
    if (apiProblem != null) return apiProblem;
    return checkWsScheme(wsUri, isRelease: kReleaseMode);
  }

  /// Same rule for the WebSocket: `wss://` in release builds.
  @visibleForTesting
  static String? checkWsScheme(Uri uri, {required bool isRelease}) {
    if ((uri.scheme != 'wss' && (isRelease || uri.scheme != 'ws')) || uri.host.isEmpty) {
      return 'WS_URL must start with wss:// (ws:// is allowed only in debug builds); '
          'found "$uri".';
    }
    return null;
  }

  /// Release builds talk to the server over HTTPS only (plain HTTP is
  /// allowed in debug builds, for a backend on the developer's PC).
  @visibleForTesting
  static String? checkScheme(Uri uri, {required bool isRelease}) {
    if (uri.scheme != 'https' && (isRelease || uri.scheme != 'http')) {
      return 'API_BASE_URL must start with https:// (http:// is allowed only in debug builds); '
          'found "${uri.scheme}://".\n\n'
          'Build with an env file such as env/prod.json that has an https address.';
    }
    return null;
  }
}
