import 'role.dart';

/// Record-level rules, mirroring backend/core/permissions.py so the app can
/// disable what the server would refuse. The server still checks every
/// request.
class RecordRules {
  RecordRules._();

  /// Customer fields Staff may always change. Phone is Admin only.
  static const _staffEditableLeadFields = {'name', 'address', 'location', 'other_details'};

  /// Call states that accept the post-call form.
  static const _completableStatuses = {'FORM_PENDING', 'DISCONNECTED', 'MISSED', 'REJECTED'};

  /// Whether [role] may change [field] on an existing customer. Staff may set
  /// the pipeline only while it is still the default (Direct Call).
  static bool canEditLeadField(Role role, String field, {required bool pipelineIsDefault}) {
    if (role == Role.admin) return true;
    if (_staffEditableLeadFields.contains(field)) return true;
    if (field == 'pipeline') return pipelineIsDefault;
    return false;
  }

  /// Only the staff member who handled a call may complete it, and only once
  /// the call has ended.
  static bool canCompleteCall({
    required int userId,
    required int? callStaffId,
    required String callStatus,
  }) {
    return callStaffId == userId && _completableStatuses.contains(callStatus);
  }

  static bool isCallOpenForForm(String callStatus) => _completableStatuses.contains(callStatus);

  /// The staff member on the call may open its form at any time until it is
  /// saved, even during the call (it is saved once the call has ended).
  static bool canFillCallForm({required int userId, required int? callStaffId, required String callStatus}) {
    return callStaffId == userId && callStatus != 'COMPLETED';
  }
}
