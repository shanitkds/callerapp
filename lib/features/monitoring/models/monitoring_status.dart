/// The device's monitoring state, as reported by the native side
/// (`MonitoringStatus.kt`).
class MonitoringStatus {
  const MonitoringStatus({
    required this.supported,
    this.running = false,
    this.phoneStatePermission = false,
    this.callLogPermission = false,
    this.notificationPermission = false,
    this.screeningRoleAvailable = false,
    this.screeningRoleHeld = false,
    this.batteryOptimizationIgnored = false,
    this.overlayPermission = false,
    this.sdkInt,
    this.androidVersion,
    this.device,
    this.blockedPermissions = const [],
  });

  /// Not an Android phone (or the native side is missing, as in tests).
  const MonitoringStatus.unsupported() : this(supported: false);

  factory MonitoringStatus.fromMap(Map<Object?, Object?> map) {
    bool flag(String key) => map[key] == true;
    return MonitoringStatus(
      supported: true,
      running: flag('running'),
      phoneStatePermission: flag('phoneStatePermission'),
      callLogPermission: flag('callLogPermission'),
      notificationPermission: flag('notificationPermission'),
      screeningRoleAvailable: flag('screeningRoleAvailable'),
      screeningRoleHeld: flag('screeningRoleHeld'),
      batteryOptimizationIgnored: flag('batteryOptimizationIgnored'),
      overlayPermission: flag('overlayPermission'),
      sdkInt: map['sdkInt'] as int?,
      androidVersion: map['androidVersion'] as String?,
      device: map['device'] as String?,
      blockedPermissions: [
        for (final p in (map['blockedPermissions'] as List<Object?>?) ?? const []) p.toString(),
      ],
    );
  }

  final bool supported;
  final bool running;

  /// Required: detects ringing, answered and ended.
  final bool phoneStatePermission;

  /// Recommended: the number on Android 12+, and missed vs rejected.
  final bool callLogPermission;

  /// Always `true` below Android 13.
  final bool notificationPermission;

  /// The call-screening role (Android 10+) gives the number while ringing.
  final bool screeningRoleAvailable;
  final bool screeningRoleHeld;
  final bool batteryOptimizationIgnored;

  /// "Display over other apps": the caller-details card over the call screen.
  final bool overlayPermission;
  final int? sdkInt;
  final String? androidVersion;
  final String? device;

  /// Permissions denied with "don't ask again": only Settings can grant them.
  final List<String> blockedPermissions;

  bool get canStart => supported && phoneStatePermission;

  bool get allPermissionsGranted => phoneStatePermission && callLogPermission && notificationPermission;

  /// "Samsung SM-A515F · Android 13 (API 33)"
  String get deviceLabel => [
        ?device,
        if (androidVersion != null) 'Android $androidVersion${sdkInt != null ? ' (API $sdkInt)' : ''}',
      ].join(' · ');
}
