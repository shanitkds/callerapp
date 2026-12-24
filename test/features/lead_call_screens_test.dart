import 'dart:async';

import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/paginated.dart';
import 'package:app/core/routing/app_routes.dart';
import 'package:app/features/calls/models/call_completion.dart';
import 'package:app/features/calls/models/call_filters.dart';
import 'package:app/features/calls/models/call_record.dart';
import 'package:app/features/leads/models/caller_lookup.dart';
import 'package:app/features/leads/models/lead.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_harness.dart';

/// Leads (create with a shared number, edit conflicts, Staff field rules),
/// the call list, call detail and the post-call form.
void main() {
  late AppHarness h;

  setUpAll(AppHarness.registerFallbacks);
  setUp(() => h = AppHarness());

  Finder field(String label) => find.widgetWithText(TextFormField, label);
  Finder navItem(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  /// Opens [location] above the tabs, as a tap in the app would.
  Future<void> open(WidgetTester tester, String location, {Object? extra}) async {
    GoRouter.of(tester.element(find.byType(NavigationBar))).push(location, extra: extra);
    await tester.pumpAndSettle();
  }

  const priya = Lead(
    id: 30,
    name: 'Priya Nair',
    phone: '+919811112222',
    normalizedPhone: '+919811112222',
    location: 'Kochi',
    pipeline: 1,
    pipelineLabel: 'Webinar',
    pipelineIsDefault: false,
    updatedAtRaw: '2026-12-20T10:00:00Z',
  );

  CallRecord pendingCall({CallLead? lead, int staffId = 7, String status = 'FORM_PENDING'}) => CallRecord(
        id: 5,
        uniqueCallId: '0b6f3c1e-2d55-4d8e-9a39-5b1f4d1d7a10',
        callType: 'INCOMING',
        callStatus: status,
        callOutcome: 'ANSWERED',
        callStartedAt: DateTime(2026, 12, 22, 9),
        duration: 65,
        phoneNumber: '+919811112222',
        lead: lead,
        staff: CallStaff(id: staffId, name: staffId == 7 ? 'Asha Menon' : 'Ravi Kumar'),
      );

  void stubLeadDetail(Lead lead) {
    when(() => h.leads.get(lead.id)).thenAnswer((_) async => lead);
    when(() => h.leads.calls(lead.id, page: any(named: 'page')))
        .thenAnswer((_) async => const Paginated<CallRecord>(count: 0, results: []));
  }

  group('Lead form', () {
    testWidgets('a number already saved asks, then adds another person on it', (tester) async {
      await h.start(tester, user: staffUser);
      when(() => h.leads.create(
            name: any(named: 'name'),
            phone: any(named: 'phone'),
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: any(named: 'pipeline'),
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: false,
          )).thenThrow(ApiException(
        code: ApiErrorCode.phoneAlreadyExists,
        message: 'This phone number already belongs to a customer.',
        statusCode: 409,
        details: {
          'matches': [
            {'id': 30, 'name': 'Priya Nair', 'location': 'Kochi', 'pipeline': 1, 'pipeline_label': 'Webinar'},
          ],
        },
      ));
      const arun = Lead(id: 31, name: 'Arun Nair', phone: '+919811112222', updatedAtRaw: 'x');
      when(() => h.leads.create(
            name: any(named: 'name'),
            phone: any(named: 'phone'),
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: any(named: 'pipeline'),
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: true,
          )).thenAnswer((_) async => arun);
      stubLeadDetail(arun);

      await tester.tap(navItem('Leads'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add lead'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Customer name'), 'Arun Nair');
      await tester.enterText(field('Phone number'), '98111 12222');
      // The button, not the app bar title.
      await tester.tap(find.descendant(of: find.byType(Form), matching: find.text('Add customer')));
      await tester.pumpAndSettle();

      expect(find.text('This number is already saved'), findsOneWidget);
      expect(find.text('Priya Nair'), findsOneWidget);

      await tester.tap(find.text('No, add another person on this number'));
      await tester.pumpAndSettle();

      verify(() => h.leads.create(
            name: 'Arun Nair',
            phone: '98111 12222',
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: null, // untouched: the server's default pipeline
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: true,
          )).called(1);
      expect(find.text('Customer added.'), findsOneWidget);
    });

    testWidgets('Staff cannot change the phone or a set pipeline; a newer edit is shown',
        (tester) async {
      await h.start(tester, user: staffUser);
      final newer = Lead(
        id: priya.id,
        name: 'Priya N. Nair',
        phone: priya.phone,
        normalizedPhone: priya.normalizedPhone,
        location: 'Kochi',
        pipeline: priya.pipeline,
        pipelineLabel: priya.pipelineLabel,
        pipelineIsDefault: false,
        updatedAtRaw: '2026-12-21T08:00:00Z',
      );
      when(() => h.leads.update(30, changes: any(named: 'changes'), updatedAt: any(named: 'updatedAt')))
          .thenThrow(ApiException(code: ApiErrorCode.leadModified, message: 'Changed', statusCode: 409));
      when(() => h.leads.get(30)).thenAnswer((_) async => newer);

      await open(tester, AppRoutes.leadEdit(30), extra: priya);

      expect(tester.widget<TextFormField>(field('Phone number')).enabled, isFalse);
      expect(tester.widget<TextFormField>(field('Customer name')).enabled, isTrue);
      expect(find.text('Only an admin can change a pipeline once it is set.'), findsOneWidget);

      await tester.enterText(field('Location'), 'Ernakulam');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      final changes = verify(() => h.leads.update(
            30,
            changes: captureAny(named: 'changes'),
            updatedAt: '2026-12-20T10:00:00Z',
          )).captured.single as Map<String, dynamic>;
      expect(changes, {'location': 'Ernakulam'});
      expect(find.textContaining('Someone else changed this customer'), findsOneWidget);
      expect(find.text('Priya N. Nair'), findsOneWidget); // their version is loaded
    });
  });

  group('Calls', () {
    testWidgets('the Forms pending tab asks for FORM_PENDING calls', (tester) async {
      await h.start(tester, user: staffUser);
      await tester.tap(navItem('Calls'));
      await tester.pumpAndSettle();
      expect(find.text('My calls'), findsWidgets);

      await tester.tap(find.text('Forms pending'));
      await tester.pumpAndSettle();

      final filters = verify(() => h.calls.list(
            page: any(named: 'page'),
            pageSize: any(named: 'pageSize'),
            filters: captureAny(named: 'filters'),
          )).captured.cast<CallFilters>();
      expect(filters.last.status, 'FORM_PENDING');
      expect(find.text('No forms pending'), findsOneWidget);
    });

    testWidgets('the owner sees "Complete call record"', (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall();
      await open(tester, AppRoutes.callDetail(call.uniqueCallId), extra: call);
      expect(find.text('Complete call record'), findsOneWidget);
    });

    testWidgets('during the call the owner can open the form to add details', (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall(status: 'ANSWERED');
      await open(tester, AppRoutes.callDetail(call.uniqueCallId), extra: call);
      expect(find.text('Add customer details & notes'), findsOneWidget);
    });

    testWidgets("Admin cannot complete a staff member's call", (tester) async {
      await h.start(tester, user: adminUser);
      final call = pendingCall(staffId: otherStaff.id);
      await open(tester, AppRoutes.callDetail(call.uniqueCallId), extra: call);
      expect(find.text('Call details'), findsOneWidget);
      expect(find.text('Complete call record'), findsNothing);
    });
  });

  group('Post-call form', () {
    Future<void> chooseResult(WidgetTester tester, String label) async {
      await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Result'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    void stubComplete(CallRecord call) {
      when(() => h.calls.complete(call.uniqueCallId, any())).thenAnswer(
        (_) async => CallRecord(
          id: call.id,
          uniqueCallId: call.uniqueCallId,
          callType: call.callType,
          callStatus: 'COMPLETED',
          callStartedAt: call.callStartedAt,
          lead: const CallLead(id: 30, name: 'Priya Nair'),
          staff: call.staff,
          callResult: 'INTERESTED',
        ),
      );
    }

    testWidgets('a saved customer: their details are read-only until Edit is tapped, then saved with the call',
        (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair', location: 'Kochi'));
      stubComplete(call);
      stubLeadDetail(priya);

      await open(tester, AppRoutes.callComplete(call.uniqueCallId), extra: call);
      expect(find.text('Priya Nair'), findsOneWidget);
      expect(find.text('Kochi'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(field('Customer name'), findsNothing);
      verifyNever(() => h.leads.lookup(any()));

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Customer name')).controller!.text, 'Priya Nair');
      expect(tester.widget<TextFormField>(field('Location')).controller!.text, 'Kochi');
      expect(find.text('Only an admin can change a pipeline once it is set.'), findsOneWidget);

      await tester.enterText(field('Address'), 'MG Road');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(field('Address'), findsNothing);
      expect(find.text('Edit'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(field('Address')).controller!.text, '');
      await tester.enterText(field('Address'), 'MG Road');
      await chooseResult(tester, 'Interested');
      await tester.enterText(field('Notes'), 'Wants the brochure');
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();

      final form = verify(() => h.calls.complete(call.uniqueCallId, captureAny())).captured.single as CallCompletion;
      expect(form.leadId, 30);
      expect(form.newLead, isNull);
      expect(form.toJson()['notes'], 'Wants the brochure');
      expect(form.toJson()['lead_update'], {'address': 'MG Road', 'updated_at': priya.updatedAtRaw});
      expect(find.text('Call record saved.'), findsOneWidget);
      verify(() => h.monitoring.dismissCallNotification(call.uniqueCallId)).called(1);
    });

    testWidgets('a tapped notification opens the post-call form; back returns to the app', (tester) async {
      final routes = StreamController<String>.broadcast();
      addTearDown(routes.close);
      when(() => h.monitoring.notificationRoutes).thenAnswer((_) => routes.stream);
      final call = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair', location: 'Kochi'));
      when(() => h.calls.get(call.uniqueCallId)).thenAnswer((_) async => call);
      stubLeadDetail(priya);
      await h.start(tester, user: staffUser);

      routes.add(AppRoutes.callComplete(call.uniqueCallId));
      await tester.pumpAndSettle();
      expect(find.text('Save call record'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('the notification that started the app opens once signed in', (tester) async {
      final call = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair', location: 'Kochi'));
      when(() => h.monitoring.takeLaunchRoute()).thenAnswer((_) async => AppRoutes.callComplete(call.uniqueCallId));
      when(() => h.calls.get(call.uniqueCallId)).thenAnswer((_) async => call);
      stubLeadDetail(priya);
      await h.start(tester, user: staffUser);
      await tester.pumpAndSettle();
      expect(find.text('Save call record'), findsOneWidget);
    });

    testWidgets('signed out: the notification screen waits for login', (tester) async {
      final call = pendingCall();
      when(() => h.monitoring.takeLaunchRoute()).thenAnswer((_) async => AppRoutes.callComplete(call.uniqueCallId));
      await h.start(tester);
      expect(find.text('Save call record'), findsNothing);
      verifyNever(() => h.calls.get(any()));
    });

    testWidgets('one saved customer on the number is picked for the user', (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall();
      stubComplete(call);
      when(() => h.leads.lookup('+919811112222')).thenAnswer(
        (_) async => const CallerLookup(status: LookupStatus.existingUser, phone: '+919811112222', matches: [priya]),
      );
      stubLeadDetail(priya);

      await open(tester, AppRoutes.callComplete(call.uniqueCallId), extra: call);
      expect(find.text('This number belongs to a saved customer:'), findsOneWidget);
      expect(field('Customer name'), findsNothing);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Priya Nair'), findsWidgets);

      await chooseResult(tester, 'Interested');
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();

      final form = verify(() => h.calls.complete(call.uniqueCallId, captureAny())).captured.single as CallCompletion;
      expect(form.leadId, 30);
      expect(form.toJson().containsKey('lead_update'), isFalse); // nothing changed
    });

    testWidgets("a saved customer's earlier calls show who attended and the notes", (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair'), status: 'ANSWERED');
      stubLeadDetail(priya);
      final earlier = CallRecord(
        id: 2,
        uniqueCallId: '11111111-2222-3333-4444-555555555555',
        callType: 'INCOMING',
        callStatus: 'COMPLETED',
        callOutcome: 'ANSWERED',
        callStartedAt: DateTime(2026, 12, 10, 11),
        duration: 120,
        staff: const CallStaff(id: 12, name: 'Ravi Kumar'),
        notes: 'Asked for the fee structure',
        callResult: 'INTERESTED',
      );
      when(() => h.leads.calls(30, page: any(named: 'page')))
          .thenAnswer((_) async => Paginated<CallRecord>(count: 2, results: [call, earlier]));

      await open(tester, AppRoutes.callComplete(call.uniqueCallId), extra: call);
      expect(find.text('Call in progress'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(field('Customer name'), findsNothing);
      expect(find.text('Earlier calls (1)'), findsOneWidget); // this call is not listed
      expect(find.text('Attended by Ravi Kumar'), findsOneWidget);
      expect(find.text('Asked for the fee structure'), findsOneWidget);
    });

    testWidgets('opened during the call: filled in now, saved once the call has ended', (tester) async {
      await h.start(tester, user: staffUser);
      final ongoing = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair'), status: 'ANSWERED');
      stubComplete(ongoing);
      stubLeadDetail(priya);
      when(() => h.calls.get(ongoing.uniqueCallId)).thenAnswer((_) async => ongoing);

      await open(tester, AppRoutes.callComplete(ongoing.uniqueCallId), extra: ongoing);
      expect(find.text('The call is still going. You can fill this in now and save once it ends.'), findsOneWidget);

      await chooseResult(tester, 'Interested');
      await tester.enterText(field('Notes'), 'Asked about fees');
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();
      expect(find.textContaining("The call hasn't ended yet"), findsOneWidget);
      verifyNever(() => h.calls.complete(any(), any()));

      // The call ends; the next save goes through with what was typed.
      when(() => h.calls.get(ongoing.uniqueCallId)).thenAnswer((_) async => pendingCall(
            lead: const CallLead(id: 30, name: 'Priya Nair'),
          ));
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();
      final form = verify(() => h.calls.complete(ongoing.uniqueCallId, captureAny())).captured.single as CallCompletion;
      expect(form.toJson()['notes'], 'Asked about fees');
      expect(find.text('Call record saved.'), findsOneWidget);
    });

    testWidgets('a customer changed by someone else meanwhile is reloaded, not overwritten', (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall(lead: const CallLead(id: 30, name: 'Priya Nair'));
      stubLeadDetail(priya);
      when(() => h.calls.complete(call.uniqueCallId, any()))
          .thenThrow(ApiException(code: ApiErrorCode.leadModified, message: 'Changed', statusCode: 409));

      await open(tester, AppRoutes.callComplete(call.uniqueCallId), extra: call);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Location'), 'Ernakulam');
      await chooseResult(tester, 'Interested');
      const newer = Lead(
        id: 30,
        name: 'Priya N. Nair',
        phone: '+919811112222',
        normalizedPhone: '+919811112222',
        location: 'Kochi',
        pipeline: 1,
        pipelineLabel: 'Webinar',
        pipelineIsDefault: false,
        updatedAtRaw: '2026-12-21T08:00:00Z',
      );
      when(() => h.leads.get(30)).thenAnswer((_) async => newer);
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Someone else changed this customer'), findsOneWidget);
      expect(find.text('Priya N. Nair'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(field('Customer name'), findsNothing);
    });

    testWidgets('a new caller needs a name, and a follow-up needs a date', (tester) async {
      await h.start(tester, user: staffUser);
      final call = pendingCall();
      stubComplete(call);
      when(() => h.leads.lookup(any())).thenAnswer(
        (_) async => const CallerLookup(status: LookupStatus.newUser, phone: '+919811112222', matches: []),
      );

      await open(tester, AppRoutes.callComplete(call.uniqueCallId), extra: call);
      expect(tester.widget<TextFormField>(field('Phone number')).enabled, isFalse); // from the call

      await chooseResult(tester, 'Follow-up required');
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);

      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();
      expect(find.text('Customer name is required.'), findsOneWidget);
      expect(find.text('Pick a follow-up date.'), findsOneWidget);
      verifyNever(() => h.calls.complete(any(), any()));

      await tester.enterText(field('Customer name'), 'Priya Nair');
      await tester.tap(find.text('Pick date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save call record'));
      await tester.pumpAndSettle();

      final form = verify(() => h.calls.complete(call.uniqueCallId, captureAny())).captured.single as CallCompletion;
      expect(form.leadId, isNull);
      final json = form.toJson();
      expect(json['new_lead'], containsPair('name', 'Priya Nair'));
      expect((json['new_lead'] as Map).containsKey('phone'), isFalse); // the server uses the caller's number
      expect(json['follow_up_required'], isTrue);
      expect(json['follow_up_date'], isNotNull);
    });

    testWidgets('other details can be added on a customer and shown on detail', (tester) async {
      await h.start(tester, user: staffUser);
      const saved = Lead(
        id: 42,
        name: 'Amina',
        phone: '+919822223333',
        normalizedPhone: '+919822223333',
        pipeline: 1,
        pipelineLabel: 'Direct Call',
        updatedAtRaw: '2026-12-23T10:00:00Z',
        otherDetails: [LeadOtherDetail(id: 1, key: 'Father Name', value: 'Abdul Rahman')],
      );
      when(() => h.leads.create(
            name: any(named: 'name'),
            phone: any(named: 'phone'),
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: any(named: 'pipeline'),
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: any(named: 'confirmSharedPhone'),
          )).thenAnswer((_) async => saved);
      stubLeadDetail(saved);

      await open(tester, AppRoutes.leadNew);
      await tester.enterText(field('Customer name'), 'Amina');
      await tester.enterText(field('Phone number'), '9822223333');
      await tester.tap(find.text('Add detail'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Key'), 'Father Name');
      await tester.enterText(field('Value'), 'Abdul Rahman');

      final saveBtn = find.descendant(of: find.byType(Form), matching: find.text('Add customer'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      verify(() => h.leads.create(
            name: 'Amina',
            phone: '9822223333',
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: null,
            otherDetails: const [LeadOtherDetail(key: 'Father Name', value: 'Abdul Rahman')],
            confirmSharedPhone: false,
          )).called(1);

      expect(find.text('Other details'), findsOneWidget);
      expect(find.text('Father Name'), findsOneWidget);
      expect(find.text('Abdul Rahman'), findsOneWidget);
    });
  });
}
