# Joina database (tracker T011)

Postgres on Supabase. The app never writes status, seats or identity fields
directly: it calls the functions in `supabase/migrations`, and Row Level
Security hides everything else.

## Tables

| Table | What it holds |
|---|---|
| airports | ABV (FCT) and LOS (Lagos) |
| areas | 55 FCT and 42 Lagos areas from the tracker (T012), each with its state |
| profiles | One per user: name, email, phone, date of birth, gender, photo path, account status |
| admins | Who can open the admin area (T026) |
| verification_records | One row per NIN check: provider reference, match results, a keyed hash of the NIN. Never the full NIN (T035) |
| journeys | Direction, airport, area, departure, seats, passengers, luggage, contribution, notes, who may join, age range, status (T048) |
| journey_requests | Seats asked for, message, status pending / accepted / declined / cancelled (T065) |
| notifications | In-app list; also the queue for emails (T070, T071) |
| reports | Reports about a user or a journey (T072) |
| user_blocks | Who blocked whom |
| audit_log | Every admin action (T038) |

Photos go to a private storage bucket, `selfies/<user id>/...`, 5 MB max,
JPEG, PNG, WebP or HEIC only (T019).

## Rules enforced in the database

- Account status only moves in the tracker's order (T021); suspended users go back to exactly where they were when reinstated.
- A date of birth under 18 deletes the account and keeps nothing (T020).
- Gender, date of birth and name are locked once verified; only an admin can change them, and that is logged (T036).
- One NIN check per user unless an admin allows a retry (T034); one NIN cannot verify two accounts.
- The area must be in the airport's state (T049).
- One visibility function decides who sees a journey, used by search, direct links, requests and contact details (T054, T055, every row of the Visibility Tests sheet).
- Unverified users see initials only and cannot post or request (D1).
- Accepting a request locks the journey row, so two accepts at once cannot overbook (T066); cancelling releases the seats (T068).
- Contact details show only after acceptance, and only to the two people in it (T069).
- Suspended users cannot sign in and their journeys disappear (T039).

## Tests

- `supabase/tests/database_test.sql`: 33 checks, including all 12 rows of the Visibility Tests sheet (T060). Runs in one transaction and rolls back.
- `supabase/tests/seat_race_test.sh`: two accepts at the same moment on a 2-seat trip; one wins.
- `supabase/tests/local_supabase_stub.sql` lets both run on plain Postgres. Never run it on a Supabase project.

## Open points for the product owner

- Mararaba and Masaka are in Nasarawa State, and Agbara is partly in Ogun State. They are loaded under FCT and Lagos as service regions. Confirm that is what "state" means for the T049 rule.
- "AsokoroBwari" in the area list is loaded as two areas, Asokoro and Bwari.
