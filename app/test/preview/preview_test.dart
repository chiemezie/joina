// Renders the onboarding screens to PNG files for a visual check.
// Runs only with: flutter test test/preview --dart-define=PREVIEW=true
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joina/admin/in_memory_admin_repository.dart';
import 'package:joina/app.dart';
import 'package:joina/auth/auth_providers.dart';
import 'package:joina/auth/in_memory_auth_repository.dart';
import 'package:joina/profile/in_memory_profile_repository.dart';
import 'package:joina/profile/profile.dart';
import 'package:joina/screens/onboarding/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

const _enabled = bool.fromEnvironment('PREVIEW');

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$w.otf'));
  }
  await inter.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(File('/opt/fl/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())));
  await icons.load();
}

Future<void> _shot(WidgetTester tester, String name, {bool whole = false}) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject(find.byType(MaterialApp)).parent!;
  RenderObject? r = whole ? boundary : tester.renderObject(find.byType(Scaffold).first);
  while (r != null && r is! RenderRepaintBoundary) {
    r = r.parent;
  }
  final rb = r as RenderRepaintBoundary? ?? boundary as RenderRepaintBoundary;
  final image = await tester.runAsync(() => rb.toImage(pixelRatio: 1));
  final bytes = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  File('/tmp/joina_preview/$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('preview', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = InMemoryAuthRepository();
    final profiles = InMemoryProfileRepository(auth, today: DateTime(2026, 12, 20));
    final png = File('/mnt/project-files/joina/designs/2-home.jpg').readAsBytesSync();
    final selfie = File('/tmp/joina_selfie.jpg').existsSync() ? File('/tmp/joina_selfie.jpg').readAsBytesSync() : png;
    await tester.pumpWidget(RepaintBoundary(
      child: ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          adminRepositoryProvider.overrideWithValue(InMemoryAdminRepository(auth, profiles, samplePhoto: selfie)),
          photoPickerProvider.overrideWithValue(({required bool camera}) async => PickedPhoto('me.jpg', Uint8List.fromList(png))),
          birthDatePickerProvider.overrideWithValue((context, current) async => DateTime(1995, 3, 12)),
        ],
        child: const JoinaApp(),
      ),
    ));
    await _shot(tester, '01-login');
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    await _shot(tester, '02-signup');
    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'joina2026');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await _shot(tester, '03-verify-email');
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await _shot(tester, '04-phone');
    await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
    await tester.tap(find.widgetWithText(FilledButton, 'Send code'));
    await _shot(tester, '05-phone-code');
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Verify phone'));
    await _shot(tester, '06-profile');
    await tester.tap(find.byKey(const Key('dob')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Female'));
    await tester.ensureVisible(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await _shot(tester, '07-profile-filled');
    await tester.tap(find.widgetWithText(FilledButton, 'Send for review'));
    await _shot(tester, '08-pending');
    profiles.setStatus(AccountStatus.photoRejected, reason: 'Your face is hidden by sunglasses. Please take a new photo without them.');
    await tester.tap(find.byKey(const Key('check-status')));
    await _shot(tester, '09-rejected');

    // Admin (T026-T028)
    await tester.ensureVisible(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Send for review'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('log-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Joina Admin');
    await tester.enterText(find.byKey(const Key('email')), 'admin@joina.test');
    await tester.enterText(find.byKey(const Key('password')), 'joina2026');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await _shot(tester, '10-admin-setup');
    await tester.enterText(find.byKey(const Key('admin-code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on and continue'));
    await _shot(tester, '11-admin-queue');
    await tester.tap(find.text('Ada Okafor'));
    await _shot(tester, '12-admin-review');
    await tester.tap(find.byKey(const Key('reject')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reason-0')));
    await _shot(tester, '13-admin-reject', whole: true);
    Navigator.of(tester.element(find.byKey(const Key('reason-0')))).pop();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1280, 900);
    await _shot(tester, '14-admin-review-desktop');
    await tester.tap(find.byKey(const Key('reject')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reason-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-reject')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    tester.view.physicalSize = const Size(390, 844);
    await tester.tap(find.byKey(const Key('tab-people')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-search')), 'a');
    await tester.tap(find.byKey(const Key('people-search-go')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-search')), 'ok');
    await tester.tap(find.byKey(const Key('people-search-go')));
    await _shot(tester, '15-admin-people');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Suspend'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('suspend-reason')), 'Fake profile');
    await _shot(tester, '16-admin-suspend', whole: true);
    await tester.tap(find.byKey(const Key('confirm-suspend')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const Key('tab-log')));
    await _shot(tester, '17-admin-log');
  }, skip: !_enabled);

  testWidgets('preview nin', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = InMemoryAuthRepository();
    final profiles = InMemoryProfileRepository(auth, today: DateTime(2026, 12, 20));
    final png = File('/mnt/project-files/joina/designs/2-home.jpg').readAsBytesSync();
    await tester.pumpWidget(RepaintBoundary(
      child: ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          photoPickerProvider.overrideWithValue(({required bool camera}) async => PickedPhoto('me.jpg', Uint8List.fromList(png))),
          birthDatePickerProvider.overrideWithValue((context, current) async => DateTime(1995, 3, 12)),
        ],
        child: const JoinaApp(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New to Joina? Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name')), 'Ada Okafor');
    await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'joina2026');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('phone')), '0803 123 4567');
    await tester.tap(find.widgetWithText(FilledButton, 'Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Verify phone'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dob')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Female'));
    await tester.ensureVisible(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('take-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Send for review'));
    await tester.pumpAndSettle();
    profiles.setStatus(AccountStatus.photoApproved);
    await tester.tap(find.byKey(const Key('check-status')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('nin')), '12345678901');
    await tester.tap(find.byKey(const Key('nin-consent')));
    await _shot(tester, '18-nin');
    await tester.tap(find.widgetWithText(FilledButton, 'Check my NIN'));
    await _shot(tester, '19-nin-not-open');
  }, skip: !_enabled);
}
