import '../../../core/utils/date_format.dart';
import '../../leads/models/lead.dart';

/// A new customer created by the post-call form.
class NewLeadInput {
  const NewLeadInput({
    required this.name,
    this.pipeline,
    this.phone = '',
    this.address = '',
    this.location = '',
    this.otherDetails = const [],
    this.confirmSharedPhone = false,
  });

  final String name;

  /// Empty = use the caller's number.
  final String phone;
  final String address;
  final String location;

  /// Pipeline id; `null` = the default pipeline.
  final int? pipeline;

  /// Extra key-value details (optional).
  final List<LeadOtherDetail> otherDetails;

  /// Another person on a number that already has a customer.
  final bool confirmSharedPhone;

  NewLeadInput confirmShared() => NewLeadInput(
    name: name,
    pipeline: pipeline,
    phone: phone,
    address: address,
    location: location,
    otherDetails: otherDetails,
    confirmSharedPhone: true,
  );

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    if (phone.trim().isNotEmpty) 'phone': phone.trim(),
    'address': address.trim(),
    'location': location.trim(),
    'pipeline': ?pipeline,
    if (otherDetails.isNotEmpty) 'other_details': [for (final d in otherDetails) d.toJson()],
    if (confirmSharedPhone) 'confirm_shared_phone': true,
  };
}

/// The post-call form (`POST /calls/{uuid}/complete/`).
/// Exactly one of [leadId] and [newLead] is set.
class CallCompletion {
  const CallCompletion({
    required this.callResult,
    this.leadId,
    this.leadUpdate,
    this.newLead,
    this.notes = '',
    this.followUpRequired = false,
    this.followUpDate,
  }) : assert((leadId == null) != (newLead == null), 'Send either leadId or newLead.');

  final int? leadId;

  /// Changed details of the known customer [leadId], with the `updated_at`
  /// last read; saved in the same step as the call.
  final Map<String, dynamic>? leadUpdate;
  final NewLeadInput? newLead;
  final String callResult;
  final String notes;
  final bool followUpRequired;
  final DateTime? followUpDate;

  Map<String, dynamic> toJson() => {
    'lead_id': ?leadId,
    if (leadId != null && leadUpdate != null && leadUpdate!.isNotEmpty) 'lead_update': leadUpdate,
    if (newLead != null) 'new_lead': newLead!.toJson(),
    'call_result': callResult,
    'notes': notes.trim(),
    'follow_up_required': followUpRequired,
    if (followUpRequired && followUpDate != null) 'follow_up_date': AppDates.apiDate(followUpDate!),
  };
}
