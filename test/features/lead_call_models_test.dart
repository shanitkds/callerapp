import 'package:app/core/api/api_exception.dart';
import 'package:app/features/calls/models/call_completion.dart';
import 'package:app/features/calls/models/call_filters.dart';
import 'package:app/features/calls/models/call_record.dart';
import 'package:app/features/leads/models/caller_lookup.dart';
import 'package:app/features/leads/models/lead.dart';
import 'package:app/features/leads/screens/widgets/phone_conflict_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

/// Parsing against JSON shaped like the backend serializers, and the
/// request bodies the app sends.
void main() {
  group('Lead', () {
    test('parses the detail shape with its call summary', () {
      final lead = Lead.fromJson({
        'id': 30,
        'name': 'Priya Nair',
        'phone': '98111 12222',
        'normalized_phone': '+919811112222',
        'address': 'MG Road',
        'location': 'Kochi',
        'pipeline': 1,
        'pipeline_label': 'Webinar',
        'pipeline_is_default': false,
        'created_at': '2026-12-01T09:00:00Z',
        'updated_at': '2026-12-20T10:00:00.123456Z',
        'total_calls': 3,
        'last_call_at': '2026-12-21T11:00:00Z',
        'last_call_result': 'INTERESTED',
        'pending_follow_up_date': '2026-01-05',
      });

      expect(lead.displayPhone, '+919811112222');
      expect(lead.updatedAtRaw, '2026-12-20T10:00:00.123456Z'); // sent back unchanged
      expect(lead.totalCalls, 3);
      expect(lead.pendingFollowUpDate, DateTime(2026, 1, 5));
      expect(lead.isFollowUpOverdue, isTrue);
      expect(lead.locationAndPipeline, 'Kochi · Webinar');
      expect(lead.pipeline, 1);
      expect(lead.pipelineIsDefault, isFalse);
    });

    test('parses the short match shape from a conflict', () {
      final lead = Lead.fromJson(
        {'id': 4, 'name': 'Ravi', 'location': '', 'pipeline': 5, 'pipeline_label': 'Direct Call'},
      );
      expect(lead.pipelineLabel, 'Direct Call');
      expect(lead.updatedAtRaw, isNull);
      expect(lead.locationAndPipeline, 'Direct Call');
      expect(lead.otherDetails, isEmpty);
    });

    test('parses and compares other_details entries', () {
      final lead = Lead.fromJson({
        'id': 31,
        'name': 'Amina',
        'other_details': [
          {'id': 1, 'key': 'Father Name', 'value': 'Abdul Rahman'},
        ],
      });
      expect(lead.otherDetails.single.id, 1);
      expect(lead.otherDetails.single.toJson(), {'key': 'Father Name', 'value': 'Abdul Rahman'});
      expect(
        LeadOtherDetail.sameEntries(
          lead.otherDetails,
          const [LeadOtherDetail(key: '  Father   Name ', value: ' Abdul Rahman ')],
        ),
        isTrue,
      );
      expect(
        LeadOtherDetail.sameEntries(
          lead.otherDetails,
          const [LeadOtherDetail(key: 'Mother Name', value: 'Fathima')],
        ),
        isFalse,
      );

      final newLead = NewLeadInput(
        name: 'Amina',
        otherDetails: const [LeadOtherDetail(key: 'Father Name', value: 'Abdul Rahman')],
      );
      expect(
        newLead.toJson()['other_details'],
        [
          {'key': 'Father Name', 'value': 'Abdul Rahman'},
        ],
      );
      expect(const NewLeadInput(name: 'Ravi').toJson().containsKey('other_details'), isFalse);
    });
  });

  group('CallerLookup', () {
    test('one customer', () {
      final lookup = CallerLookup.fromJson({
        'status': 'EXISTING_USER',
        'phone': '+919811112222',
        'customer': {'id': 30, 'name': 'Priya Nair'},
      });
      expect(lookup.status, LookupStatus.existingUser);
      expect(lookup.matches.single.id, 30);
    });

    test('several customers on a shared number', () {
      final lookup = CallerLookup.fromJson({
        'status': 'MULTIPLE_MATCHES',
        'phone': '+919811112222',
        'count': 2,
        'results': [
          {'id': 30, 'name': 'Priya Nair'},
          {'id': 31, 'name': 'Arun Nair'},
        ],
      });
      expect(lookup.status, LookupStatus.multipleMatches);
      expect(lookup.matches.map((l) => l.id), [30, 31]);
    });

    test('new user', () {
      final lookup = CallerLookup.fromJson({'status': 'NEW_USER', 'phone': null});
      expect(lookup.status, LookupStatus.newUser);
      expect(lookup.matches, isEmpty);
    });
  });

  test('conflictMatches reads details.matches', () {
    final error = ApiException(
      code: ApiErrorCode.phoneAlreadyExists,
      message: 'This phone number already belongs to a customer.',
      statusCode: 409,
      details: {
        'matches': [
          {'id': 30, 'name': 'Priya Nair', 'location': 'Kochi', 'pipeline': 1, 'pipeline_label': 'Webinar'},
        ],
      },
    );
    expect(conflictMatches(error).single.name, 'Priya Nair');
    expect(conflictMatches(ApiException(code: 'X', message: 'x')), isEmpty);
  });

  group('CallRecord', () {
    test('parses a pending call with a hidden number', () {
      final call = CallRecord.fromJson({
        'id': 5,
        'unique_call_id': '0b6f3c1e-2d55-4d8e-9a39-5b1f4d1d7a10',
        'lead': null,
        'phone_number': null,
        'staff': {'id': 7, 'name': 'Asha Menon'},
        'call_type': 'INCOMING',
        'call_status': 'FORM_PENDING',
        'call_outcome': 'ANSWERED',
        'call_started_at': '2026-12-22T09:00:00Z',
        'call_answered_at': '2026-12-22T09:00:05Z',
        'call_ended_at': '2026-12-22T09:01:10Z',
        'duration': 65,
        'notes': '',
        'call_result': null,
        'follow_up_required': false,
        'follow_up_date': null,
      });
      expect(call.title, 'Unknown number');
      expect(call.isFormPending, isTrue);
      expect(call.staff!.id, 7);
      expect(call.duration, 65);
    });
  });

  group('CallFilters', () {
    test('sends only the filters that are set', () {
      expect(const CallFilters().toQuery(), isEmpty);
      final filters = const CallFilters(status: 'FORM_PENDING')
          .withExtras(outcome: 'MISSED', dateFrom: DateTime(2026, 12, 1), dateTo: DateTime(2026, 12, 22));
      expect(filters.toQuery(), {
        'status': 'FORM_PENDING',
        'outcome': 'MISSED',
        'date_from': '2026-12-01',
        'date_to': '2026-12-22',
      });
      expect(filters.extraCount, 3);
    });

    test('changing the tab keeps the sheet filters', () {
      final filters = const CallFilters(result: 'INTERESTED', status: 'FORM_PENDING').withTab(followUp: 'overdue');
      expect(filters.toQuery(), {'result': 'INTERESTED', 'follow_up': 'overdue'});
    });

    test('per-number lists ask for each number once; Forms pending does not', () {
      const all = CallFilters(perNumber: true);
      expect(all.toQuery(), {'per_number': 'true'});
      expect(all.withExtras(outcome: 'MISSED').toQuery(), {'outcome': 'MISSED', 'per_number': 'true'});
      expect(all.withTab(status: 'FORM_PENDING').toQuery(), {'status': 'FORM_PENDING'});
      expect(const CallFilters(phone: '+919876543210').toQuery(), {'phone': '+919876543210'});
    });

    test('reads number_call_count and keeps it on a refreshed record', () {
      final call = CallRecord.fromJson({
        'id': 1,
        'unique_call_id': 'c1',
        'call_type': 'INCOMING',
        'call_status': 'COMPLETED',
        'call_started_at': '2026-12-22T10:00:00Z',
        'number_call_count': 3,
      });
      expect(call.numberCallCount, 3);
      expect(call.withNumberCallCount(null).numberCallCount, isNull);
      expect(call.withNumberCallCount(3).uniqueCallId, 'c1');
    });
  });

  group('CallCompletion', () {
    test('existing customer: lead_id only', () {
      const form = CallCompletion(callResult: 'INTERESTED', leadId: 30, notes: '  Wants the brochure ');
      expect(form.toJson(), {
        'lead_id': 30,
        'call_result': 'INTERESTED',
        'notes': 'Wants the brochure',
        'follow_up_required': false,
      });
    });

    test('new customer with a follow-up; empty phone means the caller number', () {
      final form = CallCompletion(
        callResult: 'FOLLOW_UP_REQUIRED',
        newLead: const NewLeadInput(name: ' Priya ', pipeline: 2, location: 'Kochi').confirmShared(),
        followUpRequired: true,
        followUpDate: DateTime(2026, 12, 24),
      );
      expect(form.toJson(), {
        'new_lead': {
          'name': 'Priya',
          'address': '',
          'location': 'Kochi',
          'pipeline': 2,
          'confirm_shared_phone': true,
        },
        'call_result': 'FOLLOW_UP_REQUIRED',
        'notes': '',
        'follow_up_required': true,
        'follow_up_date': '2026-12-24',
      });
    });

    test('no follow-up date is sent when no follow-up is needed', () {
      final form = CallCompletion(callResult: 'COMPLETED', leadId: 1, followUpDate: DateTime(2026, 12, 24));
      expect(form.toJson().containsKey('follow_up_date'), isFalse);
    });
  });
}
