import 'package:flutter/services.dart';

import '../models/monitoring_event.dart';

/// What the background worker needs from the native monitoring service.
abstract interface class MonitoringHost {
  /// Receives native call events, in the order they happened.
  set onEvent(void Function(MonitoringEvent event) handler);

  /// Tells the service to start delivering events (it buffers until then).
  Future<void> ready();

  /// Shows a result on the Monitoring screen (and in Logcat).
  Future<void> report(String type, Map<String, Object?> fields);

  /// Switches monitoring off, e.g. when nobody is signed in.
  Future<void> stopMonitoring(String reason);
}

/// [MonitoringHost] over the `caller/monitoring/background` channel of the
/// background engine (`BackgroundEngine.kt`).
class ChannelMonitoringHost implements MonitoringHost {
  static const _channel = MethodChannel('caller/monitoring/background');

  @override
  set onEvent(void Function(MonitoringEvent event) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'event') handler(MonitoringEvent.fromMap(call.arguments as Map<Object?, Object?>));
    });
  }

  @override
  Future<void> ready() => _channel.invokeMethod<void>('ready');

  @override
  Future<void> report(String type, Map<String, Object?> fields) =>
      _channel.invokeMethod<void>('report', {...fields, 'type': type});

  @override
  Future<void> stopMonitoring(String reason) => _channel.invokeMethod<void>('stopMonitoring', {'reason': reason});
}
