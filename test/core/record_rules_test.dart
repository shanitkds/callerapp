import 'package:app/core/permissions/record_rules.dart';
import 'package:app/core/permissions/role.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirrors backend/core/permissions.py.
void main() {
  group('canEditLeadField', () {
    test('Admin may change every field', () {
      for (final field in ['name', 'phone', 'address', 'location', 'pipeline']) {
        expect(RecordRules.canEditLeadField(Role.admin, field, pipelineIsDefault: false), isTrue, reason: field);
      }
    });

    test('Staff may change name, address and location, never the phone', () {
      for (final field in ['name', 'address', 'location']) {
        expect(RecordRules.canEditLeadField(Role.staff, field, pipelineIsDefault: false), isTrue, reason: field);
      }
      expect(RecordRules.canEditLeadField(Role.staff, 'phone', pipelineIsDefault: true), isFalse);
    });

    test('Staff may set the pipeline only while it is the default (Direct Call)', () {
      expect(RecordRules.canEditLeadField(Role.staff, 'pipeline', pipelineIsDefault: true), isTrue);
      expect(RecordRules.canEditLeadField(Role.staff, 'pipeline', pipelineIsDefault: false), isFalse);
    });
  });

  test('the staff member on the call may open its form during the call, until it is saved', () {
    for (final status in ['RINGING', 'ANSWERED', 'FORM_PENDING', 'MISSED']) {
      expect(RecordRules.canFillCallForm(userId: 7, callStaffId: 7, callStatus: status), isTrue, reason: status);
    }
    expect(RecordRules.canFillCallForm(userId: 7, callStaffId: 7, callStatus: 'COMPLETED'), isFalse);
    expect(RecordRules.canFillCallForm(userId: 1, callStaffId: 7, callStatus: 'ANSWERED'), isFalse);
  });

  group('canCompleteCall', () {
    test('only the staff member who handled the call, including during the call', () {
      for (final status in ['RINGING', 'ANSWERED', 'FORM_PENDING', 'DISCONNECTED', 'MISSED', 'REJECTED']) {
        expect(RecordRules.canCompleteCall(userId: 7, callStaffId: 7, callStatus: status), isTrue, reason: status);
      }
      expect(RecordRules.canCompleteCall(userId: 1, callStaffId: 7, callStatus: 'FORM_PENDING'), isFalse);
      expect(RecordRules.canCompleteCall(userId: 7, callStaffId: null, callStatus: 'FORM_PENDING'), isFalse);
    });

    test('not after it is completed', () {
      expect(RecordRules.canCompleteCall(userId: 7, callStaffId: 7, callStatus: 'COMPLETED'), isFalse);
    });
  });

  test('isCallInProgress is true only while ringing or answered', () {
    expect(RecordRules.isCallInProgress('RINGING'), isTrue);
    expect(RecordRules.isCallInProgress('ANSWERED'), isTrue);
    for (final status in ['FORM_PENDING', 'DISCONNECTED', 'MISSED', 'REJECTED', 'COMPLETED']) {
      expect(RecordRules.isCallInProgress(status), isFalse, reason: status);
    }
  });
}
