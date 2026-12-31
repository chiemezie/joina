-- Joina database tests. Runs inside one transaction and rolls back.
-- Covers every row of the tracker's Visibility Tests sheet (T060) plus the
-- never-cut rules: verification gating, 18+, seat limit, state rule, suspension.
-- Run: psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/database_test.sql
begin;

create function pg_temp.as_user(uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(uid::text, ''), true);
  perform set_config('request.jwt.claim.role', case when uid is null then 'anon' else 'authenticated' end, true);
  perform set_config('request.jwt.claims', '{"aal": "aal1"}', true);
end $$;

-- Signed in with the second step (authenticator code) done, as admins must be (T026).
create function pg_temp.as_user_aal2(uid uuid) returns void language plpgsql as $$
begin
  perform pg_temp.as_user(uid);
  perform set_config('request.jwt.claims', '{"aal": "aal2"}', true);
end $$;

create function pg_temp.check(ok boolean, label text) returns void language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'pass: %', label;
end $$;

-- Creates a user and walks them through the status flow to the given status.
create function pg_temp.make_user(p_name text, p_gender public.gender, p_age int, p_to public.account_status)
returns uuid language plpgsql as $$
declare
  uid uuid := gen_random_uuid();
  steps public.account_status[] := array['email_verified','phone_verified','pending_review','photo_approved','nin_submitted','verified']::public.account_status[];
  s public.account_status;
begin
  -- As Supabase records an email sign-up.
  insert into auth.users (id, email, phone, raw_user_meta_data, raw_app_meta_data)
  values (uid, lower(replace(p_name, ' ', '.')) || '@test.joina', '+2348000000000', jsonb_build_object('full_name', p_name),
          '{"provider": "email", "providers": ["email"]}');
  update public.profiles
     set date_of_birth = (current_date - make_interval(years => p_age) - interval '10 days')::date,
         gender = p_gender
   where id = uid;
  foreach s in array steps loop
    exit when (select status from public.profiles where id = uid) = p_to;
    update public.profiles set status = s where id = uid;
  end loop;
  return uid;
end $$;

create temp table t (k text primary key, v uuid);
create temp table j (k text primary key, v uuid);
create temp table r (k text primary key, v uuid);
grant all on t, j, r to authenticated;

insert into t values
  ('poster',     pg_temp.make_user('Ada Okafor', 'female', 34, 'verified')),
  ('man',        pg_temp.make_user('Tunde Bello', 'male', 30, 'verified')),
  ('woman',      pg_temp.make_user('Ngozi Eze', 'female', 30, 'verified')),
  ('woman52',    pg_temp.make_user('Halima Musa', 'female', 52, 'verified')),
  ('unverified', pg_temp.make_user('Kemi Ade', 'female', 28, 'phone_verified')),
  ('blocked',    pg_temp.make_user('Sani Garba', 'male', 40, 'verified')),
  ('poster_man', pg_temp.make_user('Emeka Obi', 'male', 45, 'verified'));

insert into public.user_blocks values ((select v from t where k = 'poster'), (select v from t where k = 'blocked'));

-- Journeys posted by the poster (as the poster, through the API rules)
select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;

with x as (insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total, who_may_join)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Gwarinpa'),
          now() + interval '2 days', 3, 'anyone') returning id)
insert into j select 'open', id from x;
with x as (insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total, who_may_join)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Kubwa'),
          now() + interval '2 days', 3, 'women_only') returning id)
insert into j select 'women', id from x;
with x as (insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total, min_age, max_age)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Life Camp'),
          now() + interval '2 days', 3, 25, 45) returning id)
insert into j select 'age', id from x;
with x as (insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Dawaki'),
          now() + interval '2 days', 1) returning id)
insert into j select 'full', id from x;
reset role;

select pg_temp.as_user((select v from t where k = 'poster_man'));
set local role authenticated;
with x as (insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total, who_may_join)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Gwarinpa'),
          now() + interval '2 days', 2, 'men_only') returning id)
insert into j select 'men', id from x;
reset role;

