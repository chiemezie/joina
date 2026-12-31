import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:joina/admin/admin_repository.dart';
import 'package:joina/admin/in_memory_admin_repository.dart';
import 'package:joina/app.dart';
import 'package:joina/auth/auth_providers.dart';
import 'package:joina/auth/in_memory_auth_repository.dart';
import 'package:joina/profile/in_memory_profile_repository.dart';
import 'package:joina/profile/profile.dart';
import 'package:joina/screens/admin/admin_routes.dart';
import 'package:joina/screens/onboarding/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

Future<void> _signUp(WidgetTester tester, String name, String email) async {
  await tester.tap(find.text('New to Joina? Create an account'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('name')), name);
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(find.byKey(const Key('password')), 'joina2026');
  await _tap(tester, 'Create account');
  await tester.enterText(find.byKey(const Key('code')), '123456');
  await _tap(tester, 'Confirm');
}

Future<void> _logIn(WidgetTester tester, String email) async {
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(find.byKey(const Key('password')), 'joina2026');
  await _tap(tester, 'Log in');
}

Future<void> _logOut(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('log-out')));
  await tester.pumpAndSettle();
}

/// One Joina, opened either as the phone app (riders) or as the website (the Joina team), the
/// way it is in real life (T100). Both share the same accounts.
class _Joina {
  _Joina() {
    profiles = InMemoryProfileRepository(auth, today: DateTime(2026, 12, 20));
    admin = InMemoryAdminRepository(auth, profiles);
  }

  final auth = InMemoryAuthRepository();
  late final InMemoryProfileRepository profiles;
  late final InMemoryAdminRepository admin;

  Future<void> _open(WidgetTester tester, {required bool website}) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        if (website) adminRoutesProvider.overrideWithValue(adminRoutes()),
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles),
        adminRepositoryProvider.overrideWithValue(admin),
        photoPickerProvider
            .overrideWithValue(({required bool camera}) async => PickedPhoto('me.jpg', Uint8List.fromList(List.filled(2000, 1)))),
        birthDatePickerProvider.overrideWithValue((context, current) async => DateTime(1995, 3, 12)),
      ],
      child: const JoinaApp(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openPhoneApp(WidgetTester tester) => _open(tester, website: false);
  Future<void> openWebsite(WidgetTester tester) => _open(tester, website: true);

  GoRouter router(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(JoinaApp))).read(routerProvider);
}

