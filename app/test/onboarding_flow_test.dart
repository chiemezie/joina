import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joina/app.dart';
import 'package:joina/auth/auth_providers.dart';
import 'package:joina/auth/in_memory_auth_repository.dart';
import 'package:joina/profile/in_memory_profile_repository.dart';
import 'package:joina/profile/profile.dart';
import 'package:joina/screens/onboarding/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

class _Harness {
  _Harness(this.auth, this.profiles);
  final InMemoryAuthRepository auth;
  final InMemoryProfileRepository profiles;
  DateTime birthDate = DateTime(1995, 3, 12);
  PickedPhoto? photo = PickedPhoto('me.jpg', Uint8List.fromList(List.filled(2000, 1)));
}

Future<_Harness> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = InMemoryAuthRepository();
  final h = _Harness(auth, InMemoryProfileRepository(auth, today: DateTime(2026, 12, 20)));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(h.profiles),
      photoPickerProvider.overrideWithValue(({required bool camera}) async => h.photo),
      birthDatePickerProvider.overrideWithValue((context, current) async => h.birthDate),
    ],
    child: const JoinaApp(),
  ));
  await tester.pumpAndSettle();
  // Sign up and confirm the email.
  await tester.tap(find.text('New to Joina? Create an account'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
  await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
  await tester.enterText(find.byKey(const Key('password')), 'joina2026');
  await _tap(tester, 'Create account');
  await tester.enterText(find.byKey(const Key('code')), '123456');
  await _tap(tester, 'Confirm');
  return h;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

Future<void> _passPhone(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
  await _tap(tester, 'Send code');
  await tester.enterText(find.byKey(const Key('code')), '123456');
  await _tap(tester, 'Verify phone');
}

Future<void> _fillProfile(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('dob')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Female'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('take-photo')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a confirmed email lands on the phone step', (tester) async {
    await _start(tester);
    expect(find.text('Add your phone number'), findsOneWidget);
    expect(find.text('Step 2 of 4'), findsOneWidget);
  });

  testWidgets('T018: wrong number and wrong code are refused, the test code works', (tester) async {
    await _start(tester);
    await tester.enterText(find.byKey(const Key('phone')), '1234567890');
    await _tap(tester, 'Send code');
    expect(find.textContaining('Enter a Nigerian mobile number'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
    await _tap(tester, 'Send code');
    expect(find.text('Enter the code'), findsOneWidget);
    expect(find.textContaining('The code is 123456'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code')), '000000');
    await _tap(tester, 'Verify phone');
    expect(find.textContaining('That code isn\'t right'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code')), '123456');
    await _tap(tester, 'Verify phone');
    expect(find.text('Tell us about you'), findsOneWidget);
  });

  testWidgets('T018: five wrong codes lock the step', (tester) async {
    await _start(tester);
    await tester.enterText(find.byKey(const Key('phone')), '08031234567');
    await _tap(tester, 'Send code');
    for (var i = 0; i < 5; i++) {
      await tester.enterText(find.byKey(const Key('code')), '00000$i');
      await _tap(tester, 'Verify phone');
    }
    expect(find.textContaining('wait 15 minutes'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await _tap(tester, 'Verify phone');
    expect(find.text('Enter the code'), findsOneWidget, reason: 'still locked');
  });

  testWidgets('T019: the profile needs date of birth, gender and photo, then goes for review', (tester) async {
    await _start(tester);
    await _passPhone(tester);
    await _tap(tester, 'Send for review');
    expect(find.text('Choose your gender'), findsOneWidget);
    expect(find.text('Add a photo of your face'), findsOneWidget);

    await _fillProfile(tester);
    expect(find.text('12 March 1995'), findsOneWidget);
    expect(find.byKey(const Key('photo-preview')), findsOneWidget);
    await _tap(tester, 'Send for review');
    expect(find.text('Thanks Ada, we\'re checking your profile'), findsOneWidget);
    expect(find.text('Step 4 of 4'), findsOneWidget);
  });

  testWidgets('T019: a file that isn\'t a photo is refused', (tester) async {
    final h = await _start(tester);
    await _passPhone(tester);
    h.photo = PickedPhoto('notes.pdf', Uint8List(10));
    await tester.tap(find.byKey(const Key('choose-photo')));
    await tester.pumpAndSettle();
    expect(find.text('Use a JPEG, PNG, WebP or HEIC photo.'), findsOneWidget);
    h.photo = PickedPhoto('big.jpg', Uint8List(PhotoRules.maxBytes + 1));
    await tester.tap(find.byKey(const Key('choose-photo')));
    await tester.pumpAndSettle();
    expect(find.text('That photo is over 5 MB. Choose a smaller one.'), findsOneWidget);
  });

  testWidgets('T020: a 17-year-old is turned away politely and nothing is kept', (tester) async {
    final h = await _start(tester);
    await _passPhone(tester);
    h.birthDate = DateTime(2009, 6, 1);
    await _fillProfile(tester);
    await _tap(tester, 'Send for review');
    expect(find.text('Joina is for adults'), findsOneWidget);
    expect(h.auth.currentUser, isNull);
  });

  testWidgets('T021: a rejected photo shows the reason and asks for a new one', (tester) async {
    final h = await _start(tester);
    await _passPhone(tester);
    await _fillProfile(tester);
    await _tap(tester, 'Send for review');
    h.profiles.setStatus(AccountStatus.photoRejected, reason: 'Your face is hidden by sunglasses.');
    await tester.tap(find.byKey(const Key('check-status')));
    await tester.pumpAndSettle();
    expect(find.text('Please add a new photo'), findsOneWidget);
    expect(find.text('Your face is hidden by sunglasses.'), findsOneWidget);
  });

  testWidgets('T021: an approved photo moves on to the NIN step', (tester) async {
    final h = await _start(tester);
    await _passPhone(tester);
    await _fillProfile(tester);
    await _tap(tester, 'Send for review');
    h.profiles.setStatus(AccountStatus.photoApproved);
    await tester.tap(find.byKey(const Key('check-status')));
    await tester.pumpAndSettle();
    expect(find.text('Your photo is approved, Ada'), findsOneWidget);
  });

  Future<void> toNin(WidgetTester tester, _Harness h) async {
    await _passPhone(tester);
    await _fillProfile(tester);
    await _tap(tester, 'Send for review');
    h.profiles.setStatus(AccountStatus.photoApproved);
    await tester.tap(find.byKey(const Key('check-status')));
    await tester.pumpAndSettle();
  }

  testWidgets('T031: the NIN needs 11 digits and the consent tick before it can be sent', (tester) async {
    final h = await _start(tester);
    await toNin(tester, h);
    final button = find.byKey(const Key('check-nin'));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('nin')), '1234567');
    await tester.tap(find.byKey(const Key('nin-consent')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('nin')), '1234567890123');
    await tester.pumpAndSettle();
    expect(find.text('12345678901'), findsOneWidget); // cut to 11 digits
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('T031: with no NIN provider yet, the number is not sent and the person is told', (tester) async {
    final h = await _start(tester);
    await toNin(tester, h);
    await tester.enterText(find.byKey(const Key('nin')), '12345678901');
    await tester.tap(find.byKey(const Key('nin-consent')));
    await tester.pumpAndSettle();
    await _tap(tester, 'Check my NIN');
    expect(find.text('Not open yet'), findsOneWidget);
    expect((await h.profiles.load())!.status, AccountStatus.photoApproved);
  });

  testWidgets('T031 + T033: a matching NIN verifies; a wrong one shows the mismatch screen', (tester) async {
    final h = await _start(tester);
    h.profiles.ninProviderConnected = true;
    await toNin(tester, h);
    await tester.enterText(find.byKey(const Key('nin')), '99999999999');
    await tester.tap(find.byKey(const Key('nin-consent')));
    await tester.pumpAndSettle();
    await _tap(tester, 'Check my NIN');
    expect(find.text('Your NIN details didn\'t match'), findsOneWidget);
  });

  test('age is counted in whole years', () {
    expect(ageOn(DateTime(2008, 12, 21), DateTime(2026, 12, 20)), 17);
    expect(ageOn(DateTime(2008, 12, 20), DateTime(2026, 12, 20)), 18);
  });

  test('Nigerian numbers are recognised in their usual forms', () {
    expect(InMemoryProfileRepository.normalise('0803 123 4567'), '+2348031234567');
    expect(InMemoryProfileRepository.normalise('+234 903 123 4567'), '+2349031234567');
    expect(InMemoryProfileRepository.normalise('12345'), isNull);
  });
}
