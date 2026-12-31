// "Continue with Google" and "Continue with Apple", with no server and no real account sheets.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joina/app.dart';
import 'package:joina/auth/auth_providers.dart';
import 'package:joina/auth/auth_repository.dart';
import 'package:joina/auth/in_memory_auth_repository.dart';
import 'package:joina/profile/in_memory_profile_repository.dart';
import 'package:material_ui/material_ui.dart';

const _android = {SignInMethod.google};
const _iphone = {SignInMethod.apple, SignInMethod.google};

Future<InMemoryAuthRepository> _start(WidgetTester tester, Set<SignInMethod> methods) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryAuthRepository(signInMethods: methods);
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

final _google = find.byKey(const Key('continue-google'));
final _apple = find.byKey(const Key('continue-apple'));

Future<void> _press(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

String _nameField(WidgetTester tester) =>
    tester.widget<TextFormField>(find.byKey(const Key('name'))).controller!.text;

void main() {
  testWidgets('no Google or Apple button where they are not set up (the website, older builds)', (tester) async {
    await _start(tester, const {});
    expect(_google, findsNothing);
    expect(_apple, findsNothing);
    expect(find.text('or'), findsNothing);
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    expect(_google, findsNothing);
    expect(_apple, findsNothing);
  });

  testWidgets('Android offers Google only, on Log in and on Create account', (tester) async {
    await _start(tester, _android);
    expect(_google, findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(_apple, findsNothing);
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    expect(_google, findsOneWidget);
    expect(_apple, findsNothing);
  });

  testWidgets('iPhone offers Apple and Google, Apple first', (tester) async {
    await _start(tester, _iphone);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(tester.getTopLeft(_apple).dy, lessThan(tester.getTopLeft(_google).dy));
    expect(tester.getSize(_apple).height, tester.getSize(_google).height);
  });

  testWidgets('a new person continues with Google, confirms their name once, and goes to the phone step', (tester) async {
    final repo = await _start(tester, _android);
    await _press(tester, _google);

    // No password and no email code: Google has already confirmed the email.
    expect(repo.sentCodes, isEmpty);
    expect(repo.currentUser?.email, 'ada@gmail.com');
    expect(find.text('Confirm your name'), findsOneWidget);
    expect(_nameField(tester), 'Ada O', reason: 'starts from the name Google gave');

    // A nickname or a single name is not enough.
    await tester.enterText(find.byKey(const Key('name')), 'Ada');
    await _tap(tester, 'Continue');
    expect(find.text('Confirm your name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await _tap(tester, 'Continue');
    expect(find.text('Add your phone number'), findsOneWidget);

    // Coming back in with Google does not ask for the name again.
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsWidgets);
    await _press(tester, _google);
    expect(find.text('Add your phone number'), findsOneWidget);
    expect(find.text('Confirm your name'), findsNothing);
  });

  testWidgets('Apple gives no name, so the person types it', (tester) async {
    final repo = await _start(tester, _iphone);
    await _press(tester, _apple);
    expect(repo.currentUser?.email, 'ada@icloud.com');
    expect(find.text('Confirm your name'), findsOneWidget);
    expect(_nameField(tester), isEmpty);

    await _tap(tester, 'Continue');
    expect(find.text('Confirm your name'), findsOneWidget, reason: 'a name is needed');

    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await _tap(tester, 'Continue');
    expect(find.text('Add your phone number'), findsOneWidget);
  });

  testWidgets('the name step cannot be skipped by closing and reopening the app', (tester) async {
    final repo = await _start(tester, _android);
    await _press(tester, _google);
    expect(find.text('Confirm your name'), findsOneWidget);

    // A fresh start of the app, still signed in.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        profileRepositoryProvider.overrideWithValue(InMemoryProfileRepository(repo)),
      ],
      child: const JoinaApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Confirm your name'), findsOneWidget);
    expect(find.text('Add your phone number'), findsNothing);
  });

  testWidgets('closing the Google sheet leaves the person on Log in, with no error', (tester) async {
    final repo = await _start(tester, _android);
    repo.closesSheet = true;
    await _press(tester, _google);
    expect(repo.currentUser, isNull);
    expect(find.text('Log in'), findsWidgets);
    expect(find.byKey(const Key('form-error')), findsNothing);
    // And the button works again afterwards.
    repo.closesSheet = false;
    await _press(tester, _google);
    expect(find.text('Confirm your name'), findsOneWidget);
  });

  testWidgets('when Google cannot sign the person in, the reason is shown and email still works', (tester) async {
    final repo = await _start(tester, _android);
    repo.sheetFailure = const AuthFailure('Couldn\'t sign in with Google. Check your connection and try again.');
    await _press(tester, _google);
    expect(repo.currentUser, isNull);
    expect(find.text('Couldn\'t sign in with Google. Check your connection and try again.'), findsOneWidget);
    expect(find.byKey(const Key('email')), findsOneWidget);
  });

  testWidgets('Google with the email of an existing account opens that same account', (tester) async {
    final repo = await _start(tester, _android);
    // An email-and-password account, taken past the phone step.
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await tester.enterText(find.byKey(const Key('email')), 'ada@gmail.com');
    await tester.enterText(find.byKey(const Key('password')), 'joina2026');
    await _tap(tester, 'Create account');
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await _tap(tester, 'Confirm');
    await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
    await _tap(tester, 'Send code');
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await _tap(tester, 'Verify phone');
    final id = repo.currentUser!.id;
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();

    await _press(tester, _google);
    expect(repo.currentUser?.id, id, reason: 'the same account, not a second one');
    expect(find.text('Confirm your name'), findsNothing);
    expect(find.text('Add your phone number'), findsNothing, reason: 'the phone step was already done');
  });

  testWidgets('an account made with Google has no password until one is set by a reset', (tester) async {
    final repo = await _start(tester, _android);
    await _press(tester, _google);
    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await _tap(tester, 'Continue');
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('email')), 'ada@gmail.com');
    await tester.enterText(find.byKey(const Key('password')), 'joina2026');
    await _tap(tester, 'Log in');
    expect(repo.currentUser, isNull);
    expect(find.byKey(const Key('form-error')), findsOneWidget);
  });
}
