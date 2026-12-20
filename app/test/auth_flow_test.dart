import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joina/app.dart';
import 'package:joina/auth/auth_providers.dart';
import 'package:joina/auth/in_memory_auth_repository.dart';
import 'package:joina/profile/in_memory_profile_repository.dart';

Future<InMemoryAuthRepository> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryAuthRepository();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repo),
      profileRepositoryProvider.overrideWithValue(InMemoryProfileRepository(repo)),
    ],
    child: const JoinaApp(),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _type(WidgetTester tester, String key, String value) =>
    tester.enterText(find.byKey(Key(key)), value);

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

Future<void> _signUp(WidgetTester tester, {String password = 'joina2026'}) async {
  await tester.tap(find.text('New to Joina? Create an account'));
  await tester.pumpAndSettle();
  await _type(tester, 'name', 'Ada Okafor');
  await _type(tester, 'email', 'ada@example.com');
  await _type(tester, 'password', password);
  await _tap(tester, 'Create account');
}

void main() {
  testWidgets('someone who is not signed in lands on log in', (tester) async {
    await _start(tester);
    expect(find.text('Log in'), findsWidgets);
    expect(find.byKey(const Key('log-out')), findsNothing);
  });

  testWidgets('T014 + T015: sign up, confirm email, log out and log back in', (tester) async {
    final repo = await _start(tester);
    await _signUp(tester);

    expect(find.text('Confirm your email'), findsOneWidget);
    expect(repo.sentCodes, ['ada@example.com']);
    expect(repo.currentUser, isNull, reason: 'nobody is signed in before the code is entered');

    await _type(tester, 'code', '000000');
    await _tap(tester, 'Confirm');
    expect(find.byKey(const Key('form-error')), findsOneWidget);
    expect(repo.currentUser, isNull);

    await _type(tester, 'code', '123456');
    await _tap(tester, 'Confirm');
    expect(find.text('Add your phone number'), findsOneWidget);

    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsWidgets);

    await _type(tester, 'email', 'ada@example.com');
    await _type(tester, 'password', 'joina2026');
    await _tap(tester, 'Log in');
    expect(find.text('Add your phone number'), findsOneWidget);
  });

  testWidgets('T015: an unconfirmed email cannot log in and is sent to the code screen', (tester) async {
    final repo = await _start(tester);
    await _signUp(tester);
    await tester.tap(find.text('I tapped the link. Log in'));
    await tester.pumpAndSettle();

    await _type(tester, 'email', 'ada@example.com');
    await _type(tester, 'password', 'joina2026');
    await _tap(tester, 'Log in');

    expect(find.text('Confirm your email'), findsOneWidget);
    expect(repo.currentUser, isNull);
    expect(repo.sentCodes.length, 2, reason: 'a fresh code is sent');
  });

  testWidgets('T014: wrong password shows a message', (tester) async {
    await _start(tester);
    await _signUp(tester);
    await _type(tester, 'code', '123456');
    await _tap(tester, 'Confirm');
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();

    await _type(tester, 'email', 'ada@example.com');
    await _type(tester, 'password', 'wrongpass1');
    await _tap(tester, 'Log in');
    expect(find.text("That email and password don't match."), findsOneWidget);
  });

  testWidgets('T014: weak passwords and bad emails are caught before sending', (tester) async {
    final repo = await _start(tester);
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    await _type(tester, 'name', 'Ada');
    await _type(tester, 'email', 'not-an-email');
    await _type(tester, 'password', 'short');
    await _tap(tester, 'Create account');

    expect(find.text('Enter your first and last name'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(repo.sentCodes, isEmpty);
  });

  testWidgets('T014: password reset with the emailed code', (tester) async {
    final repo = await _start(tester);
    await _signUp(tester);
    await _type(tester, 'code', '123456');
    await _tap(tester, 'Confirm');
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();

    await _type(tester, 'email', 'ada@example.com');
    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Send code');
    expect(repo.sentCodes.last, 'ada@example.com');

    await _type(tester, 'code', '123456');
    await _type(tester, 'password', 'newpass2027');
    await _tap(tester, 'Set new password');
    expect(find.text('Add your phone number'), findsOneWidget);

    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();
    await _type(tester, 'email', 'ada@example.com');
    await _type(tester, 'password', 'newpass2027');
    await _tap(tester, 'Log in');
    expect(find.text('Add your phone number'), findsOneWidget);
  });
}