-- Fill the 'full' journey: the woman requests, the poster accepts.
select pg_temp.as_user((select v from t where k = 'woman'));
set local role authenticated;
insert into r values ('full_req', public.request_to_join((select v from j where k = 'full'), 1::smallint, 'Hi'));
reset role;
select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;
select public.respond_to_request((select v from r where k = 'full_req'), true);
reset role;

-- Helper: does this viewer see this journey in search, and by direct link?
create function pg_temp.sees(viewer text, journey text) returns boolean language plpgsql as $$
declare
  in_search boolean;
  by_link boolean;
begin
  perform pg_temp.as_user((select v from t where k = viewer));
  set local role authenticated;
  select exists (select 1 from public.search_journeys('to_airport', (select id from public.airports where code = 'ABV'))
                 where id = (select v from j where k = journey)) into in_search;
  select exists (select 1 from public.get_journey((select v from j where k = journey))) into by_link;
  reset role;
  if in_search <> by_link and journey <> 'full' then
    raise exception 'search and direct link disagree for % / %', viewer, journey;
  end if;
  return in_search;
end $$;

-- Visibility Tests sheet
select pg_temp.check(pg_temp.sees('unverified', 'open'), 'row 1: unverified user can browse an open trip');
select pg_temp.check(not pg_temp.sees('unverified', 'women'), 'row 2: unverified user cannot see a women-only trip');
select pg_temp.check(not pg_temp.sees('man', 'women'), 'row 3: verified man cannot see a women-only trip, in search or by link');
select pg_temp.check(pg_temp.sees('woman', 'women'), 'row 4: verified woman sees a women-only trip');
select pg_temp.check(not pg_temp.sees('woman52', 'age'), 'row 5: woman aged 52 cannot see an age 25-45 trip');
select pg_temp.check(pg_temp.sees('woman', 'age'), 'row 5 check: woman aged 30 sees the age 25-45 trip');
select pg_temp.check(pg_temp.sees('man', 'men'), 'row 6: verified man sees a men-only trip');
select pg_temp.check(not pg_temp.sees('woman', 'men'), 'row 7: verified woman cannot see a men-only trip');
select pg_temp.check(not pg_temp.sees('blocked', 'open'), 'row 8: user blocked by the poster cannot see the trip');

select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check((select count(*) from public.journeys) = 4, 'row 9: poster sees all 4 of their own journeys');
select pg_temp.check(exists (select 1 from public.get_journey((select v from j where k = 'women'))), 'row 9: poster opens own restricted trip by link');
reset role;

-- Row 10: area outside the airport's state
select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;
do $$
begin
  insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Lekki'),
          now() + interval '2 days', 2);
  raise exception 'FAILED: row 10: Abuja airport with Lekki was accepted';
exception when others then
  if sqlerrm not like '%area_not_in_airport_state%' then raise; end if;
  raise notice 'pass: row 10: Abuja airport with a Lekki area is refused';
end $$;
reset role;

-- Row 11: under-18 sign-up is blocked and nothing is kept
insert into t values ('teen', pg_temp.make_user('Young Person', 'male', 30, 'phone_verified'));
select pg_temp.as_user((select v from t where k = 'teen'));
set local role authenticated;
select pg_temp.check(public.set_birth_and_gender((current_date - interval '17 years')::date, 'male') = 'under_18', 'row 11: 17-year-old is told under_18');
reset role;
select pg_temp.check(not exists (select 1 from auth.users where id = (select v from t where k = 'teen')), 'row 11: the account is deleted');
select pg_temp.check(not exists (select 1 from public.profiles where id = (select v from t where k = 'teen')), 'row 11: no profile is kept');

-- Row 12: no seats left
select pg_temp.check(not pg_temp.sees('man', 'full'), 'row 12: trip with no seats left is hidden from search');
select pg_temp.check(pg_temp.sees('woman', 'full') or exists (
  select 1 from public.get_journey((select v from j where k = 'full'))), 'row 12 check: the accepted passenger still reaches the trip');

-- Never-cut rules -----------------------------------------------------------

