# Phone apps for internal testing (D9)

Decision, 24 Dec 2026 (Chiemezie): Android and iPhone apps for internal testing by 31 Dec. The web
app stays as the team's test site. All three come from the same Flutter code in `app/`.

## Android

Every push to `main` builds a test app and puts it on the test site:

- Most phones: https://joina-test.pages.dev/android/joina-test.apk
- Older phones (32-bit): https://joina-test.pages.dev/android/joina-test-older-phones.apk

The same files are attached to each pipeline run on GitHub (artifact `joina-android-test`).

To install on a tester's phone:

1. Open the link on the phone and download the file.
2. Open the downloaded file. Android asks to allow installs from the browser the first time; allow it.
3. Open Joina.

The app talks to the Supabase test project, the same as the test site.

Signing: until the `ANDROID_TEST_KEYSTORE` and `ANDROID_TEST_KEYSTORE_PASSWORD` secrets are added
to the GitHub `test` environment, each build is signed with a throwaway key, so testers uninstall the
old build before installing a newer one. With the secrets, builds update each other. This key is for
test builds only; a Play Store upload will use a separate upload key that only Chiemezie holds.

App ID: `ng.joina.joina`. It can still change until the first Play Store upload.

## iPhone

iPhone test builds go through Apple's TestFlight, which needs an Apple Developer Program
membership (99 USD a year). Enrolling as an individual is the quick route while the company
registration is in progress; the app can move to a company account later.

After enrolment is approved:

1. Create the app record in App Store Connect with the bundle ID.
2. Build and upload from the Mac with Xcode (or from the pipeline with a signing certificate).
3. Add internal testers in TestFlight. Internal testers on the team need no Apple review.

The camera and photo-library messages iPhones show are already in `app/ios/Runner/Info.plist`.
