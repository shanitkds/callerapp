import 'package:flutter/material.dart';

import 'monitoring_status.dart';

/// One switch of the Monitoring screen's "Phone access" list.
///
/// [name] is the key the native side knows (`MainActivity.requestAccess`).
enum PhoneAccess {
  phone('Phone', 'Required. Detects when a call rings, is answered and ends.', Icons.phone_in_talk_outlined),
  callLog('Call log', 'The caller\'s number on Android 12+, and missed or rejected.', Icons.history),
  notifications('Notifications', 'Caller ID and "complete the call record" alerts.', Icons.notifications_outlined),
  callerId('Caller ID', 'Shows the number while the phone is still ringing.', Icons.badge_outlined),
  overlay('Display over other apps', 'The customer card over the call screen.', Icons.picture_in_picture_alt_outlined),
  battery('No battery limits', 'Keeps monitoring running when the screen is off.', Icons.battery_charging_full);

  const PhoneAccess(this.title, this.purpose, this.icon);

  final String title;
  final String purpose;
  final IconData icon;

  bool isOn(MonitoringStatus s) => switch (this) {
        phone => s.phoneStatePermission,
        callLog => s.callLogPermission,
        notifications => s.notificationPermission,
        callerId => s.screeningRoleHeld,
        overlay => s.overlayPermission,
        battery => s.batteryOptimizationIgnored,
      };

  /// Caller ID needs Android 10+ and a phone that offers the role.
  bool isAvailable(MonitoringStatus s) => this != callerId || s.screeningRoleAvailable;

  /// Where Android's settings put the switch, for the message shown after
  /// opening them.
  String get settingsHint => switch (this) {
        phone || callLog => 'Open Permissions, then switch $title.',
        notifications => 'Switch notifications for Caller.',
        callerId => 'Open "Caller ID & spam app" and pick another app or none.',
        overlay => 'Switch "Allow display over other apps".',
        battery => 'Show all apps, find Caller, and change its battery setting.',
      };

  /// The name Android's permission dialog result uses for [phone],
  /// [callLog] and [notifications].
  String? get permissionName => switch (this) {
        phone => 'READ_PHONE_STATE',
        callLog => 'READ_CALL_LOG',
        notifications => 'POST_NOTIFICATIONS',
        _ => null,
      };
}
