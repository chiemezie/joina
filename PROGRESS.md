# Joina progress log

Newest entry first. Claude Code adds an entry at the end of each working session (see CLAUDE.md).

## 31 Dec 2026 - Android test app built on Chiemezie's Mac
Done:
- Android release APK of the test app built on the Mac (version 0.1.0, build 1), pointing at the
  test Supabase project with the same settings the pipeline uses (T098). It installs and opens to
  the Log in screen on an Android emulator. Signing in was not tried, and it has not been sent to
  Chigo yet.
- Fix: release builds were missing Android's internet permission, so an installed app could not
  have reached Supabase. Added to the Android manifest.
- Flutter 3.50.3 (the pipeline's version) installed on the Mac, beside the older one that other
  projects use. App checks and tests pass.

Next:
- Run the app on Chiemezie's Android phone and sign in on it, then send the APK to Chigo (T098).
- iPhone build on the Mac (T098).
- Still to do from 30 Dec: NIN in profile submission and the admin "Run NIN check" button
  (T031, T087); admin-only website (T100).

Waiting on:
- Chiemezie: the phone was not connected to the Mac in this session, so the app has not run on a
  real phone yet.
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