/// On the phone app, Ada signs up and sends her profile for review, then logs out.
Future<_Joina> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final joina = _Joina();
  addTearDown(joina.admin.dispose);
  await joina.openPhoneApp(tester);
  await _signUp(tester, 'Ada Okafor', 'ada@example.com');
  await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
  await _tap(tester, 'Send code');
  await tester.enterText(find.byKey(const Key('code')), '123456');
  await _tap(tester, 'Verify phone');
  await tester.tap(find.byKey(const Key('dob')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Female'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('take-photo')));
  await tester.pumpAndSettle();
  await _tap(tester, 'Send for review');
  expect(find.textContaining('checking your profile'), findsOneWidget);
  await _logOut(tester);
  return joina;
}

/// The admin makes their account on the phone app, as everyone does, then logs in on the website
/// and sets up the authenticator app.
Future<void> _adminIn(WidgetTester tester, _Joina joina) async {
  await _signUp(tester, 'Joina Admin', 'admin@joina.test');
  await _logOut(tester);
  await joina.openWebsite(tester);
  await _logIn(tester, 'admin@joina.test');
  expect(find.text('Protect your admin account'), findsOneWidget);
  expect(find.byKey(const Key('qr')), findsOneWidget);
  await tester.enterText(find.byKey(const Key('admin-code')), '654321');
  await _tap(tester, 'Turn on and continue');
  expect(find.textContaining('didn\'t work'), findsOneWidget);
  await tester.enterText(find.byKey(const Key('admin-code')), '123456');
  await _tap(tester, 'Turn on and continue');
  expect(find.byKey(const Key('tab-review')), findsOneWidget);
}

void main() {
  testWidgets('T026-T028: admin sets up the second step, sees Ada in the queue and rejects with a reason', (tester) async {
    final joina = await _start(tester);
    await _adminIn(tester, joina);
    expect(find.text('1 waiting, oldest first. Open one to approve or reject the photo.'), findsOneWidget);
    expect(find.text('Ada Okafor'), findsOneWidget);
    expect(find.textContaining('Female'), findsOneWidget);

    await tester.tap(find.text('Ada Okafor'));
    await tester.pumpAndSettle();
    expect(find.text('+2348031234567'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
    expect(find.textContaining('12 March 1995 (age 31)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('reject')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-reject')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose a reason'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reason-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-reject')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing waiting right now.'), findsOneWidget);
    expect(joina.profiles.pendingReview(), isEmpty);
    await tester.pump(const Duration(seconds: 5)); // let the message close
    await tester.pumpAndSettle();

    // Ada sees the reason on her phone and can upload a new photo.
    await _logOut(tester);
    await joina.openPhoneApp(tester);
    await _logIn(tester, 'ada@example.com');
    expect(find.text(rejectionReasons[1]), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Send for review'), findsOneWidget);
  });

  testWidgets('T028: approving moves the user to the NIN step; later sign-ins ask for the code', (tester) async {
    final joina = await _start(tester);
    await _adminIn(tester, joina);
    await tester.tap(find.text('Ada Okafor'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Approve photo');
    expect(find.text('Nothing waiting right now.'), findsOneWidget);
    expect(find.textContaining('Photo approved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the message close
    await tester.pumpAndSettle();

    // Next sign-in: password, then the code. No setup this time.
    await _logOut(tester);
    await _logIn(tester, 'admin@joina.test');
    expect(find.text('Enter your admin code'), findsOneWidget);
    expect(find.byKey(const Key('qr')), findsNothing);
    await tester.enterText(find.byKey(const Key('admin-code')), '123456');
    await _tap(tester, 'Continue');
    expect(find.byKey(const Key('tab-review')), findsOneWidget);

    await _logOut(tester);
    await joina.openPhoneApp(tester);
    await _logIn(tester, 'ada@example.com');
    expect(find.byKey(const Key('log-out')), findsOneWidget);
    expect(find.byKey(const Key('tab-review')), findsNothing);
  });

  testWidgets('T039 + T038: admin finds Ada, suspends and reinstates her, and the audit log shows it', (tester) async {
    final joina = await _start(tester);
    await _adminIn(tester, joina);
    await tester.tap(find.text('Ada Okafor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reason-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-reject')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab-people')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-search')), 'ada');
    await tester.tap(find.byKey(const Key('people-search-go')));
    await tester.pumpAndSettle();
    expect(find.text('Ada Okafor'), findsOneWidget);
    expect(find.text('Photo rejected'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Suspend'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-suspend')));
    await tester.pumpAndSettle();
    expect(find.text('Write a short reason.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('suspend-reason')), 'Fake profile');
    await tester.tap(find.byKey(const Key('confirm-suspend')));
    await tester.pumpAndSettle();
    expect(find.text('Suspended'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // The admin's own account can't be suspended.
    await tester.enterText(find.byKey(const Key('people-search')), 'admin');
    await tester.tap(find.byKey(const Key('people-search-go')));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsWidgets);
    expect(find.widgetWithText(OutlinedButton, 'Suspend'), findsNothing);

    await tester.tap(find.byKey(const Key('tab-log')));
    await tester.pumpAndSettle();
    expect(find.text('Reason: Fake profile'), findsOneWidget);
    expect(find.text('Reason: ${rejectionReasons[0]}'), findsOneWidget);

    // Ada now sees the suspended screen on her phone.
    await _logOut(tester);
    await joina.openPhoneApp(tester);
    await _logIn(tester, 'ada@example.com');
    expect(find.text('Your account is on hold'), findsOneWidget);
    await _logOut(tester);

    // Reinstated, she is back where she was.
    await joina.openWebsite(tester);
    await _logIn(tester, 'admin@joina.test');
    await tester.enterText(find.byKey(const Key('admin-code')), '123456');
    await _tap(tester, 'Continue');
    await tester.tap(find.byKey(const Key('tab-people')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-search')), 'ada');
    await tester.tap(find.byKey(const Key('people-search-go')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Reinstate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-reinstate')));
    await tester.pumpAndSettle();
    expect(find.text('Photo rejected'), findsOneWidget);
  });

  testWidgets('a normal user cannot open the admin pages, on the phone or on the website', (tester) async {
    final joina = await _start(tester);
    await _logIn(tester, 'ada@example.com');
    expect(find.byKey(const Key('tab-review')), findsNothing);
    expect(find.textContaining('checking your profile'), findsOneWidget);
    await _logOut(tester);

    await joina.openWebsite(tester);
    await _logIn(tester, 'ada@example.com');
    for (final path in ['/admin', '/admin/people', '/admin/log', '/admin/review/someone']) {
      joina.router(tester).go(path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tab-review')), findsNothing, reason: path);
      expect(find.text('Joina is on your phone'), findsOneWidget, reason: path);
    }
  });

  test('profile model status list matches the database', () {
    expect(AccountStatus.fromDb('photo_rejected'), AccountStatus.photoRejected);
  });

  testWidgets('T014 + T026: an admin resetting a password enters the authenticator code before the new password',
      (tester) async {
    final joina = await _start(tester);
    await _adminIn(tester, joina);
    await _logOut(tester);

    await tester.enterText(find.byKey(const Key('email')), 'admin@joina.test');
    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Send code');
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await _tap(tester, 'Continue');

    // The authenticator comes first: Supabase refuses an admin's new password without it.
    expect(find.text('Enter your admin code'), findsOneWidget);
    expect(find.text('Choose a new password'), findsNothing);
    await tester.enterText(find.byKey(const Key('admin-code')), '123456');
    await _tap(tester, 'Continue');

    expect(find.text('Choose a new password'), findsOneWidget);
    expect(find.byKey(const Key('tab-review')), findsNothing, reason: 'no admin pages until the password is set');
    await tester.enterText(find.byKey(const Key('password')), 'newadmin2027');
    await _tap(tester, 'Save password');
    expect(find.text('Password changed'), findsOneWidget);

    // The authenticator step is not asked for a second time.
    await _tap(tester, 'Continue');
    expect(find.byKey(const Key('tab-review')), findsOneWidget);
  });

  group('T100: the phone apps have no admin pages', () {
    testWidgets('an admin on the phone is a rider: no authenticator step and no admin pages', (tester) async {
      final joina = await _start(tester);
      await _signUp(tester, 'Joina Admin', 'admin@joina.test');
      expect(find.text('Protect your admin account'), findsNothing);
      expect(find.byKey(const Key('tab-review')), findsNothing);
      expect(find.byKey(const Key('phone')), findsOneWidget, reason: 'the rider\'s phone step');

      // Asking for an admin page by its address goes back to the rider's page.
      for (final path in ['/admin', '/admin/people', '/admin/log', '/admin/review/someone']) {
        joina.router(tester).go(path);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tab-review')), findsNothing, reason: path);
        expect(find.byKey(const Key('phone')), findsOneWidget, reason: path);
      }
    });

    testWidgets('an admin resetting a password on the phone still enters the authenticator code first',
        (tester) async {
      await _start(tester);
      await _signUp(tester, 'Joina Admin', 'admin@joina.test');
      await _logOut(tester);

      await tester.enterText(find.byKey(const Key('email')), 'admin@joina.test');
      await tester.tap(find.text('Forgot your password?'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Send code');
      await tester.enterText(find.byKey(const Key('code')), '123456');
      await _tap(tester, 'Continue');

      // Supabase refuses an admin's new password without the authenticator, on any device.
      expect(find.text('Protect your admin account'), findsOneWidget);
      expect(find.text('Choose a new password'), findsNothing);
      await tester.enterText(find.byKey(const Key('admin-code')), '123456');
      await _tap(tester, 'Turn on and continue');

      expect(find.text('Choose a new password'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('password')), 'newadmin2027');
      await _tap(tester, 'Save password');
      expect(find.text('Password changed'), findsOneWidget);
      await _tap(tester, 'Continue');
      expect(find.byKey(const Key('tab-review')), findsNothing);
      expect(find.byKey(const Key('phone')), findsOneWidget);
    });
  });

  group('T100: the website is for the Joina team only', () {
    testWidgets('no sign-up on the website, and it says who the website is for', (tester) async {
      final joina = await _start(tester);
      expect(find.text('New to Joina? Create an account'), findsOneWidget, reason: 'the phone app has sign-up');
      expect(find.byKey(const Key('team-only')), findsNothing);

      await joina.openWebsite(tester);
      expect(find.text('Log in'), findsWidgets);
      expect(find.text('New to Joina? Create an account'), findsNothing);
      expect(find.byKey(const Key('team-only')), findsOneWidget);
      expect(find.text('Forgot your password?'), findsOneWidget, reason: 'admins can still reset');

      // The sign-up page's address goes back to Log in.
      joina.router(tester).go('/signup');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Create account'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    });

    testWidgets('a rider who logs in on the website is pointed to the app, whatever their status', (tester) async {
      final joina = await _start(tester);
      await joina.openWebsite(tester);
      await _logIn(tester, 'ada@example.com');
      expect(find.text('Joina is on your phone'), findsOneWidget);
      expect(find.textContaining('checking your profile'), findsNothing);

      // No rider page opens by its address either.
      for (final path in ['/', '/onboarding/phone', '/onboarding/profile', '/onboarding/pending']) {
        joina.router(tester).go(path);
        await tester.pumpAndSettle();
        expect(find.text('Joina is on your phone'), findsOneWidget, reason: path);
      }

      await _logOut(tester);
      expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    });

    testWidgets('a rider resetting a password on the website can finish, then is pointed to the app', (tester) async {
      final joina = await _start(tester);
      await joina.openWebsite(tester);
      await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
      await tester.tap(find.text('Forgot your password?'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Send code');
      await tester.enterText(find.byKey(const Key('code')), '123456');
      await _tap(tester, 'Continue');
      expect(find.text('Choose a new password'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('password')), 'adasnew2027');
      await _tap(tester, 'Save password');
      expect(find.text('Password changed'), findsOneWidget);
      await _tap(tester, 'Continue');
      expect(find.text('Joina is on your phone'), findsOneWidget);
    });
  });
}
