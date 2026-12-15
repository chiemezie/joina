# Engineering decisions

## T003 - stack and hosting (15 Dec 2026)

- **App:** Flutter, one codebase for the users' app and the admin area. Riverpod for state, same layout as the facilitator hub app.
- **Backend:** Supabase - Postgres with Row Level Security, Auth (email and phone OTP), private Storage for photos, Edge Functions for the NIN check.
- **Pipeline:** GitHub Actions. Every push to `main` runs the database tests and the Flutter tests, applies migrations to the test Supabase project and deploys the web build to the test site. A tagged release does the same for live.
- **Web hosting:** Cloudflare Pages free plan (500 builds a month, no commercial-use limit listed). Vercel's free Hobby plan has commercial-use limits and Vercel points commercial sites to Pro, at $20 per user a month.
- **Environments:** two Supabase projects (test and live), both fit on the free plan.

### Monthly cost

| Item | Cost |
|---|---|
| Supabase test project | $0 (free plan) |
| Supabase live project | $0 on free; $25 a month on Pro for daily backups kept 7 days |
| Cloudflare Pages | $0 |
| GitHub Actions | $0 within the free minutes |
| SMS OTP (T007) and NIN checks (D2) | Per use, waiting on the provider choice |
| Google Play | $25 once |
| Apple Developer Program | $99 a year, if the iPhone app goes in the App Store |

On the free plan, T073's daily backup can be a nightly database dump from GitHub Actions to private storage, at no cost.

## D9 - web app or native apps

Web apps can send push notifications (on iPhone only after the site is added to the Home Screen) and can have in-app chat. Both are on the Post-MVP Backlog anyway. Flutter builds the web, Android and iPhone apps from the same code, so the plan is the tracker's default: mobile-first web app for the first month, Android and iPhone builds when ready.
