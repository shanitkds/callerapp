import 'role.dart';

/// Record-level rules, mirroring backend/core/permissions.py so the app can
/// disable what the server would refuse. The server still checks every
/// request.
class RecordRules {
  RecordRules._();

  /// Customer fields Staff may always change. Phone is Admin only.
  static const _staffEditableLeadFields = {'name', 'address', 'location', 'other_details'};

  /// Call states where the call has not ended yet.
  static const _inProgressStatuses = {'RINGING', 'ANSWERED'};

  /// Call states that accept the post-call form (including during the call).
  static const _completableStatuses = {
    'RINGING',
    'ANSWERED',
    'FORM_PENDING',
    'DISCONNECTED',
    'MISSED',
    'REJECTED',
  };

  /// Whether [role] may change [field] on an existing customer. Staff may set
  /// the pipeline only while it is still the default (Direct Call).
  static bool canEditLeadField(Role role, String field, {required bool pipelineIsDefault}) {
    if (role == Role.admin) return true;
    if (_staffEditableLeadFields.contains(field)) return true;
    if (field == 'pipeline') return pipelineIsDefault;
    return false;
  }

  /// Only the staff member who handled a call may complete it, including while
  /// the call is still in progress, until it is saved.
  static bool canCompleteCall({
    required int userId,
    required int? callStaffId,
    required String callStatus,
  }) {
    return callStaffId == userId && _completableStatuses.contains(callStatus);
  }

  static bool isCallInProgress(String callStatus) => _inProgressStatuses.contains(callStatus);

  static bool isCallOpenForForm(String callStatus) => _completableStatuses.contains(callStatus);

  /// The staff member on the call may open and save its form at any time until
  /// it is completed, including during the call.
  static bool canFillCallForm({required int userId, required int? callStaffId, required String callStatus}) {
    return callStaffId == userId && callStatus != 'COMPLETED';
  }
}
