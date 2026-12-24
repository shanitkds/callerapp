import '../../../core/utils/date_format.dart';

/// A customer reference inside a call (calls.serializers.LeadMiniSerializer).
class CallLead {
  const CallLead({required this.id, required this.name, this.location = '', this.pipeline, this.pipelineLabel = ''});

  factory CallLead.fromJson(Map<String, dynamic> json) => CallLead(
    id: json['id'] as int,
    name: (json['name'] as String?) ?? '',
    location: (json['location'] as String?) ?? '',
    pipeline: (json['pipeline'] as num?)?.toInt(),
    pipelineLabel: (json['pipeline_label'] as String?) ?? '',
  );

  final int id;
  final String name;
  final String location;

  /// Pipeline id.
  final int? pipeline;
  final String pipelineLabel;
}

/// The staff member who handled a call (calls.serializers.StaffMiniSerializer).
class CallStaff {
  const CallStaff({required this.id, required this.name});

  factory CallStaff.fromJson(Map<String, dynamic> json) =>
      CallStaff(id: json['id'] as int, name: (json['name'] as String?) ?? '');

  final int id;
  final String name;
}

/// One call. Every call is its own record; older ones are never overwritten.
/// Shape of calls.serializers.CallHistorySerializer.
class CallRecord {
  const CallRecord({
    required this.id,
    required this.uniqueCallId,
    required this.callType,
    required this.callStatus,
    required this.callStartedAt,
    this.lead,
    this.phoneNumber,
    this.staff,
    this.callOutcome,
    this.callAnsweredAt,
    this.callEndedAt,
    this.duration = 0,
    this.notes = '',
    this.callResult,
    this.followUpRequired = false,
    this.followUpDate,
    this.numberCallCount,
  });

  factory CallRecord.fromJson(Map<String, dynamic> json) {
    final lead = json['lead'];
    final staff = json['staff'];
    return CallRecord(
      id: json['id'] as int,
      uniqueCallId: json['unique_call_id'] as String,
      lead: lead is Map<String, dynamic> ? CallLead.fromJson(lead) : null,
      phoneNumber: json['phone_number'] as String?,
      staff: staff is Map<String, dynamic> ? CallStaff.fromJson(staff) : null,
      callType: json['call_type'] as String,
      callStatus: json['call_status'] as String,
      callOutcome: json['call_outcome'] as String?,
      callStartedAt: AppDates.parseTimestamp(json['call_started_at'])!,
      callAnsweredAt: AppDates.parseTimestamp(json['call_answered_at']),
      callEndedAt: AppDates.parseTimestamp(json['call_ended_at']),
      duration: (json['duration'] as int?) ?? 0,
      notes: (json['notes'] as String?) ?? '',
      callResult: json['call_result'] as String?,
      followUpRequired: (json['follow_up_required'] as bool?) ?? false,
      followUpDate: AppDates.parseApiDate(json['follow_up_date']),
      numberCallCount: (json['number_call_count'] as num?)?.toInt(),
    );
  }

  final int id;

  /// The UUID used in every call URL.
  final String uniqueCallId;
  final CallLead? lead;

  /// `null` for hidden or private numbers.
  final String? phoneNumber;
  final CallStaff? staff;
  final String callType;
  final String callStatus;
  final String? callOutcome;
  final DateTime callStartedAt;
  final DateTime? callAnsweredAt;
  final DateTime? callEndedAt;

  /// Seconds.
  final int duration;
  final String notes;
  final String? callResult;
  final bool followUpRequired;
  final DateTime? followUpDate;

  /// In a per-number list: how many listed calls came from this number
  /// (this row is the newest). `null` in ordinary lists.
  final int? numberCallCount;

  /// The same call carrying [count] (a refreshed record loses it).
  CallRecord withNumberCallCount(int? count) => CallRecord(
    id: id,
    uniqueCallId: uniqueCallId,
    callType: callType,
    callStatus: callStatus,
    callStartedAt: callStartedAt,
    lead: lead,
    phoneNumber: phoneNumber,
    staff: staff,
    callOutcome: callOutcome,
    callAnsweredAt: callAnsweredAt,
    callEndedAt: callEndedAt,
    duration: duration,
    notes: notes,
    callResult: callResult,
    followUpRequired: followUpRequired,
    followUpDate: followUpDate,
    numberCallCount: count,
  );

  /// Customer name if matched, otherwise the number, otherwise "Unknown number".
  String get title {
    final name = lead?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    return phoneNumber ?? 'Unknown number';
  }

  bool get isFormPending => callStatus == 'FORM_PENDING';
}
