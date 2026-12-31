# Sign-in (T014, T015)

## What a person sees

1. **Create account:** full name, email, password (at least 8 characters, letters and numbers).
2. **Confirm email:** Supabase emails a 6-digit code. Nobody is signed in, and nothing past this screen opens, until the code is entered. A new code can be sent once a minute.
3. **Log in:** email and password, with an eye button to show or hide the password. If the email was never confirmed, a new code is sent and the person goes back to step 2.
4. **Forgot password:** three screens, one job each (see below).
5. **Log out:** on the signed-in page.

Codes are used instead of email links so the same flow works on the web, Android and iPhone without deep-link set-up.

## Forgot password

1. **Reset your password:** the email. The next screen says the same thing whether or not there is an account, so the page can't be used to find out who is on Joina.
2. **Check your email:** the 6-digit code. A new email can be asked for once a minute.
3. **Choose a new password:** shown once the code is right. Then "Password changed", and Continue takes the person into the app.

The rules behind it:

- Entering the code signs the person in, but nothing except "Choose a new password" opens until the password is saved. "Cancel and log out" is the only other way off the page. This is remembered on the device, so closing the app in the middle doesn't skip it.
- If the new password is refused (too weak, or the same as the old one) the person stays on the page with the reason.
- An admin is asked for the authenticator code between steps 2 and 3. Supabase refuses to change the password of an account with an authenticator until that code is entered.
- A reset **link** (what Supabase's built-in email carries until T010) opens the website already signed in, and the website takes the person to the same "Choose a new password" page. On a phone they then go back to the app and log in with the new password.
- An ordinary log-in, or logging out, ends an unfinished reset.

## Where it lives

- `app/lib/auth/` - `AuthRepository` (the contract), `SupabaseAuthRepository` (real), `InMemoryAuthRepository` (tests and local builds without keys; every code is 123456), form checks.
- `app/lib/screens/auth/` - the screens. Plain layout until the designs are applied (T017).
- `app/lib/app.dart` - the router sends anyone not signed in to Log in, signed-in people away from the sign-in pages, and anyone in the middle of a reset to "Choose a new password".
- `app/lib/main.dart` - the sign-in flow type is `implicit`, so the links in Supabase's built-in emails work from any device. With the default, a link only worked in the app that asked for it: a reset link asked for in the phone app opened the website and did nothing.
- `supabase/config.jsonc` (auth section) and `supabase/templates/` - email confirmation on, password rules, the two code emails. The test pipeline applies these with `supabase config push`.
- The database trigger `private.handle_new_user` creates the profile with status `email_unverified`; `private.handle_user_updated` moves it to `email_verified` when the code is confirmed.

## Limits until T010

Supabase's built-in email sender, used until Joina has its own (T010, which needs the domain from T009):

- only delivers to members of the Supabase organisation, and only a few emails an hour;
- can't have its emails changed on the free plan, so both emails carry Supabase's standard link instead of a code. Tapping the confirmation link confirms the email; the person then logs in. Tapping the reset link opens "Choose a new password" on the website. Both code screens say this.
- no "your password was changed" email yet.

When T010 is done: add the SMTP settings, uncomment the `template` and `notification` blocks in `supabase/config.jsonc`, and the pipeline switches both emails to codes and turns on the "password changed" email.

## Tests

`app/test/auth_flow_test.dart` runs sign-up, wrong and right codes, log out, log back in, unconfirmed log-in, wrong password, form checks and the three-step password reset (wrong code, refused password, cancel, reopening the app in the middle) against the in-memory version. `app/test/admin_review_test.dart` covers an admin's reset. `app/test/supabase_auth_repository_test.dart` runs the real Supabase sign-in code against a stand-in server, for the reset code, the reset link and the rules above.

# Onboarding after email (T017-T021)

| Step | Screen | What it does |
|---|---|---|
| 2 of 4 | Add your phone number | Nigerian mobile numbers only. Test mode: no text is sent and the code is 123456 (T018). Five wrong codes lock the step for 15 minutes; a new code needs a minute's wait and at most five codes an hour. One number can't verify two accounts. |
| 3 of 4 | Tell us about you | Date of birth, gender (as on the NIN record) and a photo taken or chosen. JPEG, PNG, WebP or HEIC up to 5 MB, saved to private storage (T019). |
| - | Joina is for adults | Shown after an under-18 date of birth; the account is deleted and nothing is kept (T020). |
| 4 of 4 | We're checking your profile | Waiting for the reviewer. "Check again" reloads the status. |
| - | Please add a new photo | After a rejected photo, with the reviewer's reason (T028). |
| - | Your photo is approved | Placeholder for the NIN step (T030-T036). |

The router sends each signed-in person to the one screen for their account status (`app/lib/screens/onboarding/onboarding_steps.dart`).

Phone codes: `supabase/migrations/20261220000001_phone_verification.sql`. `private.app_settings.otp_mode` is `test` until the SMS provider is switched on (T037); the code is stored only as a hash.

Look and feel: `app/lib/theme/app_theme.dart` (teal, navy, light grey, Inter), from the product owner's design ideas in the project files. Inter is bundled under the SIL Open Font License (`app/assets/fonts/OFL.txt`).

Screen previews for a visual check: `flutter test test/preview --dart-define=PREVIEW=true` writes PNGs to /tmp/joina_preview.
