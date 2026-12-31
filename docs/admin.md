# Admin area (T026 to T029, T038, T039)

The admin area is where the reviewers look at new profiles and approve or reject the photo.
It is on the website only (T100): an admin logs in there with their normal email and password,
and the website takes them to the admin pages instead of the rider screens.

The phone apps have no admin pages. The admin screens are not built into them, and on a phone an
admin's account behaves like any rider's: no authenticator step, and the rider screens. Why:
reviewing is staff work done on a computer, the website can change without a new app build, and
what goes to the app stores should carry only what riders use. The one admin thing left on a
phone is the authenticator step during a password reset, because Supabase refuses an admin's new
password without it.

The website is for the Joina team only (T100). It has no sign-up: everyone, admins included, makes
their account in the phone app, and an admin is then added with the SQL below. The Log in page
says who the website is for. A rider who logs in there sees "Joina is on your phone" and a Log out
button, whatever their status, and no rider page opens. Forgot password still works on the
website, so an admin can reset there.

In code: `adminRoutesProvider` and `teamWebsiteProvider` in
`app/lib/screens/admin/admin_routes.dart`, used by the router in `app/lib/app.dart`.

## Who can be an admin (T026)

At most two accounts: the product owner and one backup reviewer. The database refuses a third.

On the website an admin account only sees the admin pages. On a phone the same account is a
normal rider account.

Not decided yet: nothing stops an admin approving their own rider profile from the website. If
that matters, the database can refuse it and leave it to the other reviewer.

### Making someone an admin

1. They sign up on the app as usual and confirm their email.
2. In Supabase, open the project, then **SQL Editor**, and run (with their email):

```sql
insert into public.admins (user_id)
select id from public.profiles where email = 'reviewer@example.com';
```

3. They log out and back in. The app asks them to set up the second step.

To remove an admin:

```sql
delete from public.admins
where user_id = (select id from public.profiles where email = 'reviewer@example.com');
```

## The second step

After the password, every admin enters a 6-digit code from an authenticator app on their phone
(Google Authenticator, Microsoft Authenticator, 1Password or similar). The first time, the app shows
a QR code to scan. After that, it asks for the code at every sign-in.

Why: the admin pages show people's photos, phone numbers and emails. With the second step, a stolen
password alone does not open them. The database checks this too, not just the app: admin functions
and the selfie photos refuse an admin whose sign-in has not had the code.

### If an admin loses their phone

In Supabase, **SQL Editor**:

```sql
delete from auth.mfa_factors
where user_id = (select id from public.profiles where email = 'reviewer@example.com');
```

At their next sign-in the app shows the QR code again so they can set up the new phone.

## Review queue (T027) and decisions (T028)

- The queue lists profiles waiting for a photo check, oldest first, with the photo, name, age,
  gender and time submitted. Press refresh to load new ones.
- Opening one shows the photo beside the date of birth, gender, phone and email.
- **Approve photo** moves the person to the NIN step.
- **Reject photo** asks for a reason: one of the ready-made reasons or a message of your own.
  The person sees that message on their profile screen and can upload a new photo.
- Every decision is written to the audit log with who made it and when (T038).

The ready-made reasons are placeholder wording in `app/lib/admin/admin_repository.dart`
(`rejectionReasons`) until the product owner's text from T016 arrives.

Photos are private. They are loaded with the admin's own sign-in and are never public links.

## People: suspend and reinstate (T039)

- Search by name, email or phone (at least 2 characters).
- **Suspend** needs a short reason. The person is signed out, cannot sign in, and their trips and
  requests disappear. They see an "account on hold" screen.
- **Reinstate** returns them to exactly the step they were on before.
- Admin accounts cannot be suspended, so neither reviewer can lock the other out.

## Audit log (T038)

Every photo decision, suspension and reinstatement is listed newest first, with who did it, to
whom, when and the reason. The app can only read it; nothing in the app edits or deletes entries.

## New-profile alert (T029)

Each new submission already creates an `admin_new_profile` notification for every admin in the
database, and the queue shows how many are waiting. The email alert needs Joina's own email
sender (T010), which waits on the domain (T009).
