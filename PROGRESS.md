# Joina progress log

Newest entry first. Claude Code adds an entry at the end of each working session (see CLAUDE.md).

## 31 Dec 2026 - Website for admins only, phone apps for riders (T100)

Done:
- T100 is done on both sides, in line with the 30 Dec decision (no rider web app).
- The website is for the Joina team only. It has no sign-up, the Log in page says who it is for,
  and a rider who logs in there is told to open the app on their phone. Admins are unchanged:
  email, password, authenticator code, then the review pages.
- The phone apps have no admin pages. The admin screens are not built into them at all, and on a
  phone an admin's account behaves like any rider's: no authenticator step, the rider screens.
- Because the website has no sign-up, a new admin makes their account in the phone app first and
  is then added as an admin (docs/admin.md).
- New Android test build: version 0.1.0, build 5, on Chiemezie's phone. The website and the
  iPhone simulator build still build. App tests pass, with new tests for both sides.

Next:
- Decide: should the database stop an admin approving their own rider profile? An admin can now
  also be a rider on the phone with the same account.
- NIN in profile submission and the admin "Run NIN check" button (T031, T087).
- iPhone set-up and testing are being left until later, to be done all at once (Chiemezie's
  decision). The iPhone app keeps being built on the simulator in the meantime.

Waiting on:
- Unchanged from the entry below.

## 31 Dec 2026 - Google sign-in works on Android; Apple built, waiting on set-up

Done:
- "Continue with Google" (Android and iPhone) and "Continue with Apple" (iPhone only) on Log in
  and Create account (T014). The phone shows Google's or Apple's own account sheet: no password
  and no email code. The website keeps email, password and the authenticator.
- Google is set up for the test app: a Google Cloud project for Joina (consent screen, Web client,
  Android client), the values in GitHub, and the deploy switched Google on in the test Supabase
  project. Chiemezie signed in with Google on his Android phone with build 4: it worked.
- The first time in with Google or Apple, the person confirms their name once, before the phone
  step, because the name is checked against the NIN later. New database rule, with tests.
- A button only shows when the build has that sign-in's ids, so the iPhone buttons stay hidden
  until the iPhone set-up is done. The steps are in docs/auth.md.
- The iPhone app now builds and runs on the iPhone simulator on the Mac (T098: simulator only,
  not a real iPhone yet). There the buttons show and open Apple's and Google's own sheets.
  Not checked: a real Apple or Google sign-in on an iPhone.
- Chiemezie did a real password reset on his phone, with a real email: it worked (T014).
- New Android test build: version 0.1.0, build 4, on Chiemezie's phone. App tests and database
  tests pass.

Next:
- Chigo's Gmail goes on the Google test users list, then the build 4 APK can go to Chigo: Google
  sign-in needs no email from Joina.
- Apple and Google on iPhone: the Apple Developer account with the app id, an iOS client in
  Google Cloud, then a build on a real iPhone (T098).
- Before launch: publish the Google consent screen (it is in "Testing", so only listed Google
  accounts can sign in), and an Android client for the Play Store signing key.

Waiting on:
- Chiemezie: the Apple Developer and iPhone set-up above.
- T010 (Joina's own email sender): unchanged.
- Chigo: unchanged from 30 Dec (T091, T092, T030).

## 31 Dec 2026 - Password reset fixed

Done:
- Password reset now works, as three screens: email, the code from the email, then a new password
  (T014). Before, the reset never asked for a new password, so the password stayed the same.
- After the code, nothing else opens until a new password is saved; "Cancel and log out" is the
  only other way out, and closing the app in the middle doesn't skip it. A refused password keeps
  the person on the page with the reason. An admin enters the authenticator code before the new
  password (T026).
- Until Joina has its own email sender (T010) the reset email carries a link, not a code. The link
  now opens "Choose a new password" on the test website from any device, and a used or expired
  link says so on the log-in page.
- Every password box has a show/hide eye.
- New Android test build: version 0.1.0, build 2. App checks and tests pass, and it starts on an
  emulator. Not checked yet: a real reset with a real email (needs Chiemezie's inbox), and the new
  build on Chiemezie's phone (it was unplugged).

Next:
- Chiemezie tries a real reset on the phone and on the test website (T014).
- Google sign-in on Android, then Apple and Google sign-in on iPhone.
- iPhone build on the Mac (T098).
- Still to do from 30 Dec: NIN in profile submission and the admin "Run NIN check" button
  (T031, T087); admin-only website (T100).

Waiting on:
- T010 (Joina's own email sender, which needs the domain from T009). Until then sign-up and reset
  emails only reach members of the Supabase organisation, a few an hour, so Chigo can't receive
  them yet; and there is no "your password was changed" email.
- Chigo: unchanged from 30 Dec (T091, T092, T030).

## 31 Dec 2026 - Android test app built on Chiemezie's Mac
Done:
- Android release APK of the test app built on the Mac (version 0.1.0, build 1), pointing at the
  test Supabase project with the same settings the pipeline uses (T098). It opens to the Log in
  screen on an Android emulator, and installs and starts without crashing on Chiemezie's Android
  phone (Samsung, Android 17). Signing in was not tried, and it has not been sent to Chigo yet.
- Fix: release builds were missing Android's internet permission, so an installed app could not
  have reached Supabase. Added to the Android manifest.
- Flutter 3.50.3 (the pipeline's version) installed on the Mac, beside the older one that other
  projects use. App checks and tests pass.

Next:
- Chiemezie signs in on the phone, then sends the APK to Chigo (T098).
- iPhone build on the Mac (T098).
- Still to do from 30 Dec: NIN in profile submission and the admin "Run NIN check" button
  (T031, T087); admin-only website (T100).

Waiting on:
- The APK is signed with the Mac's debug key. Fine for testing; a proper test signing key is
  still to set up, and until then a build from another machine will not install over this one.
- Chigo: unchanged from 30 Dec (T091, T092, T030).

## 30 Dec 2026 - starting point
Done so far (on the test project):
- Sign-up, email and phone verification, profile with selfie, date of birth and gender (T014-T019).
- Admin area: sign-in with authenticator code, review queue, approve or reject, suspend and
  reinstate, audit log (T026-T029, T038, T039). Security pass (T043).
- NIN check against Dojah's sandbox (T032); end-to-end test with Dojah's sample NIN still to do.
- joina.ng bought and added to Cloudflare; nameserver change at the registrar still to do (T084).

Next:
- Build and run the Android and iPhone apps on Chiemezie's Mac; APK for Chigo (T098).
- Move the NIN into profile submission and add the admin "Run NIN check" button (T031, T087).
- Make the website admin-only (T100).

Waiting on:
- Chigo: fee amount and timing (T091), payment provider (T092), NIN provider decision (T030).
