import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/paginated.dart';
import 'package:app/core/permissions/role.dart';
import 'package:app/features/auth/models/user.dart';
import 'package:app/features/calls/models/call_filters.dart';
import 'package:app/features/calls/models/call_record.dart';
import 'package:app/features/dashboard/models/dashboard_stats.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_harness.dart';

/// Role-based navigation, the dashboard and Admin staff management.
void main() {
  late AppHarness h;

  setUpAll(AppHarness.registerFallbacks);
  setUp(() => h = AppHarness());

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  group('Staff user', () {
    testWidgets('sees their own figures and no admin sections', (tester) async {
      await h.start(tester, user: staffUser);

      expect(find.text('My calls'), findsOneWidget);
      expect(find.text('12'), findsOneWidget); // total calls
      expect(find.text('40'), findsOneWidget); // total leads
      expect(find.text('Team performance'), findsNothing);
      expect(find.text('Leads by pipeline'), findsNothing);
      verifyNever(() => h.stats.staffStats(any(), any()));
      verifyNever(() => h.stats.pipelineStats());
    });

    testWidgets('has a Profile tab and no staff management', (tester) async {
      await h.start(tester, user: staffUser);

      final nav = find.byType(NavigationBar);
      expect(find.descendant(of: nav, matching: find.text('Profile')), findsOneWidget);
      expect(find.descendant(of: nav, matching: find.text('More')), findsNothing);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Staff management'), findsNothing);
    });

    testWidgets('switching back to Dashboard refreshes My calls figures', (tester) async {
      await h.start(tester, user: staffUser);
      expect(find.text('12'), findsOneWidget);

      final nav = find.byType(NavigationBar);
      clearInteractions(h.calls);
      await tester.tap(find.descendant(of: nav, matching: find.text('Calls')));
      await tester.pumpAndSettle();

      // First visit loads Calls once (no duplicate call from AppShell).
      verify(() => h.calls.list(
            page: 1,
            pageSize: 20,
            filters: any(named: 'filters', that: isA<CallFilters>().having((f) => f.perNumber, 'perNumber', isTrue)),
          )).called(1);

      when(() => h.stats.callStats(any(), any())).thenAnswer(
        (_) async => const CallStats(total: 13, answered: 10, missed: 2, rejected: 1, pendingForms: 2, avgDuration: 95),
      );
      clearInteractions(h.stats);

      await tester.tap(find.descendant(of: nav, matching: find.text('Dashboard')));
      await tester.pumpAndSettle();

      verify(() => h.stats.callStats(any(), any())).called(1);
      expect(find.text('13'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);

      // Returning to Calls refreshes the list again.
      clearInteractions(h.calls);
      when(() => h.calls.list(
            page: any(named: 'page'),
            pageSize: any(named: 'pageSize'),
            filters: any(named: 'filters'),
          )).thenAnswer((_) async => Paginated<CallRecord>(
            count: 1,
            results: [
              CallRecord(
                id: 9,
                uniqueCallId: '99999999-1111-2222-3333-444444444444',
                callType: 'INCOMING',
                callStatus: 'COMPLETED',
                callOutcome: 'ANSWERED',
                callStartedAt: DateTime(2026, 12, 23, 10),
                duration: 45,
                phoneNumber: '+919876543211',
              ),
            ],
          ));

      await tester.tap(find.descendant(of: nav, matching: find.text('Calls')));
      await tester.pumpAndSettle();

      verify(() => h.calls.list(
            page: 1,
            pageSize: 20,
            filters: any(named: 'filters'),
          )).called(1);
      expect(find.text('+919876543211'), findsOneWidget);
    });
  });

  group('Admin', () {
    testWidgets('dashboard adds team and pipeline reports', (tester) async {
      await h.start(tester, user: adminUser);

      expect(find.text('Team calls'), findsOneWidget);
      expect(find.text('Team performance'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Leads by pipeline'), findsOneWidget);
      expect(find.text('Webinar'), findsOneWidget);
    });

    testWidgets('changing the period reloads with the new range', (tester) async {
      await h.start(tester, user: adminUser);
      clearInteractions(h.stats);

      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();

      final range = verify(() => h.stats.callStats(captureAny(), captureAny())).captured;
      expect(range[0], range[1]); // from == to == today
      expect(find.text('Calls per day'), findsNothing);
    });

    Future<void> openStaffList(WidgetTester tester) async {
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Staff management'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists staff accounts', (tester) async {
      await h.start(tester, user: adminUser);
      await openStaffList(tester);

      expect(find.text('1 account'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Active'), findsWidgets);
    });

    testWidgets('create shows server field errors, then succeeds', (tester) async {
      await h.start(tester, user: adminUser);
      await openStaffList(tester);

      await tester.tap(find.text('Add staff'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Full name'), 'Neha Das');
      await tester.enterText(field('Username'), 'ravi');
      await tester.enterText(field('Email'), 'neha@example.com');
      await tester.enterText(field('Password'), 'Strong-Pass-1');

      when(() => h.staff.create(
            name: any(named: 'name'),
            username: any(named: 'username'),
            email: any(named: 'email'),
            phone: any(named: 'phone'),
            password: any(named: 'password'),
          )).thenThrow(ApiException(
        code: ApiErrorCode.validation,
        message: 'Invalid input.',
        statusCode: 400,
        details: {
          'username': ['This username is already taken.'],
        },
      ));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text('This username is already taken.'), findsOneWidget);
      expect(find.text('Please correct the highlighted fields.'), findsOneWidget);

      when(() => h.staff.create(
            name: any(named: 'name'),
            username: any(named: 'username'),
            email: any(named: 'email'),
            phone: any(named: 'phone'),
            password: any(named: 'password'),
          )).thenAnswer((_) async => otherStaff);
      await tester.enterText(field('Username'), 'neha');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      verify(() => h.staff.create(
            name: 'Neha Das',
            username: 'neha',
            email: 'neha@example.com',
            phone: '',
            password: 'Strong-Pass-1',
          )).called(1);
      expect(find.text('Staff account created.'), findsOneWidget);
      expect(find.text('Staff'), findsWidgets); // back on the list
    });

    testWidgets('deactivating asks for confirmation', (tester) async {
      when(() => h.staff.setActive(any(), isActive: any(named: 'isActive'))).thenAnswer(
        (_) async => const User(
          id: 12,
          name: 'Ravi Kumar',
          username: 'ravi',
          email: 'ravi@example.com',
          phone: '',
          role: Role.staff,
          isActive: false,
        ),
      );
      await h.start(tester, user: adminUser);
      await openStaffList(tester);

      await tester.tap(find.text('Ravi Kumar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deactivate account'));
      await tester.pumpAndSettle();

      expect(find.textContaining('signed out on every device'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Deactivate')));
      await tester.pumpAndSettle();

      verify(() => h.staff.setActive(otherStaff.id, isActive: false)).called(1);
      expect(find.text('Account deactivated.'), findsOneWidget);
      expect(find.text('Activate account'), findsOneWidget);
    });
  });
}
