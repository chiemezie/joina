# Joina - notes for Claude Code

Joina is an invite-only marketplace for shared airport rides in Abuja (ABV) and Lagos (LOS).
Someone posts a journey with a price per seat, others search and request to join, and once a
request is accepted both people see each other's contact details. The trip itself is arranged
off the app: there is no "start ride" step.

## Decisions that shape the work (30 Dec 2026)
- Phone apps only (Android and iPhone) for riders, using phone features (camera, location,
  opening Google Maps, WhatsApp or a call). There is no rider web app.
- Admins review sign-ups on a small admin web page (the admin screens in this same Flutter app,
  built for web).
- The admin runs each NIN check with Dojah from the review screen, then approves or declines.
- The person posting a ride pays Joina a fee. Amount and timing are still to be decided.
- MVP target: invite-only launch on Friday 22 January 2027. The plan is the
  "Joina MVP Task Tracker - reworked 30 Dec" spreadsheet (task IDs like T087).

## Where things are
- `app/` - the Flutter app (Riverpod, go_router, supabase_flutter).
- `supabase/migrations/` - database; `supabase/functions/verify-nin/` - the NIN check.
- `supabase/tests/` and `scripts/test_database.sh` - database tests.
- `docs/` - design notes (auth, admin, NIN, security, database, decisions).
- Every push to `main` runs CI: database and app tests, then migrations, the Edge Function
  and the web build are deployed to the test Supabase project and test site.

## Rules
- Never put keys, passwords or tokens in the repo. Secrets live in Supabase and GitHub settings.
- Git: this is Chiemezie's personal repo. Commit and push with his personal GitHub identity,
  never his Kindred work identity, and switch back to the work identity afterwards.
- Before pushing, run `flutter analyze` and `flutter test` in `app/`.

## Progress file (please keep this up to date)
At the end of every working session, add an entry at the top of `PROGRESS.md` and push it with
the rest of the work. Project management reads this file from GitHub to update the tracker and
the daily update to Chigo, so write it for someone who wasn't there:
- the date,
- what was done (with tracker IDs where they fit),
- what's next,
- anything blocked or waiting on someone.
Keep each entry short. Don't edit older entries except to fix a mistake.