-- Unverified users cannot request or post (D1)
select pg_temp.as_user((select v from t where k = 'unverified'));
set local role authenticated;
do $$
begin
  perform public.request_to_join((select v from j where k = 'open'), 1::smallint, null);
  raise exception 'FAILED: unverified user could request';
exception when others then
  if sqlerrm not like '%only_verified_users_can_request%' then raise; end if;
  raise notice 'pass: unverified user cannot request';
end $$;
do $$
begin
  insert into public.journeys (direction, airport_id, area_id, departs_at, seats_total)
  values ('to_airport', (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Jabi'),
          now() + interval '2 days', 2);
  raise exception 'FAILED: unverified user could post';
exception when others then
  if sqlerrm not like '%only_verified_users_can_post%' then raise; end if;
  raise notice 'pass: unverified user cannot post';
end $$;
-- D1: unverified viewers only see initials
select pg_temp.check((select poster_name from public.get_journey((select v from j where k = 'open'))) = 'A.O.', 'D1: unverified user sees initials only');
reset role;

-- Seat limit: 2 seats left on 'men'; two requests of 2 seats; second accept must fail
insert into t values ('man2', pg_temp.make_user('Yusuf Ali', 'male', 33, 'verified'));
select pg_temp.as_user((select v from t where k = 'man'));
set local role authenticated;
insert into r values ('men_a', public.request_to_join((select v from j where k = 'men'), 2::smallint, null));
reset role;
select pg_temp.as_user((select v from t where k = 'man2'));
set local role authenticated;
insert into r values ('men_b', public.request_to_join((select v from j where k = 'men'), 2::smallint, null));
reset role;
select pg_temp.as_user((select v from t where k = 'poster_man'));
set local role authenticated;
select public.respond_to_request((select v from r where k = 'men_a'), true);
do $$
begin
  perform public.respond_to_request((select v from r where k = 'men_b'), true);
  raise exception 'FAILED: seats overbooked';
exception when others then
  if sqlerrm not like '%not_enough_seats%' then raise; end if;
  raise notice 'pass: second accept cannot exceed the seats';
end $$;
reset role;

-- Contact only after acceptance (T069)
select pg_temp.as_user((select v from t where k = 'man2'));
set local role authenticated;
select pg_temp.check(not exists (select 1 from public.get_contact((select v from r where k = 'men_b'))), 'contact hidden before acceptance');
reset role;
select pg_temp.as_user((select v from t where k = 'man'));
set local role authenticated;
select pg_temp.check(exists (select 1 from public.get_contact((select v from r where k = 'men_a'))), 'contact shown after acceptance');
-- Cancellation releases seats (T068)
select public.cancel_request((select v from r where k = 'men_a'));
reset role;
select pg_temp.check((select seats_taken from public.journeys where id = (select v from j where k = 'men')) = 0, 'cancelling an accepted request releases the seats');

-- Status only moves in the allowed order (T021)
do $$
begin
  update public.profiles set status = 'verified' where id = (select v from t where k = 'unverified');
  raise exception 'FAILED: status jumped to verified';
exception when others then
  if sqlerrm not like '%status_move_not_allowed%' then raise; end if;
  raise notice 'pass: status cannot skip steps';
end $$;

-- Identity locked after verification (T036)
do $$
begin
  update public.profiles set gender = 'male' where id = (select v from t where k = 'woman');
  raise exception 'FAILED: gender changed after verification';
exception when others then
  if sqlerrm not like '%identity_locked%' then raise; end if;
  raise notice 'pass: gender locked after verification';
end $$;

-- Users cannot write their own status directly
select pg_temp.as_user((select v from t where k = 'unverified'));
set local role authenticated;
do $$
begin
  update public.profiles set status = 'pending_review' where id = auth.uid();
  raise exception 'FAILED: user updated own status';
exception when insufficient_privilege then
  raise notice 'pass: users cannot update their profile row directly';
end $$;
reset role;

-- Suspended users disappear and cannot sign in (T039)
insert into public.admins values ((select v from t where k = 'poster'));
select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check(public.my_admin_status() = 'needs_second_step', 'admin: password alone gives needs_second_step');
do $$
begin
  perform public.admin_review_queue();
  raise exception 'FAILED: admin tools opened without the second step';
exception when others then
  if sqlerrm not like '%admins_only%' then raise; end if;
  raise notice 'pass: admin tools need the authenticator step';
end $$;
reset role;
select pg_temp.as_user_aal2((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check(public.my_admin_status() = 'ok', 'admin: second step done gives ok');
select public.admin_suspend((select v from t where k = 'poster_man'), 'test');
reset role;
select pg_temp.check(not pg_temp.sees('man', 'men'), 'suspended poster''s trips disappear');
select pg_temp.check((select banned_until from auth.users where id = (select v from t where k = 'poster_man')) = 'infinity', 'suspended user is banned from signing in');
select pg_temp.check((select count(*) from public.audit_log where action = 'suspended') = 1, 'suspension is in the audit log');


-- Report reaches the admin area (T072)
select pg_temp.as_user((select v from t where k = 'man'));
set local role authenticated;
select public.report_user((select v from t where k = 'blocked'), 'Rude in messages');
select pg_temp.check((select count(*) from public.reports) = 0, 'a normal user cannot read reports');
reset role;
select pg_temp.as_user_aal2((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check((select count(*) from public.reports) = 1, 'report reaches the admin area');
select pg_temp.check(exists (select 1 from public.notifications where kind = 'report_received'), 'admin is notified of the report');
reset role;


-- Review queue (T027) and approve or reject with a reason (T028), admin limit (T026)
insert into t select 'reviewee', pg_temp.make_user('Ngozi Review', 'female', 27, 'phone_verified');
select pg_temp.as_user((select v from t where k = 'reviewee'));
set local role authenticated;
select pg_temp.check(public.my_admin_status() = 'not_admin', 'admin: a normal user is not_admin');
select public.submit_profile_for_review((select v from t where k = 'reviewee')::text || '/photo.jpg');
reset role;
insert into storage.objects (bucket_id, name) values ('selfies', (select v from t where k = 'reviewee')::text || '/photo.jpg');
select pg_temp.check(exists (select 1 from public.notifications n where n.kind = 'admin_new_profile'
  and n.payload ->> 'profile_id' = (select v from t where k = 'reviewee')::text), 'review: admins are told about a new profile');
select pg_temp.as_user((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check((select count(*) from storage.objects where name like (select v from t where k = 'reviewee')::text || '/%') = 0,
  'review: selfies stay hidden from an admin without the second step');
reset role;
select pg_temp.as_user_aal2((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check((select count(*) from storage.objects where name like (select v from t where k = 'reviewee')::text || '/%') = 1,
  'review: an admin with the second step can open the selfie');
select pg_temp.check(exists (select 1 from public.admin_review_queue() q where q.id = (select v from t where k = 'reviewee')
  and q.phone is not null and q.email is not null and q.submitted_for_review_at is not null), 'review: the queue shows the new profile');
do $$
begin
  perform public.admin_review_photo((select v from t where k = 'reviewee'), false, '  ');
  raise exception 'FAILED: rejected without a reason';
exception when others then
  if sqlerrm not like '%rejection_reason_required%' then raise; end if;
  raise notice 'pass: review: a rejection needs a reason';
end $$;
select public.admin_review_photo((select v from t where k = 'reviewee'), false, 'Your face is not clearly visible');
select pg_temp.check(not exists (select 1 from public.admin_review_queue() q where q.id = (select v from t where k = 'reviewee')),
  'review: a rejected profile leaves the queue');
reset role;
select pg_temp.check((select status::text || ' ' || photo_rejection_reason from public.profiles where id = (select v from t where k = 'reviewee'))
  = 'photo_rejected Your face is not clearly visible', 'review: the user sees the rejection reason');
select pg_temp.check(exists (select 1 from public.audit_log where action = 'photo_rejected' and target_user_id = (select v from t where k = 'reviewee')
  and admin_id = (select v from t where k = 'poster')), 'review: the rejection is in the audit log with who did it');
select pg_temp.as_user((select v from t where k = 'reviewee'));
set local role authenticated;
select public.submit_profile_for_review((select v from t where k = 'reviewee')::text || '/photo2.jpg');
reset role;
select pg_temp.as_user_aal2((select v from t where k = 'poster'));
set local role authenticated;
select public.admin_review_photo((select v from t where k = 'reviewee'), true);
reset role;
select pg_temp.check((select status from public.profiles where id = (select v from t where k = 'reviewee')) = 'photo_approved',
  'review: a re-uploaded photo can be approved');
insert into t select 'admin2', pg_temp.make_user('Backup Reviewer', 'male', 40, 'email_verified');
insert into t select 'admin3', pg_temp.make_user('Third Reviewer', 'male', 40, 'email_verified');
insert into public.admins values ((select v from t where k = 'admin2'));
do $$
begin
  insert into public.admins values ((select v from t where k = 'admin3'));
  raise exception 'FAILED: a third admin was added';
exception when others then
  if sqlerrm not like '%admin_limit_reached%' then raise; end if;
  raise notice 'pass: admin: only two admins (you and one backup reviewer)';
end $$;


-- Find people, suspend and reinstate (T039), audit log with names (T038)
select pg_temp.as_user_aal2((select v from t where k = 'poster'));
set local role authenticated;
select pg_temp.check(exists (select 1 from public.admin_find_users('ngozi') f where f.id = (select v from t where k = 'reviewee')),
  'admin: find a person by name');
select pg_temp.check(exists (select 1 from public.admin_find_users('ngozi.review@') f where f.id = (select v from t where k = 'reviewee')),
  'admin: find a person by email');
select pg_temp.check((select count(*) from public.admin_find_users('n')) = 0, 'admin: one letter finds nobody (too broad)');
do $$
begin
  perform public.admin_suspend((select v from t where k = 'reviewee'), ' ');
  raise exception 'FAILED: suspended without a reason';
exception when others then
  if sqlerrm not like '%suspension_reason_required%' then raise; end if;
  raise notice 'pass: admin: suspending needs a reason';
end $$;
do $$
begin
  perform public.admin_suspend((select v from t where k = 'admin2'), 'test');
  raise exception 'FAILED: an admin suspended an admin';
exception when others then
  if sqlerrm not like '%cannot_suspend_admin%' then raise; end if;
  raise notice 'pass: admin: an admin cannot be suspended';
end $$;
select public.admin_suspend((select v from t where k = 'reviewee'), 'Fake profile');
select public.admin_reinstate((select v from t where k = 'reviewee'));
select pg_temp.check((select status from public.profiles where id = (select v from t where k = 'reviewee')) = 'photo_approved',
  'admin: reinstating returns the person to where they were');
select pg_temp.check((select string_agg(action, ',' order by id) from public.admin_audit_log(3)) is not null
  and (select action from public.admin_audit_log(1)) = 'reinstated'
  and (select admin_name || ' / ' || target_name from public.admin_audit_log(1)) like '% / Ngozi Review',
  'admin: audit log shows newest first, with who did it and to whom');
reset role;
select pg_temp.as_user((select v from t where k = 'reviewee'));
set local role authenticated;
do $$
begin
  perform public.admin_audit_log();
  raise exception 'FAILED: a normal user read the audit log';
exception when others then
  if sqlerrm not like '%admins_only%' then raise; end if;
  raise notice 'pass: admin: a normal user cannot read the audit log';
end $$;
reset role;


-- Security pass (T043): selfies stay private
select pg_temp.check((select public from storage.buckets where id = 'selfies') = false, 'security: the selfie bucket is private (no public links)');
select pg_temp.as_user(null);
set local role anon;
select pg_temp.check((select count(*) from storage.objects where bucket_id = 'selfies') = 0, 'security: signed-out visitors see no selfies');
reset role;
select pg_temp.as_user((select v from t where k = 'man'));
set local role authenticated;
select pg_temp.check((select count(*) from storage.objects where bucket_id = 'selfies') = 0, 'security: a normal user sees no one else''s selfie');
reset role;

-- Permissions: the app cannot record its own NIN result, and admin tools refuse non-admins
select pg_temp.as_user((select v from t where k = 'unverified'));
set local role authenticated;
do $$
begin
  perform public.record_nin_result(auth.uid(), 'test', 'ref', 'hash', now(), 'Kemi Ade', '1998-01-01', 'female');
  raise exception 'FAILED: a user could record a NIN result';
exception when insufficient_privilege then
  raise notice 'pass: users cannot record NIN results';
end $$;
do $$
begin
  perform public.admin_suspend((select v from t where k = 'man'), 'x');
  raise exception 'FAILED: non-admin could suspend';
exception when others then
  if sqlerrm not like '%admins_only%' then raise; end if;
  raise notice 'pass: non-admins cannot use admin tools';
end $$;
do $$
begin
  perform private.notify(auth.uid(), 'x', null, null);
  raise exception 'FAILED: user could call a private helper';
exception when insufficient_privilege then
  raise notice 'pass: private helpers are closed to users';
end $$;
reset role;


-- Phone check in test mode (T018)
insert into t select 'phone_user', pg_temp.make_user('Tola Phone', 'female', 30, 'email_verified');
select pg_temp.as_user((select v from t where k = 'phone_user'));
set local role authenticated;
select pg_temp.check(public.start_phone_verification('12345') = 'invalid_phone', 'phone: a non-Nigerian number is refused');
select pg_temp.check(public.start_phone_verification('0803 123 4567') = 'sent', 'phone: a code is sent to a Nigerian number');
select pg_temp.check(public.start_phone_verification('08031234567') = 'wait_before_resend', 'phone: a new code needs a minute''s wait');
select pg_temp.check(public.verify_phone('000000') = 'wrong_code', 'phone: a wrong code is refused');
select pg_temp.check((select status from public.profiles where id = auth.uid()) = 'email_verified', 'phone: a wrong code changes nothing');
select pg_temp.check(public.verify_phone('123456') = 'ok', 'phone: the test code verifies the phone');
select pg_temp.check((select status::text || ' ' || phone from public.profiles where id = auth.uid()) = 'phone_verified +2348031234567', 'phone: status and number saved');
reset role;

insert into t select 'phone_user2', pg_temp.make_user('Bayo Phone', 'male', 30, 'email_verified');
select pg_temp.as_user((select v from t where k = 'phone_user2'));
set local role authenticated;
select pg_temp.check(public.start_phone_verification('+2348031234567') = 'phone_in_use', 'phone: one number cannot verify two accounts');
select pg_temp.check(public.start_phone_verification('09087654321') = 'sent', 'phone: second user gets a code');
select pg_temp.check(public.verify_phone('111111') = 'wrong_code' and public.verify_phone('222222') = 'wrong_code'
  and public.verify_phone('333333') = 'wrong_code' and public.verify_phone('444444') = 'wrong_code', 'phone: four wrong tries');
select pg_temp.check(public.verify_phone('555555') = 'too_many_attempts', 'phone: the fifth wrong try locks the step');
select pg_temp.check(public.verify_phone('123456') = 'locked', 'phone: even the right code waits out the lock');
reset role;

-- NIN check with the provider (T032-T034)
insert into t select 'nin_user', pg_temp.make_user('John Musa', 'male', 30, 'photo_approved');
update public.profiles set date_of_birth = '1982-01-01' where id = (select v from t where k = 'nin_user');
grant all on t to service_role;
select pg_temp.as_user((select v from t where k = 'nin_user'));
set local role authenticated;
select pg_temp.check(public.start_nin_check() = 'ok', 'nin: a photo-approved user can start the check');
do $$
begin
  perform public.end_nin_check_without_result(auth.uid(), 'provider_error', 'dojah', now());
  raise exception 'FAILED: a user could end their own NIN check';
exception when insufficient_privilege then
  raise notice 'pass: nin: users cannot end a check themselves';
end $$;
reset role;
set local role service_role;
select pg_temp.check(public.end_nin_check_without_result((select v from t where k = 'nin_user'), 'provider_error', 'dojah', now()) = 'error', 'nin: a provider error gives the check back');
reset role;
select pg_temp.check((select status::text || ' ' || nin_checks_used from public.profiles where id = (select v from t where k = 'nin_user')) = 'photo_approved 0',
  'nin: after a provider error the user is back at the NIN step with the check unused');
select pg_temp.as_user((select v from t where k = 'nin_user'));
set local role authenticated;
select pg_temp.check(public.start_nin_check() = 'ok', 'nin: the user can try again after a provider error');
reset role;
set local role service_role;
select pg_temp.check(public.record_nin_result((select v from t where k = 'nin_user'), 'dojah', null, 'hash-john', now(),
  'John Doe Musa', '1982-01-01', 'male') = 'verified', 'nin: Dojah''s sample record (extra middle name) verifies a matching profile');
reset role;
select pg_temp.check((select status from public.profiles where id = (select v from t where k = 'nin_user')) = 'verified', 'nin: the matching user is verified');

insert into t select 'nin_user2', pg_temp.make_user('Sade Ola', 'female', 30, 'photo_approved');
select pg_temp.as_user((select v from t where k = 'nin_user2'));
set local role authenticated;
select pg_temp.check(public.start_nin_check() = 'ok', 'nin: second user starts the check');
reset role;
set local role service_role;
select pg_temp.check(public.end_nin_check_without_result((select v from t where k = 'nin_user2'), 'nin_not_found', 'dojah', now()) = 'nin_not_found',
  'nin: a number Dojah has no record of is recorded');
reset role;
select pg_temp.check((select status::text || ' ' || nin_checks_used from public.profiles where id = (select v from t where k = 'nin_user2')) = 'nin_failed 1',
  'nin: a number not found uses the check');
select pg_temp.as_user((select v from t where k = 'nin_user2'));
set local role authenticated;
do $$
begin
  perform public.start_nin_check();
  raise exception 'FAILED: a second check was allowed';
exception when others then
  if sqlerrm not like '%nin_check_limit_reached%' then raise; end if;
  raise notice 'pass: nin: no second check without the team''s say-so';
end $$;
reset role;
set local role service_role;
do $$
begin
  perform public.end_nin_check_without_result((select v from t where k = 'nin_user2'), 'provider_error', 'dojah', now());
  raise exception 'FAILED: ended a check that was not running';
exception when others then
  if sqlerrm not like '%profile_not_awaiting_nin%' then raise; end if;
  raise notice 'pass: nin: only a running check can be ended';
end $$;
reset role;

insert into t select 'nin_noname', pg_temp.make_user('Nameless', 'male', 30, 'photo_approved');
update public.profiles set full_name = '', date_of_birth = '1982-01-01' where id = (select v from t where k = 'nin_noname');
select pg_temp.as_user((select v from t where k = 'nin_noname'));
set local role authenticated;
select public.start_nin_check();
reset role;
set local role service_role;
select pg_temp.check(public.record_nin_result((select v from t where k = 'nin_noname'), 'dojah', null, 'hash-noname', now(),
  'John Doe Musa', '1982-01-01', 'male') = 'name_mismatch', 'nin: a profile with no name never matches');
reset role;

-- Google and Apple sign-in: the name is confirmed once, by the person (T014)
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data) values
  ('00000000-0000-4000-8000-00000000a001', 'typed@test.joina', null, '{"full_name": "Typed Name"}', '{"provider": "email", "providers": ["email"]}'),
  ('00000000-0000-4000-8000-00000000a002', 'google@test.joina', now(), '{"full_name": "Gee Mail"}', '{"provider": "google", "providers": ["google"]}'),
  ('00000000-0000-4000-8000-00000000a003', 'apple@test.joina', now(), '{}', '{"provider": "apple", "providers": ["apple"]}');
select pg_temp.check((select name_confirmed_at is not null from public.profiles where id = '00000000-0000-4000-8000-00000000a001'),
  'name: an email sign-up typed the name, so it is confirmed');
select pg_temp.check((select name_confirmed_at is null and status = 'email_verified' and full_name = 'Gee Mail'
  from public.profiles where id = '00000000-0000-4000-8000-00000000a002'),
  'name: a Google sign-up starts past the email step, with Google''s name unconfirmed');
select pg_temp.check((select name_confirmed_at is null and status = 'email_verified' and full_name = ''
  from public.profiles where id = '00000000-0000-4000-8000-00000000a003'),
  'name: an Apple sign-up starts with no name');

select pg_temp.as_user('00000000-0000-4000-8000-00000000a003');
set local role authenticated;
select pg_temp.check(public.confirm_my_name('  Madonna ') = 'invalid_name', 'name: one word is not a full name');
select pg_temp.check(public.confirm_my_name('  Ada   Ngozi  Okafor ') = 'ok', 'name: the person confirms their name');
select pg_temp.check((select full_name = 'Ada Ngozi Okafor' and name_confirmed_at is not null from public.profiles
  where id = '00000000-0000-4000-8000-00000000a003'), 'name: saved tidied, and marked confirmed');
select pg_temp.check(public.confirm_my_name('Someone Else') = 'already_confirmed', 'name: it can be confirmed only once');
reset role;
select pg_temp.check((select full_name from public.profiles where id = '00000000-0000-4000-8000-00000000a003') = 'Ada Ngozi Okafor',
  'name: a second try changes nothing');

select pg_temp.as_user('00000000-0000-4000-8000-00000000a001');
set local role authenticated;
select pg_temp.check(public.confirm_my_name('Changed Name') = 'already_confirmed', 'name: an email sign-up cannot use it to change their name');
reset role;

-- Google is added to an email sign-up that never confirmed its email: the typed name is not trusted.
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data) values
  ('00000000-0000-4000-8000-00000000a004', 'victim@test.joina', null, '{"full_name": "Wrong Person"}', '{"provider": "email", "providers": ["email"]}');
update auth.users set email_confirmed_at = now(), raw_app_meta_data = '{"provider": "email", "providers": ["google"]}'
  where id = '00000000-0000-4000-8000-00000000a004';
select pg_temp.check((select name_confirmed_at is null and status = 'email_verified' from public.profiles
  where id = '00000000-0000-4000-8000-00000000a004'), 'name: adding Google before the phone step asks for the name again');
-- The same two changes the other way round.
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data) values
  ('00000000-0000-4000-8000-00000000a005', 'victim2@test.joina', null, '{"full_name": "Wrong Person"}', '{"provider": "email", "providers": ["email"]}');
update auth.users set raw_app_meta_data = '{"provider": "email", "providers": ["email", "google"]}' where id = '00000000-0000-4000-8000-00000000a005';
update auth.users set email_confirmed_at = now() where id = '00000000-0000-4000-8000-00000000a005';
select pg_temp.check((select name_confirmed_at is null and status = 'email_verified' from public.profiles
  where id = '00000000-0000-4000-8000-00000000a005'), 'name: the same when Supabase records the two changes in the other order');

-- Past the phone step the name is settled: adding Google changes nothing, and the name cannot be confirmed again.
insert into t select 'name_late', pg_temp.make_user('Late Linker', 'female', 30, 'phone_verified');
update auth.users set raw_app_meta_data = '{"provider": "email", "providers": ["email", "google"]}' where id = (select v from t where k = 'name_late');
select pg_temp.check((select name_confirmed_at is not null from public.profiles where id = (select v from t where k = 'name_late')),
  'name: adding Google after the phone step leaves the name alone');
update public.profiles set name_confirmed_at = null where id = (select v from t where k = 'name_late');
select pg_temp.as_user((select v from t where k = 'name_late'));
set local role authenticated;
do $$
begin
  perform public.confirm_my_name('Another Name');
  raise exception 'FAILED: a name was changed after the phone step';
exception when others then
  if sqlerrm not like '%name_locked_at_status_phone_verified%' then raise; end if;
  raise notice 'pass: name: it cannot be changed this way after the phone step';
end $$;
reset role;

select pg_temp.as_user(null);
set local role anon;
do $$
begin
  perform public.confirm_my_name('No One Here');
  raise exception 'FAILED: confirm_my_name ran for someone not signed in';
exception when others then
  if sqlerrm not like '%permission denied%' then raise; end if;
  raise notice 'pass: name: only signed-in people can confirm a name';
end $$;
reset role;

rollback;
