# Sign-in (T014, T015)

## What a person sees

1. **Create account:** full name, email, password (at least 8 characters, letters and numbers).
2. **Confirm email:** Supabase emails a 6-digit code. Nobody is signed in, and nothing past this screen opens, until the code is entered. A new code can be sent once a minute.
3. **Log in:** email and password. If the email was never confirmed, a new code is sent and the person goes back to step 2.
4. **Forgot password:** email, then the emailed code and a new password. The person is signed in afterwards.
5. **Log out:** on the signed-in page.

Codes are used instead of email links so the same flow works on the web, Android and iPhone without deep-link set-up.

## Where it lives

- `app/lib/auth/` - `AuthRepository` (the contract), `SupabaseAuthRepository` (real), `InMemoryAuthRepository` (tests and local builds without keys; every code is 123456), form checks.
- `app/lib/screens/auth/` - the four screens. Plain layout until the designs are applied (T017).
- `app/lib/app.dart` - the router sends anyone not signed in to Log in, and signed-in people away from the sign-in pages.
- `supabase/config.jsonc` (auth section) and `supabase/templates/` - email confirmation on, password rules, the two code emails. The test pipeline applies these with `supabase config push`.
- The database trigger `private.handle_new_user` creates the profile with status `email_unverified`; `private.handle_user_updated` moves it to `email_verified` when the code is confirmed.

## Limits until T010

Supabase's built-in email sender, used until Joina has its own (T010, which needs the domain from T009):

- only delivers to members of the Supabase organisation, and only a few emails an hour;
- can't have its emails changed on the free plan, so the confirmation email carries Supabase's standard link instead of a code. Tapping the link confirms the email; the person then logs in. The code screen also says this.
- password reset needs the code email, so it works only once T010 is done.

When T010 is done: add the SMTP settings, uncomment the `template` block in `supabase/config.jsonc`, and the pipeline switches both emails to codes.

## Tests

`app/test/auth_flow_test.dart` runs sign-up, wrong and right codes, log out, log back in, unconfirmed log-in, wrong password, form checks and password reset against the in-memory version.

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
