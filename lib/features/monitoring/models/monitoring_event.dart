import '../../../core/utils/date_format.dart';
import '../../../shared/constants/app_choices.dart';

/// One event from the call monitor. [callId] is the call's `unique_call_id`.
///
/// Native events (`CallTracker.kt`): `call_started`, `number_updated`,
/// `call_answered`, `call_ended`, `second_call`, `monitoring_started`,
/// `monitoring_stopped`, `error`, `log`.
///
/// Reports from the background sender (`MonitoringWorker`):
/// `caller_identified`, `caller_details`, `form_pending`, `sync_failed`,
/// `sync_waiting`, `sync_status`.
class MonitoringEvent {
  const MonitoringEvent({
    required this.type,
    required this.at,
    this.callId,
    this.callType,
    this.number,
    this.numberSource,
    this.outcome,
    this.outcomeSource,
    this.duration,
    this.startedAt,
    this.answeredAt,
    this.endedAt,
    this.message,
    this.lookupStatus,
    this.customerName,
    this.matchCount,
    this.pending,
  });

  factory MonitoringEvent.fromMap(Map<Object?, Object?> map) {
    DateTime? time(String key) {
      final value = map[key];
      return value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
    }

    return MonitoringEvent(
      type: map['type'] as String? ?? 'log',
      at: time('at') ?? DateTime.fromMillisecondsSinceEpoch(0),
      callId: map['callId'] as String?,
      callType: map['callType'] as String?,
      number: map['number'] as String?,
      numberSource: map['numberSource'] as String?,
      outcome: map['outcome'] as String?,
      outcomeSource: map['outcomeSource'] as String?,
      duration: map['duration'] as int?,
      startedAt: time('startedAt'),
      answeredAt: time('answeredAt'),
      endedAt: time('endedAt'),
      message: map['message'] as String?,
      lookupStatus: map['lookupStatus'] as String?,
      customerName: map['customerName'] as String?,
      matchCount: map['matchCount'] as int?,
      pending: map['pending'] as int?,
    );
  }

  final String type;
  final DateTime at;
  final String? callId;

  /// `INCOMING` or `OUTGOING`.
  final String? callType;
  final String? number;

  /// `screening`, `phone_state` or `call_log`.
  final String? numberSource;

  /// ANSWERED, MISSED or REJECTED (on `call_ended`).
  final String? outcome;

  /// `call_log`, `phone_state` or `assumed`.
  final String? outcomeSource;

  /// Seconds (on `call_ended`).
  final int? duration;

  // Call times (on `call_ended`); `at` is when the event was sent.
  final DateTime? startedAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final String? message;

  // `caller_identified`
  final String? lookupStatus;
  final String? customerName;
  final int? matchCount;

  /// `sync_status`: call events still waiting to be sent.
  final int? pending;

  bool get isCallEvent => callId != null;

  /// Bookkeeping that updates the screen but isn't listed as activity.
  bool get isStatusOnly => type == 'sync_status';

  MonitoringEvent withNumber(String? number, String? source) => MonitoringEvent(
        type: type,
        at: at,
        callId: callId,
        callType: callType,
        number: number,
        numberSource: source,
        outcome: outcome,
        outcomeSource: outcomeSource,
        duration: duration,
        startedAt: startedAt,
        answeredAt: answeredAt,
        endedAt: endedAt,
        message: message,
      );

  String get title => switch (type) {
        'call_started' => callType == 'OUTGOING' ? 'Outgoing call' : 'Incoming call',
        'number_updated' => 'Number identified',
        'call_answered' => 'Answered',
        'call_ended' => 'Call ended: ${AppChoices.labelOf(AppChoices.callOutcomes, outcome)}',
        'second_call' => 'Second call during a call',
        'caller_identified' => switch (lookupStatus) {
            'EXISTING_USER' => 'Customer: ${customerName ?? 'saved customer'}',
            'MULTIPLE_MATCHES' => '${matchCount ?? 'Several'} customers on this number',
            _ => 'New caller',
          },
        'caller_details' => 'Caller details loaded',
        'form_pending' => 'Form to complete',
        'sync_failed' => 'Not saved to the server',
        'sync_waiting' => 'Waiting to send',
        'monitoring_started' => 'Monitoring started',
        'monitoring_stopped' => 'Monitoring stopped',
        'error' => 'Problem',
        _ => message ?? type,
      };

  /// The number and where each piece of data came from, which is what the
  /// device test checks.
  String? get detail {
    final parts = <String>[];
    if (type == 'call_started' || type == 'number_updated' || type == 'second_call' || type == 'call_ended') {
      parts.add(number == null ? 'Number not known' : '$number (${sourceLabel(numberSource)})');
    }
    if (type == 'call_ended') {
      if (outcome == 'ANSWERED' && duration != null) parts.add(AppDates.duration(duration!));
      parts.add('result from ${sourceLabel(outcomeSource)}');
    }
    if (type == 'caller_identified' && number != null) parts.add(number!);
    if (type == 'caller_details') {
      parts.add(switch (lookupStatus) {
        'EXISTING_USER' => customerName ?? 'saved customer',
        'MULTIPLE_MATCHES' => '${matchCount ?? 'Several'} customers',
        _ => 'New caller',
      });
      if (message != null) parts.add(message!);
    }
    if (type == 'form_pending') parts.add(customerName ?? number ?? 'Hidden number');
    if ((type == 'error' || type == 'sync_failed' || type == 'sync_waiting') && message != null) parts.add(message!);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  static String sourceLabel(String? source) => switch (source) {
        'screening' => 'caller ID service',
        'phone_state' => 'phone state',
        'call_log' => 'call log',
        'assumed' => 'a guess, no call log access',
        null => 'unknown source',
        _ => source,
      };
}
