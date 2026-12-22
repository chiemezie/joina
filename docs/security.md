# Security pass on sign-in and sessions (T043)

What was checked on 22 Dec 2026, what changed, and what is left for go-live.

| Area | How Joina handles it | Status |
|---|---|---|
| Password storage | Supabase Auth stores passwords as bcrypt hashes. Joina never sees or stores a password. | In place |
| Password rules | At least 8 characters, letters and digits. | In place |
| Changing a password | Needs a recent sign-in (`secure_password_change`). | Changed in T043 |
| Sign-in attempts | 10 sign-ins or sign-ups per 5 minutes per internet address (was 30). | Changed in T043 |
| Code checks | 15 email-code checks per 5 minutes per internet address (was 30). Phone codes: 5 wrong tries, then a 15-minute lock. | Changed in T043 |
| Sessions | Access tokens last 1 hour and renew with single-use refresh tokens (rotation on). Logging out ends the session on that device. A suspended user cannot sign in again, and their current session stops working within the hour. | In place |
| Admin sign-in | Password plus an authenticator-app code; the database checks the code for every admin function and photo. | In place (T026) |
| Photos | Private bucket, no public links. A person can open only their own photo; admins (with the code) can open the photos under review. Checked by the database tests. | In place |
| Web app headers | The test site sends headers that stop it being framed by other sites, stop file-type guessing, limit the referrer, allow the camera only for Joina itself, and require HTTPS (`app/web/_headers`). | Added in T043 |
| Database access | Row Level Security on every table; the app changes status, seats and identity only through checked functions. | In place (T011) |

## Left for go-live

- **Session time limits:** forcing a sign-out after a set time, or after a period of no use, needs the Supabase Pro plan. Decide before go-live whether to upgrade.
- **Bot check on sign-up:** Cloudflare Turnstile can be added to sign-up and sign-in once the domain (T009) is set up.
- **Joina's own email sender (T010):** needed for real email codes at volume. It also lifts the built-in sender's limit of a few emails an hour.
- **Content Security Policy:** to add once the web build's script sources are fixed for the live site.
