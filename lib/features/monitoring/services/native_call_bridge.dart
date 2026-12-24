import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/monitoring_event.dart';
import '../models/monitoring_status.dart';
import '../models/phone_access.dart';

/// A monitoring request the phone refused, e.g. a missing permission.
class MonitoringException implements Exception {
  const MonitoringException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The Dart side of the Kotlin monitoring code (`MainActivity.kt`).
///
/// Monitoring is device-only: these calls never reach the server. Off
/// Android, every call answers "unsupported" instead of failing.
class NativeCallBridge {
  static const _methods = MethodChannel('caller/monitoring');
  static const _events = EventChannel('caller/monitoring/events');

  bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Stream<MonitoringEvent>? _stream;
  StreamController<String>? _routes;

  /// Live events while the app is open.
  Stream<MonitoringEvent> get events {
    if (!isAndroid) return const Stream.empty();
    return _stream ??= _events
        .receiveBroadcastStream()
        .map((event) => MonitoringEvent.fromMap(event as Map<Object?, Object?>))
        .asBroadcastStream();
  }

  Future<MonitoringStatus> status() => _status('status');

  Future<MonitoringStatus> start() => _status('start');

  /// Also called at logout; never throws.
  Future<void> stop() async {
    try {
      await _status('stop');
    } on MonitoringException {
      // Nothing was running.
    }
  }

  /// Asks for the phone, call log and (Android 13+) notification permissions.
  Future<MonitoringStatus> requestPermissions() => _status('requestPermissions');

  /// Asks Android to make this app the call-screening (caller ID) app.
  Future<MonitoringStatus> requestScreeningRole() => _status('requestScreeningRole');

  /// Opens the system dialog; read [status] again when the app resumes.
  Future<void> requestBatteryExemption() => _invoke<bool>('requestBatteryExemption');

  Future<void> openAppSettings() => _invoke<bool>('openAppSettings');

  /// Opens the "Display over other apps" setting; read [status] again when
  /// the app resumes.
  Future<void> requestOverlayPermission() => _invoke<bool>('requestOverlayPermission');

  /// Switches one item of the "Phone access" list on: its permission
  /// dialog, the caller-ID role request, or its system screen (then read
  /// [status] again when the app resumes).
  Future<MonitoringStatus> requestAccess(PhoneAccess access) => _status('requestAccess', {'access': access.name});

  /// Opens the Android settings page of one item, where the user switches it
  /// off. An app can't revoke its own access.
  Future<void> openAccessSettings(PhoneAccess access) =>
      _invoke<bool>('openAccessSettings', {'access': access.name});

  /// Events from before the screen opened, newest first.
  Future<List<MonitoringEvent>> recentEvents() async {
    final list = await _invoke<List<Object?>>('recentEvents');
    return [for (final e in list ?? const []) MonitoringEvent.fromMap(e as Map<Object?, Object?>)];
  }

  /// Screens opened from a tapped notification while the app is running
  /// (`/calls/<id>` or `/calls/<id>/complete`).
  Stream<String> get notificationRoutes {
    if (!isAndroid) return const Stream.empty();
    if (_routes == null) {
      _routes = StreamController<String>.broadcast();
      _methods.setMethodCallHandler((call) async {
        if (call.method == 'openRoute' && call.arguments is String) _routes!.add(call.arguments as String);
      });
    }
    return _routes!.stream;
  }

  /// The screen of the notification that started the app, once.
  Future<String?> takeLaunchRoute() async {
    try {
      return await _invoke<String>('takeRoute');
    } on MonitoringException {
      return null;
    }
  }

  /// Removes the "complete the call record" notification once it is saved.
  Future<void> dismissCallNotification(String callId) => _quietly('dismissCallNotification', {'callId': callId});

  /// At logout: removes every caller-ID and post-call notification.
  Future<void> clearCallNotifications() => _quietly('clearCallNotifications');

  Future<void> _quietly(String method, [Map<String, Object?>? args]) async {
    if (!isAndroid) return;
    try {
      await _methods.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Not available (tests, other platforms).
    } on PlatformException {
      // A notification that can't be removed is harmless.
    }
  }

  Future<MonitoringStatus> _status(String method, [Map<String, Object?>? args]) async {
    if (!isAndroid) return const MonitoringStatus.unsupported();
    try {
      final map = await _methods.invokeMapMethod<Object?, Object?>(method, args);
      return map == null ? const MonitoringStatus.unsupported() : MonitoringStatus.fromMap(map);
    } on MissingPluginException {
      return const MonitoringStatus.unsupported();
    } on PlatformException catch (e) {
      throw MonitoringException(e.message ?? 'The phone refused the request (${e.code}).');
    }
  }

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    if (!isAndroid) return null;
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      throw MonitoringException(e.message ?? 'The phone refused the request (${e.code}).');
    }
  }
}
