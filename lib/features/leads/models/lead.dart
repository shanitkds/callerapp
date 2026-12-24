import '../../../core/utils/date_format.dart';

/// A customer's extra key-value detail (for example "Father Name": "Abdul Rahman").
class LeadOtherDetail {
  const LeadOtherDetail({this.id, required this.key, required this.value});

  factory LeadOtherDetail.fromJson(Map<String, dynamic> json) {
    return LeadOtherDetail(
      id: (json['id'] as num?)?.toInt(),
      key: (json['key'] as String?) ?? '',
      value: (json['value'] as String?) ?? '',
    );
  }

  final int? id;
  final String key;
  final String value;

  /// Key with collapsed whitespace, matching the backend normalization.
  String get normalizedKey => key.trim().replaceAll(RegExp(r'\s+'), ' ');
  String get normalizedValue => value.trim();

  Map<String, dynamic> toJson() => {
        'key': normalizedKey,
        'value': normalizedValue,
      };

  /// True when two lists represent the same key-value entries in the same order
  /// (ignoring database `id` and extra whitespace).
  static bool sameEntries(List<LeadOtherDetail> a, List<LeadOtherDetail> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].normalizedKey != b[i].normalizedKey || a[i].normalizedValue != b[i].normalizedValue) {
        return false;
      }
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LeadOtherDetail &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          normalizedKey == other.normalizedKey &&
          normalizedValue == other.normalizedValue;

  @override
  int get hashCode => Object.hash(id, normalizedKey, normalizedValue);
}

/// A customer.
///
/// One model for every shape the backend sends: the list
/// (LeadSerializer), the detail with call summary (LeadDetailSerializer), a
/// caller-lookup match (LeadMatchSerializer) and the short matches in a
/// PHONE_ALREADY_EXISTS error. Fields a shape lacks are empty or `null`.
class Lead {
  const Lead({
    required this.id,
    required this.name,
    this.phone = '',
    this.normalizedPhone = '',
    this.address = '',
    this.location = '',
    this.pipeline,
    this.pipelineLabel = '',
    this.pipelineIsDefault = true,
    this.createdAt,
    this.updatedAtRaw,
    this.otherDetails = const [],
    this.totalCalls,
    this.lastCallAt,
    this.lastCallResult,
    this.pendingFollowUpDate,
  });

  factory Lead.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['other_details'];
    return Lead(
      id: json['id'] as int,
      name: (json['name'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      normalizedPhone: (json['normalized_phone'] as String?) ?? '',
      address: (json['address'] as String?) ?? '',
      location: (json['location'] as String?) ?? '',
      pipeline: (json['pipeline'] as num?)?.toInt(),
      pipelineLabel: (json['pipeline_label'] as String?) ?? '',
      pipelineIsDefault: (json['pipeline_is_default'] as bool?) ?? true,
      createdAt: AppDates.parseTimestamp(json['created_at']),
      updatedAtRaw: json['updated_at'] as String?,
      otherDetails: rawDetails is List
          ? [for (final item in rawDetails) if (item is Map<String, dynamic>) LeadOtherDetail.fromJson(item)]
          : const [],
      totalCalls: json['total_calls'] as int?,
      lastCallAt: AppDates.parseTimestamp(json['last_call_at']),
      lastCallResult: json['last_call_result'] as String?,
      pendingFollowUpDate: AppDates.parseApiDate(json['pending_follow_up_date']),
    );
  }

  final int id;
  final String name;

  /// As entered.
  final String phone;

  /// E.164, e.g. +919876543210.
  final String normalizedPhone;
  final String address;
  final String location;
  /// The pipeline's id (`null` in shapes that leave it out).
  final int? pipeline;
  final String pipelineLabel;

  /// Whether the customer is still on the default pipeline (Direct Call).
  /// Staff may change the pipeline only while this is true.
  final bool pipelineIsDefault;
  final DateTime? createdAt;

  /// `updated_at` exactly as the server sent it. Sent back unchanged with
  /// every edit so the server can detect a newer change (LEAD_MODIFIED).
  final String? updatedAtRaw;

  /// Extra key-value details (detail and answered-call popup shapes only).
  final List<LeadOtherDetail> otherDetails;

  // Call summary (detail and lookup shapes only).
  final int? totalCalls;
  final DateTime? lastCallAt;
  final String? lastCallResult;

  /// Follow-up asked for on the latest completed call. In the past = overdue.
  final DateTime? pendingFollowUpDate;

  /// The number to show: normalized when known.
  String get displayPhone => normalizedPhone.isNotEmpty ? normalizedPhone : phone;

  bool get isFollowUpOverdue =>
      pendingFollowUpDate != null && pendingFollowUpDate!.isBefore(AppDates.today());

  /// "Malappuram · Webinar", skipping empty parts.
  String get locationAndPipeline =>
      [if (location.isNotEmpty) location, if (pipelineLabel.isNotEmpty) pipelineLabel].join(' · ');
}
