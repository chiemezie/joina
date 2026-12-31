# Joina

Shared airport rides for Abuja (ABV) and Lagos (LOS). Built from the Joina MVP Task Tracker.

| Folder | What it is |
|---|---|
| `app/` | Flutter app (web first, then Android and iPhone), Riverpod and go_router |
| `supabase/migrations/` | Database: tables, rules, visibility, seat locking, airports and areas |
| `supabase/tests/` | Database tests, including every row of the tracker's Visibility Tests sheet |
| `.github/workflows/` | `ci.yml`: tests on every push, test-site deploy from `main`. `release.yml`: live deploy from a `v*` tag |
| `docs/` | Decisions (stack, hosting, cost), the database design, sign-in (`auth.md`), the admin area (`admin.md`), the NIN check (`nin.md`) and the security pass (`security.md`) |

## Run locally

```bash
cd app
flutter pub get
flutter run -d chrome --dart-define=JOINA_ENV=local
```

Database tests on any Postgres 16 (Docker or local):

```bash
PGHOST=localhost PGPORT=5432 PGUSER=postgres bash scripts/test_database.sh
```

## One-time setup for automatic deployment (T004)

Create these yourself; the keys go straight into GitHub, never into chat or code.

1. Two Supabase projects on the free plan: `joina-test` and `joina-live`.
2. A Cloudflare account (Pages is free).
3. In GitHub, Settings > Environments, create `test` and `live`. In each one add:
   - Secrets: `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `CLOUDFLARE_API_TOKEN`
   - Variables: `SUPABASE_PROJECT_REF`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `CLOUDFLARE_ACCOUNT_ID`
   - For Google and Apple sign-in, when they are set up (see `docs/auth.md`): variables
     `GOOGLE_WEB_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`, `APPLE_SIGN_IN`; secret `GOOGLE_CLIENT_SECRET`

Until these are added, CI still runs the tests and skips the deploy with a notice.
