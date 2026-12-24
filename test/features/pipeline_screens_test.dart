import 'package:app/core/api/api_exception.dart';
import 'package:app/core/routing/app_routes.dart';
import 'package:app/features/pipelines/models/pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_harness.dart';

/// Admin pipeline management, and the server's pipelines in lead filters
/// and forms.
void main() {
  late AppHarness h;

  setUpAll(AppHarness.registerFallbacks);
  setUp(() => h = AppHarness());

  Finder navItem(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));
  Finder tileOf(String name) => find.ancestor(of: find.text(name), matching: find.byType(ListTile));
  Finder deleteIn(String name) => find.descendant(of: tileOf(name), matching: find.byIcon(Icons.delete_outline));
  Finder renameIn(String name) => find.descendant(of: tileOf(name), matching: find.byIcon(Icons.edit_outlined));
  IconButton button(WidgetTester tester, Finder finder) =>
      tester.widget<IconButton>(find.ancestor(of: finder, matching: find.byType(IconButton)));

  Future<void> openPipelines(WidgetTester tester) async {
    await tester.tap(navItem('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pipelines'));
    await tester.pumpAndSettle();
  }

  group('Pipeline management (Admin)', () {
    testWidgets('lists pipelines; the default and in-use ones cannot be deleted', (tester) async {
      await h.start(tester, user: adminUser);
      await openPipelines(tester);

      expect(find.text('Direct Call'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('3 customers'), findsOneWidget);
      expect(button(tester, deleteIn('Direct Call')).onPressed, isNull);
      expect(button(tester, deleteIn('Webinar')).onPressed, isNull);
      expect(button(tester, deleteIn('Referral')).onPressed, isNotNull);
    });

    testWidgets('adds a pipeline; a duplicate name stays in the dialog', (tester) async {
      when(() => h.pipelines.create('Webinar')).thenThrow(ApiException(
        code: ApiErrorCode.validation,
        message: 'Invalid input.',
        statusCode: 400,
        details: {
          'name': ['A pipeline with this name already exists.'],
        },
      ));
      when(() => h.pipelines.create('Instagram Ads'))
          .thenAnswer((_) async => const Pipeline(id: 20, name: 'Instagram Ads'));
      await h.start(tester, user: adminUser);
      await openPipelines(tester);

      await tester.tap(find.text('Add pipeline'));
      await tester.pumpAndSettle();
      final nameField = find.widgetWithText(TextFormField, 'Pipeline name');
      await tester.enterText(nameField, 'Webinar');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('A pipeline with this name already exists.'), findsOneWidget);

      await tester.enterText(nameField, 'Instagram Ads');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Pipeline "Instagram Ads" added.'), findsOneWidget);
      expect(tileOf('Instagram Ads'), findsOneWidget);
    });

    testWidgets('renames a pipeline', (tester) async {
      when(() => h.pipelines.rename(1, 'Webinars 2027'))
          .thenAnswer((_) async => const Pipeline(id: 1, name: 'Webinars 2027', leadCount: 3));
      await h.start(tester, user: adminUser);
      await openPipelines(tester);

      await tester.tap(renameIn('Webinar'));
      await tester.pumpAndSettle();
      expect(find.text('Rename pipeline'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'Pipeline name'), 'Webinars 2027');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      verify(() => h.pipelines.rename(1, 'Webinars 2027')).called(1);
      expect(tileOf('Webinars 2027'), findsOneWidget);
      expect(find.text('Webinar'), findsNothing);
    });

    testWidgets('deletes an unused pipeline after confirming', (tester) async {
      when(() => h.pipelines.delete(9)).thenAnswer((_) async {});
      await h.start(tester, user: adminUser);
      await openPipelines(tester);

      await tester.tap(deleteIn('Referral'));
      await tester.pumpAndSettle();
      expect(find.text('Delete pipeline?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      verify(() => h.pipelines.delete(9)).called(1);
      expect(tileOf('Referral'), findsNothing);
      expect(find.text('Pipeline "Referral" deleted.'), findsOneWidget);
    });

    testWidgets('a pipeline that got customers meanwhile is kept, with the reason', (tester) async {
      when(() => h.pipelines.delete(9)).thenThrow(ApiException(
        code: ApiErrorCode.pipelineInUse,
        message: 'In use',
        statusCode: 409,
        details: {'lead_count': 2},
      ));
      await h.start(tester, user: adminUser);
      await openPipelines(tester);

      await tester.tap(deleteIn('Referral'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.textContaining("Can't delete: 2 customers use this pipeline"), findsOneWidget);
      expect(tileOf('Referral'), findsOneWidget);
    });

    testWidgets('Staff have no Pipelines entry and cannot open the screen', (tester) async {
      await h.start(tester, user: staffUser);
      await tester.tap(navItem('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Pipelines'), findsNothing);

      GoRouter.of(tester.element(find.byType(NavigationBar))).go(AppRoutes.pipelines);
      await tester.pumpAndSettle();
      expect(find.text('Add pipeline'), findsNothing);
    });
  });

  group('Pipelines from the server in leads', () {
    testWidgets('filter chips come from the server and filter by id', (tester) async {
      await h.start(tester, user: staffUser);
      await tester.tap(navItem('Leads'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Referral'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Webinar'));
      await tester.pumpAndSettle();

      verify(() => h.leads.list(page: any(named: 'page'), search: any(named: 'search'), pipeline: 1)).called(1);
    });

    testWidgets('the lead form shows the default and sends the chosen pipeline id', (tester) async {
      when(() => h.leads.create(
            name: any(named: 'name'),
            phone: any(named: 'phone'),
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: any(named: 'pipeline'),
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: any(named: 'confirmSharedPhone'),
          )).thenThrow(ApiException(code: 'X', message: 'stop here'));
      await h.start(tester, user: staffUser);
      GoRouter.of(tester.element(find.byType(NavigationBar))).push(AppRoutes.leadNew);
      await tester.pumpAndSettle();

      final dropdown = find.widgetWithText(DropdownButtonFormField<int>, 'Pipeline');
      expect(find.descendant(of: dropdown, matching: find.text('Direct Call')), findsOneWidget);

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Referral').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Customer name'), 'Arun');
      await tester.enterText(find.widgetWithText(TextFormField, 'Phone number'), '98111 12222');
      await tester.tap(find.descendant(of: find.byType(Form), matching: find.text('Add customer')));
      await tester.pumpAndSettle();

      verify(() => h.leads.create(
            name: 'Arun',
            phone: '98111 12222',
            address: any(named: 'address'),
            location: any(named: 'location'),
            pipeline: 9,
            otherDetails: any(named: 'otherDetails'),
            confirmSharedPhone: false,
          )).called(1);
    });
  });
}
