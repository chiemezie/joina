# NIN check (T030-T035)

The app's NIN step calls the `verify-nin` Edge Function (supabase/functions/verify-nin).
It uses the person's one check, asks Dojah for the NIN record, and the database
compares the name, date of birth and gender with the profile.

| Dojah answer | What happens |
|---|---|
| Record found, details match | Account is verified |
| Record found, a detail differs | NIN failed (name, date of birth or gender); the check is used |
| No record for the number | NIN failed (`nin_not_found`); the check is used |
| Dojah unreachable, wrong keys, empty wallet, NIMC down | The check is given back; the person can try again |

Only an HMAC of the NIN is kept (so one NIN can't verify two accounts). The NIN
itself is never stored or logged. Admins can allow another try (`admin_allow_nin_retry`).

## Secrets (Supabase > Edge Functions > Secrets)

| Name | Where it comes from |
|---|---|
| `DOJAH_APP_ID` | Dojah > Developers > Configuration, App ID |
| `DOJAH_SECRET_KEY` | Same page, private key (sandbox key on the test project) |
| `NIN_HASH_KEY` | A random value of at least 32 characters, e.g. `openssl rand -hex 32`. Never change it once real checks have run, or the one-NIN-per-account rule stops working |
| `DOJAH_BASE_URL` | Leave unset for the sandbox. On the live project set `https://api.dojah.io` |

Until the first three are set, the app shows "Not open yet" and no check is used.

## Testing in the sandbox

Dojah's sandbox answers the test NIN `70123456789` with John Doe Musa, male,
born 1982-01-01. A test account whose profile says "John Musa", male, 1 Jan 1982
is verified by it; any other profile gets a mismatch. The sandbox costs nothing.
