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
- A reset **link** (what Supabase's built-in email carries until T010) opens the website already signed in, and the website takes the person to the same "Choose a new password" page. The website is for the Joina team only (T100), so after the new password a rider sees "Joina is on your phone" there, goes back to the app and logs in with the new password.
- An ordinary log-in, or logging out, ends an unfinished reset.

## Continue with Google and Apple

On the phone apps, Log in and Create account also offer:

- **Android:** Continue with Google.
- **iPhone:** Continue with Apple, then Continue with Google. Apple's rule is that an iPhone app offering Google must offer Apple too, so Google is never shown there without Apple.
- **Website:** neither. Admins use email, password and the authenticator.

What a person sees: they tap the button, the phone shows Google's or Apple's own sheet, they pick their account, and they are in. No password and no email code, because Google or Apple has already confirmed the email. This also works today, before Joina has its own email sender (T010).

The rules behind it:

- **Confirm your name, once.** The first time, the next screen is "Confirm your name" (Step 1 of 4, in place of the email code). Google's name is often a nickname and Apple usually gives none, and the name is checked against the NIN later. The database refuses a second change, and refuses any change once the phone step is done (`confirm_my_name`).
- **One email, one account.** Google or Apple with the email of an existing Joina account opens that same account (Supabase links them, because both sides have confirmed the email). If the existing account never confirmed its email, the typed name is not trusted and "Confirm your name" is shown.
- **No password on the account** until the person sets one with "Forgot your password?".
- **Closing the sheet** just leaves the person on the page. Real failures show a message, and email still works.
- The buttons only show when the build was given the ids (below), so a build made before Google or Apple is set up has no dead buttons.
- Apple gives the person's name only on the first sign-in, and outside the signed token. The app saves it on the account so "Confirm your name" can start from it.

How it works: the phone shows the account sheet itself (`google_sign_in`, `sign_in_with_apple`), gets a token signed by Google or Apple, and sends it to Supabase (`signInWithIdToken`), which checks the signature and that the token was made for Joina. A one-off value (nonce) goes with each sign-in, so a token taken from somewhere else can't be replayed.

### Setting up Google (once)

In Google Cloud (console.cloud.google.com), in one project for Joina:

1. **Consent screen** ("Google Auth Platform" > Branding): app name Joina, support email, and under Audience choose External. While it is in "Testing", only the Google accounts listed as test users can sign in; "Publish app" opens it to everyone (name, email and profile need no Google review).
2. **A Web client** (Clients > Create client > Web application). Its client id and client secret are what Supabase checks tokens against. No redirect addresses are needed.
3. **An Android client** (Create client > Android): package name `ng.joina.joina` and the SHA-1 of the key the APK is signed with. One Android client per signing key: the test APKs are signed with the build machine's debug key, the Play Store build will have its own. Its id is not used anywhere; Google matches the app by package and key.
4. **An iOS client** (Create client > iOS): bundle id `ng.joina.joina`. Its client id goes into the iPhone build.

Then in GitHub (Settings > Environments > test):

- variable `GOOGLE_WEB_CLIENT_ID`: the Web client's id
- variable `GOOGLE_IOS_CLIENT_ID`: the iOS client's id (when the iPhone app is being built)
- secret `GOOGLE_CLIENT_SECRET`: the Web client's secret

The next deploy switches Google on in Supabase (`scripts/enable_sign_in_providers.sh`, then `supabase config push`). Don't switch it on by hand in the Supabase dashboard: the next deploy would put it back to what `supabase/config.jsonc` says.

The app is built with the same ids:

```
--dart-define=GOOGLE_WEB_CLIENT_ID=...        (Android and iPhone)
--dart-define=GOOGLE_IOS_CLIENT_ID=...        (iPhone)
```

On iPhone, Google's sheet comes back to the app through an address made from the iPhone client id. The Xcode build sets it from the same `GOOGLE_IOS_CLIENT_ID` flag (`app/ios/scripts/google_url_scheme.sh`), so the id is given in one place.

### Setting up Apple (once)

1. Apple Developer account: the app id `ng.joina.joina` with the "Sign in with Apple" capability (Xcode adds it when the app is signed with the team; the entitlement is already in `app/ios/Runner/Runner.entitlements`).
2. GitHub variable `APPLE_SIGN_IN` = `true`. The next deploy switches Apple on in Supabase. No secret is needed: the app id is all Supabase checks.
3. Build the iPhone app with `--dart-define=APPLE_SIGN_IN=true`.

## Where it lives

- `app/lib/auth/` - `AuthRepository` (the contract), `SupabaseAuthRepository` (real), `InMemoryAuthRepository` (tests and local builds without keys; every code is 123456), form checks.
- `app/lib/screens/auth/` - the screens. Plain layout until the designs are applied (T017).
- `app/lib/auth/identity_providers.dart`, `native_identity_providers.dart` - Google's and Apple's account sheets, and which of them a device offers.
- `app/lib/screens/auth/social_sign_in.dart` - the two buttons. `app/lib/screens/onboarding/name_screen.dart` - "Confirm your name".
- `app/lib/app.dart` - the router sends anyone not signed in to Log in, signed-in people away from the sign-in pages, anyone in the middle of a reset to "Choose a new password", and a Google or Apple sign-up to "Confirm your name" first.
- `supabase/migrations/20261231000001_confirm_name.sql` - `profiles.name_confirmed_at` and `confirm_my_name`.
- `app/lib/main.dart` - the sign-in flow type is `implicit`, so the links in Supabase's built-in emails work from any device. With the default, a link only worked in the app that asked for it: a reset link asked for in the phone app opened the website and did nothing.
- `supabase/config.jsonc` (auth section) and `supabase/templates/` - email confirmation on, password rules, the two code emails. The test pipeline applies these with `supabase config push`.
- The database trigger `private.handle_new_user` creates the profile with status `email_unverified`; `private.handle_user_updated` moves it to `email_verified` when the code is confirmed.

## Limits until T010

Supabase's built-in email sender, used until Joina has its own (T010, which needs the domain from T009):

- only delivers to members of the Supabase organisation, and only a few emails an hour;
- can't have its emails changed on the free plan, so both emails carry Supabase's standard link instead of a code. Tapping the confirmation link confirms the email and opens the website, which tells a rider to open the app; the person then logs in there. Tapping the reset link opens "Choose a new password" on the website. Both code screens say this.
- no "your password was changed" email yet.

When T010 is done: add the SMTP settings, uncomment the `template` and `notification` blocks in `supabase/config.jsonc`, and the pipeline switches both emails to codes and turns on the "password changed" email.

## Tests

`app/test/auth_flow_test.dart` runs sign-up, wrong and right codes, log out, log back in, unconfirmed log-in, wrong password, form checks and the three-step password reset (wrong code, refused password, cancel, reopening the app in the middle) against the in-memory version. `app/test/admin_review_test.dart` covers an admin's reset. `app/test/supabase_auth_repository_test.dart` runs the real Supabase sign-in code against a stand-in server, for the reset code, the reset link and the rules above.

`app/test/social_sign_in_test.dart` covers the Google and Apple buttons (which device shows which, a new person, the name step, a closed sheet, a failure, an existing account) and `app/test/supabase_social_sign_in_test.dart` what is sent to Supabase, both with stand-in account sheets. The name rules are in `supabase/tests/database_test.sql` (the "name:" checks). A real Google or Apple sign-in can only be checked on a phone, once the ids above exist.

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
