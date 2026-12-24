import 'package:app/app.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers/app_harness.dart';

/// Login, session restore and logout through the real app shell.
void main() {
  late AppHarness h;

  setUpAll(AppHarness.registerFallbacks);
  setUp(() => h = AppHarness());

  void stubLogin(Future<dynamic> Function() answer) {
    when(() => h.auth.login(email: any(named: 'email'), password: any(named: 'password')))
        .thenAnswer((_) async => await answer());
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).at(0), ' Asha@Example.com ');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret-pass');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('without a session the login screen is shown', (tester) async {
    await h.start(tester);

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('empty fields are validated locally', (tester) async {
    await h.start(tester);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);
    verifyNever(() => h.auth.login(email: any(named: 'email'), password: any(named: 'password')));
  });

  testWidgets('an invalid email is caught before sending', (tester) async {
    await h.start(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'asha');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret-pass');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    verifyNever(() => h.auth.login(email: any(named: 'email'), password: any(named: 'password')));
  });

  testWidgets('wrong credentials show an error', (tester) async {
    stubLogin(() async => throw ApiException(
          code: ApiErrorCode.invalidCredentials,
          message: 'Invalid email or password.',
          statusCode: 401,
        ));
    await h.start(tester);

    await signIn(tester);

    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('successful login opens the dashboard', (tester) async {
    stubLogin(() async => staffUser);
    await h.start(tester);

    await signIn(tester);

    verify(() => h.auth.login(email: ' Asha@Example.com ', password: 'secret-pass')).called(1);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Hello, Asha'), findsOneWidget);
  });

  testWidgets('a stored session opens the app; logout returns to login', (tester) async {
    await h.start(tester, user: staffUser);
    expect(find.text('Hello, Asha'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Asha Menon'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Log out')));
    await tester.pumpAndSettle();

    verify(() => h.auth.logout()).called(1);
    expect(find.text('Sign in to continue'), findsOneWidget);
  });

  testWidgets('an expired stored session returns to login with a notice', (tester) async {
    when(() => h.auth.hasStoredSession()).thenAnswer((_) async => true);
    when(() => h.auth.fetchCurrentUser()).thenAnswer(
      (_) async => throw ApiException(code: ApiErrorCode.notAuthenticated, message: 'x', statusCode: 401),
    );

    await h.start(tester);

    expect(find.text('Your session has ended. Please log in again.'), findsOneWidget);
    verify(() => h.auth.clearSession()).called(1);
  });

  testWidgets('offline at startup uses the cached user', (tester) async {
    when(() => h.auth.hasStoredSession()).thenAnswer((_) async => true);
    when(() => h.auth.fetchCurrentUser()).thenAnswer(
      (_) async => throw ApiException(code: ApiErrorCode.network, message: 'offline'),
    );
    when(() => h.auth.cachedUser()).thenAnswer((_) async => staffUser);

    await h.start(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('config error screen shows the message', (tester) async {
    await tester.pumpWidget(const ConfigErrorApp(message: 'API_BASE_URL is not set.'));

    expect(find.text('Configuration error'), findsOneWidget);
    expect(find.text('API_BASE_URL is not set.'), findsOneWidget);
  });
}
