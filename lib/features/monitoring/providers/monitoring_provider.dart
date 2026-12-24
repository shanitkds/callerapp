import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../../calls/models/call_filters.dart';
import '../../calls/models/call_record.dart';
import '../../calls/services/call_service.dart';
import '../models/monitoring_event.dart';
import '../models/monitoring_status.dart';
import '../models/phone_access.dart';
import '../services/call_event_outbox.dart';
import '../services/native_call_bridge.dart';

/// Monitoring on/off (asking for the permissions on start), sending status,
/// and forms still to fill in. Live events keep these up to date.
class MonitoringProvider extends ChangeNotifier {
  MonitoringProvider(this._bridge, this._calls, this._outbox);

  static const _maxEvents = 50;
  static const _formsShown = 5;

  final NativeCallBridge _bridge;
  final CallService _calls;
  final CallEventOutbox _outbox;
  StreamSubscription<MonitoringEvent>? _sub;

  MonitoringStatus? _status;
  List<MonitoringEvent> _events = const [];
  bool _isBusy = false;
  String? _error;
  String? _notice;

  /// The item whose settings page is open, and the state the user went to set.
  ({PhoneAccess access, bool on})? _awaiting;
  int _unsent = 0;
  List<CallRecord> _pendingForms = const [];
  int _pendingFormCount = 0;
  bool _disposed = false;

  /// `null` until first loaded.
  MonitoringStatus? get status => _status;
  List<MonitoringEvent> get events => _events;
  bool get isBusy => _isBusy;
  String? get error => _error;

  /// Shown when the user is back from a settings page and the item did not
  /// change: where its switch is.
  String? get notice => _notice;

  /// Call events on this phone not yet accepted by the server.
  int get unsent => _unsent;

  /// The newest calls whose post-call form is still to be filled in.
  List<CallRecord> get pendingForms => _pendingForms;
  int get pendingFormCount => _pendingFormCount;

  /// Reads the status and the events from before the screen opened, then
  /// follows live events.
  Future<void> load() async {
    _sub ??= _bridge.events.listen(_onEvent, onError: (Object e) {
      _error = 'Live updates stopped: $e';
      _notify();
    });
    try {
      _status = await _bridge.status();
      final recent = await _bridge.recentEvents();
      if (recent.isNotEmpty) _events = recent.where((e) => !e.isStatusOnly).toList();
    } on MonitoringException catch (e) {
      _error = e.message;
    }
    _notify();
    await Future.wait([_loadUnsent(), loadPendingForms()]);
  }

  Future<void> refreshStatus() async {
    await _run(_bridge.status);
    final awaiting = _awaiting;
    final status = _status;
    if (awaiting != null && status != null) {
      _awaiting = null;
      _notice = awaiting.access.isOn(status) == awaiting.on
          ? null
          : '${awaiting.access.title} is still ${awaiting.on ? 'off' : 'on'}. ${awaiting.access.settingsHint}';
      _notify();
    }
    await _loadUnsent();
  }

  /// Asks for what monitoring needs, then starts it:
  /// 1. the runtime permissions (phone state, call log, notifications);
  /// 2. the caller-ID role, if this Android offers it;
  /// 3. starts, then opens "Display over other apps" (the caller popup) and
  ///    the battery-limits dialog, each only if not yet allowed.
  ///
  /// Only the phone permission is required. If it was denied with "don't
  /// ask again", the app settings are opened instead.
  Future<void> start() => _run(() async {
        var status = _status ?? await _bridge.status();
        if (!status.allPermissionsGranted) status = await _bridge.requestPermissions();
        if (!status.phoneStatePermission) {
          if (status.blockedPermissions.isNotEmpty) {
            await _bridge.openAppSettings();
            throw const MonitoringException(
              'Turn on the Phone permission under Permissions, then press Start monitoring again.',
            );
          }
          throw const MonitoringException('Monitoring needs the Phone permission to detect calls.');
        }
        if (status.screeningRoleAvailable && !status.screeningRoleHeld) {
          status = await _bridge.requestScreeningRole();
        }
        status = await _bridge.start();
        if (status.running) {
          // Both open system screens; the battery dialog lands on top of the
          // overlay setting, and the status is re-read when the user is back.
          if (!status.overlayPermission) await _bridge.requestOverlayPermission();
          if (!status.batteryOptimizationIgnored) await _bridge.requestBatteryExemption();
        }
        return status;
      });

  Future<void> stop() => _run(() async {
        await _bridge.stop();
        return _bridge.status();
      });

  /// A switch of the "Phone access" list.
  ///
  /// On: asks for it in the app. If Android no longer shows the dialog
  /// ("don't ask again"), its settings page is opened instead.
  /// Off: opens its settings page, because an app can't revoke its own
  /// access. The switch follows once the user is back (see [refreshStatus]).
  Future<void> setAccess(PhoneAccess access, bool on) async {
    _notice = null;
    if (!on) {
      await _openAccessSettings(access, on: false);
      return;
    }
    await _run(() async {
      final status = await _bridge.requestAccess(access);
      if (!access.isOn(status) && status.blockedPermissions.contains(access.permissionName)) {
        await _openAccessSettings(access, on: true);
      }
      return status;
    });
  }

  Future<void> _openAccessSettings(PhoneAccess access, {required bool on}) async {
    try {
      _awaiting = (access: access, on: on);
      await _bridge.openAccessSettings(access);
    } on MonitoringException catch (e) {
      _awaiting = null;
      _error = e.message;
    }
    _notify();
  }

  Future<void> loadPendingForms() async {
    try {
      final page = await _calls.list(pageSize: _formsShown, filters: const CallFilters(status: 'FORM_PENDING'));
      _pendingForms = page.results;
      _pendingFormCount = page.count;
      _notify();
    } on ApiException {
      // Shown again on the next refresh; the Calls tab has the full list.
    }
  }

  Future<void> _loadUnsent() async {
    if (_status?.supported != true) return;
    try {
      _unsent = await _outbox.count();
      _notify();
    } on Object catch (e) {
      debugPrint('[Monitor] outbox not readable: $e');
    }
  }

  Future<void> _run(Future<MonitoringStatus> Function() action) async {
    if (_isBusy) return;
    _isBusy = true;
    _error = null;
    _notify();
    try {
      _status = await action();
    } on MonitoringException catch (e) {
      _error = e.message;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void _onEvent(MonitoringEvent event) {
    if (event.type == 'sync_status' || event.type == 'sync_waiting') {
      final wasUnsent = _unsent;
      _unsent = event.pending ?? _unsent;
      // Everything was just sent: a call may now be waiting for its form.
      if (_unsent == 0 && wasUnsent != 0) loadPendingForms();
    }
    if (!event.isStatusOnly) _events = [event, ..._events.take(_maxEvents - 1)];
    _notify();

    switch (event.type) {
      case 'monitoring_started' || 'monitoring_stopped' || 'error':
        refreshStatus();
      case 'caller_identified' || 'form_pending':
        loadPendingForms();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
