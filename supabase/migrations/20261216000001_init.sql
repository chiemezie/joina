-- Joina MVP - initial database
-- Covers tracker tasks T011 (design), T019-T021 (profile, under-18 block,
-- status flow), T026-T028, T031-T039 (admin, NIN, locks, suspend), T047-T049
-- (airports, areas, journeys, state rule), T053-T055 (search and visibility),
-- T065-T069 (requests, seat locking, cancellation, contact reveal).
--
-- Rule of thumb: the app never writes status, seats or identity fields
-- directly. It calls the functions below, and Row Level Security hides
-- everything else.

-- ---------------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------------
create type public.account_status as enum (
  'email_unverified',  -- signed up, email not confirmed
  'email_verified',    -- email confirmed, phone not yet
  'phone_verified',    -- phone confirmed, profile not yet submitted
  'pending_review',    -- photo, date of birth and gender submitted
  'photo_rejected',    -- reviewer rejected the photo; user can re-upload
  'photo_approved',    -- can now submit NIN
  'nin_submitted',     -- NIN check running
  'nin_failed',        -- NIN did not match; retry only if admin allows
  'verified',          -- can post, request and see restricted trips
  'suspended'          -- cannot sign in or appear anywhere
);
create type public.gender as enum ('male', 'female');
create type public.state_code as enum ('FCT', 'Lagos');
create type public.journey_direction as enum ('to_airport', 'from_airport');
create type public.who_may_join as enum ('anyone', 'women_only', 'men_only');
create type public.journey_status as enum ('active', 'cancelled', 'completed');
create type public.request_status as enum ('pending', 'accepted', 'declined', 'cancelled');

-- Helpers live in a schema the API does not expose.
create schema if not exists private;
grant usage on schema private to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Reference data: airports and areas
-- ---------------------------------------------------------------------------
create table public.airports (
  id smallint generated always as identity primary key,
  code text not null unique,
  name text not null,
  city text not null,
  state public.state_code not null
);

create table public.areas (
  id integer generated always as identity primary key,
  name text not null,
  state public.state_code not null,
  is_active boolean not null default true,
  unique (state, name)
);

-- ---------------------------------------------------------------------------
-- People
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text,
  phone text,
  date_of_birth date,
  gender public.gender,
  photo_path text,
  photo_rejection_reason text,
  status public.account_status not null default 'email_unverified',
  status_before_suspension public.account_status,
  nin_checks_used smallint not null default 0,
  nin_checks_allowed smallint not null default 1,
  submitted_for_review_at timestamptz,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index profiles_status_idx on public.profiles (status);

create table public.admins (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  added_at timestamptz not null default now()
);

create table public.user_blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

-- One row per NIN check. The full NIN is never stored: only a keyed hash
-- (so one NIN cannot verify two accounts) and the match result.
create table public.verification_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  provider text not null,
  provider_reference text,
  nin_hmac text,
  consent_given_at timestamptz not null,
  name_match boolean,
  dob_match boolean,
  gender_match boolean,
  outcome text not null check (outcome in ('verified', 'failed')),
  failure_reason text,
  created_at timestamptz not null default now()
);
create unique index verification_one_nin_per_account
  on public.verification_records (nin_hmac)
  where outcome = 'verified';

create table public.audit_log (
  id bigint generated always as identity primary key,
  admin_id uuid references public.profiles (id) on delete set null,
  action text not null,
  target_user_id uuid references public.profiles (id) on delete set null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  journey_id uuid,
  request_id uuid,
  payload jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  emailed_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Journeys and requests
-- ---------------------------------------------------------------------------
create table public.journeys (
  id uuid primary key default gen_random_uuid(),
  poster_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  direction public.journey_direction not null,
  airport_id smallint not null references public.airports (id),
  area_id integer not null references public.areas (id),
  departs_at timestamptz not null,
  seats_total smallint not null check (seats_total between 1 and 7),
  seats_taken smallint not null default 0,
  passengers smallint not null default 1 check (passengers between 1 and 7),
  luggage text,
  contribution_naira integer check (contribution_naira is null or contribution_naira >= 0),
  notes text check (notes is null or length(notes) <= 500),
  who_may_join public.who_may_join not null default 'anyone',
  min_age smallint not null default 18 check (min_age >= 18),
  max_age smallint check (max_age is null or max_age >= 18),
  status public.journey_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (seats_taken >= 0 and seats_taken <= seats_total),
  check (max_age is null or max_age >= min_age)
);
create index journeys_search_idx on public.journeys (airport_id, direction, departs_at) where status = 'active';

create table public.journey_requests (
  id uuid primary key default gen_random_uuid(),
  journey_id uuid not null references public.journeys (id) on delete cascade,
  requester_id uuid not null references public.profiles (id) on delete cascade,
  seats smallint not null check (seats between 1 and 7),
  message text check (message is null or length(message) <= 500),
  status public.request_status not null default 'pending',
  created_at timestamptz not null default now(),
  decided_at timestamptz
);
create unique index one_open_request_per_journey
  on public.journey_requests (journey_id, requester_id)
  where status in ('pending', 'accepted');

-- Reports from users about other users or journeys (T072).
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  reported_user_id uuid not null references public.profiles (id) on delete cascade,
  journey_id uuid references public.journeys (id) on delete set null,
  reason text not null check (length(reason) between 1 and 1000),
  status text not null default 'open' check (status in ('open', 'closed')),
  closed_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create index reports_open_idx on public.reports (created_at) where status = 'open';

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------
create function private.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_touch before update on public.profiles
  for each row execute function private.touch_updated_at();
create trigger journeys_touch before update on public.journeys
  for each row execute function private.touch_updated_at();

create function private.is_admin(uid uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins a where a.user_id = uid)
$$;

create function private.age_on(dob date, on_day date default current_date) returns integer
language sql immutable as $$
  select extract(year from age(on_day, dob))::integer
$$;

create function private.is_blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.user_blocks ub
    where (ub.blocker_id = a and ub.blocked_id = b)
       or (ub.blocker_id = b and ub.blocked_id = a)
  )
$$;

create function private.notify(p_user uuid, p_kind text, p_journey uuid, p_request uuid, p_payload jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, kind, journey_id, request_id, payload)
  values (p_user, p_kind, p_journey, p_request, coalesce(p_payload, '{}'::jsonb))
$$;

create function private.audit(p_action text, p_target uuid, p_details jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_log (admin_id, action, target_user_id, details)
  values (auth.uid(), p_action, p_target, coalesce(p_details, '{}'::jsonb))
$$;

-- ---------------------------------------------------------------------------
-- Account status: allowed moves only (T021)
-- ---------------------------------------------------------------------------
create function private.status_move_allowed(old_s public.account_status, new_s public.account_status)
returns boolean language sql immutable as $$
  select old_s = new_s
      or new_s = 'suspended'
      or (old_s, new_s) in (
        ('email_unverified', 'email_verified'),
        ('email_verified', 'phone_verified'),
        ('phone_verified', 'pending_review'),
        ('pending_review', 'photo_approved'),
        ('pending_review', 'photo_rejected'),
        ('photo_rejected', 'pending_review'),
        ('photo_approved', 'nin_submitted'),
        ('nin_submitted', 'verified'),
        ('nin_submitted', 'nin_failed'),
        ('nin_failed', 'nin_submitted')
      )
$$;

create function private.check_status_move() returns trigger
language plpgsql as $$
begin
  if old.status = 'suspended' and new.status <> 'suspended' then
    -- Reinstating goes back to exactly where the user was.
    if new.status is distinct from old.status_before_suspension then
      raise exception 'status_move_not_allowed: % -> %', old.status, new.status;
    end if;
  elsif not private.status_move_allowed(old.status, new.status) then
    raise exception 'status_move_not_allowed: % -> %', old.status, new.status;
  end if;
  -- Identity is fixed once verified (T036). Only admin_set_identity may change it,
  -- and it sets joina.identity_edit for its own transaction.
  if old.status = 'verified'
     and (new.date_of_birth is distinct from old.date_of_birth
          or new.gender is distinct from old.gender
          or new.full_name is distinct from old.full_name)
     and coalesce(current_setting('joina.identity_edit', true), '') <> 'on' then
    raise exception 'identity_locked';
  end if;
  return new;
end $$;
create trigger profiles_status_guard before update on public.profiles
  for each row execute function private.check_status_move();

-- ---------------------------------------------------------------------------
-- Keep profiles in step with Supabase Auth (T014, T015, T018)
-- ---------------------------------------------------------------------------
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, email, phone, status)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.email,
    new.phone,
    case when new.email_confirmed_at is not null then 'email_verified'::public.account_status
         else 'email_unverified'::public.account_status end
  );
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

create function private.handle_user_confirmations() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.email_confirmed_at is not null and old.email_confirmed_at is null then
    update public.profiles set status = 'email_verified', email = new.email
    where id = new.id and status = 'email_unverified';
  end if;
  if new.phone_confirmed_at is not null
     and (old.phone_confirmed_at is null or new.phone is distinct from old.phone) then
    update public.profiles set phone = new.phone where id = new.id;
    update public.profiles set status = 'phone_verified'
    where id = new.id and status = 'email_verified';
  end if;
  return new;
end $$;
create trigger on_auth_user_updated after update on auth.users
  for each row execute function private.handle_user_confirmations();

-- ---------------------------------------------------------------------------
-- Journeys: state rule and posting checks (T049, D1)
-- ---------------------------------------------------------------------------
create function private.check_journey() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  a_state public.state_code;
  ap_state public.state_code;
begin
  select state into a_state from public.areas where id = new.area_id;
  select state into ap_state from public.airports where id = new.airport_id;
  if a_state is distinct from ap_state then
    raise exception 'area_not_in_airport_state';
  end if;
  if tg_op = 'INSERT' then
    if new.departs_at <= now() then
      raise exception 'departure_must_be_in_future';
    end if;
    if not exists (select 1 from public.profiles p where p.id = new.poster_id and p.status = 'verified') then
      raise exception 'only_verified_users_can_post';
    end if;
  end if;
  return new;
end $$;
create trigger journeys_check before insert or update of area_id, airport_id on public.journeys
  for each row execute function private.check_journey();

-- ---------------------------------------------------------------------------
-- Visibility (T054, T055 and the Visibility Tests sheet)
-- One function decides whether a viewer may see a journey. Search, direct
-- links, requests and notifications all go through it.
-- ---------------------------------------------------------------------------
create function private.can_view_journey(p_journey uuid, p_viewer uuid default auth.uid())
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  j public.journeys;
  poster public.profiles;
  viewer public.profiles;
  restricted boolean;
  viewer_age integer;
begin
  if p_viewer is null then
    return false;  -- must be signed in to browse
  end if;
  select * into j from public.journeys where id = p_journey;
  if not found then
    return false;
  end if;
  if j.poster_id = p_viewer then
    return true;   -- row 9: poster always sees their own journeys
  end if;
  select * into viewer from public.profiles where id = p_viewer;
  if not found or viewer.status = 'suspended' then
    return false;
  end if;
  select * into poster from public.profiles where id = j.poster_id;
  if poster.status = 'suspended' then
    return false;
  end if;
  if private.is_blocked_between(j.poster_id, p_viewer) then
    return false;  -- row 8
  end if;
  -- Someone already in the journey keeps seeing it, even when it is full.
  if exists (select 1 from public.journey_requests r
             where r.journey_id = j.id and r.requester_id = p_viewer
               and r.status in ('pending', 'accepted')) then
    return true;
  end if;
  if j.status <> 'active' or j.departs_at <= now() then
    return false;
  end if;
  if j.seats_taken >= j.seats_total then
    return false;  -- row 12
  end if;
  restricted := j.who_may_join <> 'anyone' or j.min_age > 18 or j.max_age is not null;
  if viewer.status <> 'verified' then
    return not restricted;  -- rows 1 and 2
  end if;
  if j.who_may_join = 'women_only' and viewer.gender is distinct from 'female' then
    return false;  -- rows 3 and 7
  end if;
  if j.who_may_join = 'men_only' and viewer.gender is distinct from 'male' then
    return false;
  end if;
  viewer_age := private.age_on(viewer.date_of_birth, (j.departs_at at time zone 'Africa/Lagos')::date);
  if viewer_age is null or viewer_age < j.min_age or (j.max_age is not null and viewer_age > j.max_age) then
    return false;  -- row 5
  end if;
  return true;
end $$;

create function private.display_name(p_person uuid, p_viewer uuid default auth.uid())
returns text language sql stable security definer set search_path = '' as $$
  -- D1: users who are not yet verified only see initials.
  select case
    when (select status from public.profiles where id = p_viewer) = 'verified'
      then split_part(p.full_name, ' ', 1)
    else (
      select string_agg(left(w, 1) || '.', '')
      from unnest(string_to_array(trim(p.full_name), ' ')) as w
      where w <> ''
    )
  end
  from public.profiles p where p.id = p_person
$$;

-- ---------------------------------------------------------------------------
-- Profile steps (T019, T020)
-- ---------------------------------------------------------------------------

-- Step 1 of the profile form. An under-18 date of birth deletes the whole
-- account, so nothing about the person is kept.
create function public.set_birth_and_gender(p_date_of_birth date, p_gender public.gender)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'not_signed_in';
  end if;
  if p_date_of_birth is null or p_gender is null then
    raise exception 'date_of_birth_and_gender_required';
  end if;
  if private.age_on(p_date_of_birth) < 18 then
    delete from auth.users where id = me.id;
    return 'under_18';
  end if;
  if me.status not in ('phone_verified', 'photo_rejected') then
    raise exception 'profile_locked_at_status_%', me.status;
  end if;
  update public.profiles set date_of_birth = p_date_of_birth, gender = p_gender where id = me.id;
  return 'ok';
end $$;

-- Step 2: the photo has been uploaded to selfies/<user id>/...; send it for review.
create function public.submit_profile_for_review(p_photo_path text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'not_signed_in';
  end if;
  if me.status not in ('phone_verified', 'photo_rejected') then
    raise exception 'cannot_submit_at_status_%', me.status;
  end if;
  if me.date_of_birth is null or me.gender is null then
    raise exception 'date_of_birth_and_gender_required';
  end if;
  if p_photo_path is null or split_part(p_photo_path, '/', 1) <> me.id::text then
    raise exception 'photo_must_be_in_own_folder';
  end if;
  update public.profiles
     set photo_path = p_photo_path,
         photo_rejection_reason = null,
         status = 'pending_review',
         submitted_for_review_at = now()
   where id = me.id;
  -- T029: alert every admin. Email is sent from these rows by the notify function.
  insert into public.notifications (user_id, kind, payload)
  select a.user_id, 'admin_new_profile', jsonb_build_object('profile_id', me.id)
  from public.admins a;
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------
-- Admin (T026-T028, T034, T036, T038, T039)
-- ---------------------------------------------------------------------------
create function public.admin_review_queue()
returns table (
  id uuid, full_name text, email text, phone text, date_of_birth date,
  gender public.gender, photo_path text, submitted_for_review_at timestamptz
) language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  return query
    select p.id, p.full_name, p.email, p.phone, p.date_of_birth, p.gender,
           p.photo_path, p.submitted_for_review_at
    from public.profiles p
    where p.status = 'pending_review'
    order by p.submitted_for_review_at;
end $$;

create function public.admin_review_photo(p_user uuid, p_approve boolean, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  if not p_approve and coalesce(trim(p_reason), '') = '' then
    raise exception 'rejection_reason_required';
  end if;
  update public.profiles
     set status = case when p_approve then 'photo_approved'::public.account_status
                       else 'photo_rejected'::public.account_status end,
         photo_rejection_reason = case when p_approve then null else p_reason end
   where id = p_user and status = 'pending_review';
  if not found then
    raise exception 'profile_not_pending_review';
  end if;
  perform private.audit(case when p_approve then 'photo_approved' else 'photo_rejected' end,
                        p_user, jsonb_build_object('reason', p_reason));
  perform private.notify(p_user, case when p_approve then 'photo_approved' else 'photo_rejected' end,
                         null, null, jsonb_build_object('reason', p_reason));
end $$;

create function public.admin_allow_nin_retry(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  update public.profiles set nin_checks_allowed = nin_checks_used + 1
   where id = p_user and status = 'nin_failed';
  if not found then
    raise exception 'profile_not_nin_failed';
  end if;
  perform private.audit('nin_retry_allowed', p_user);
end $$;

create function public.admin_suspend(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  update public.profiles
     set status_before_suspension = status, status = 'suspended'
   where id = p_user and status <> 'suspended';
  if not found then
    raise exception 'not_found_or_already_suspended';
  end if;
  update auth.users set banned_until = 'infinity' where id = p_user;  -- blocks sign-in
  perform private.audit('suspended', p_user, jsonb_build_object('reason', p_reason));
  perform private.notify(p_user, 'suspended', null, null, jsonb_build_object('reason', p_reason));
end $$;

create function public.admin_reinstate(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  update public.profiles
     set status = status_before_suspension, status_before_suspension = null
   where id = p_user and status = 'suspended';
  if not found then
    raise exception 'not_suspended';
  end if;
  update auth.users set banned_until = null where id = p_user;
  perform private.audit('reinstated', p_user);
end $$;

create function public.admin_set_identity(p_user uuid, p_full_name text, p_date_of_birth date, p_gender public.gender, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  perform set_config('joina.identity_edit', 'on', true);
  update public.profiles
     set full_name = coalesce(p_full_name, full_name),
         date_of_birth = coalesce(p_date_of_birth, date_of_birth),
         gender = coalesce(p_gender, gender)
   where id = p_user;
  perform set_config('joina.identity_edit', 'off', true);
  perform private.audit('identity_changed', p_user,
    jsonb_build_object('reason', p_reason, 'full_name', p_full_name, 'date_of_birth', p_date_of_birth, 'gender', p_gender));
end $$;

-- ---------------------------------------------------------------------------
-- NIN (T031-T035). The verify-nin Edge Function calls start_nin_check as the
-- user, calls the provider, then record_nin_result with the service key.
-- ---------------------------------------------------------------------------
create function public.start_nin_check()
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'not_signed_in';
  end if;
  if me.status not in ('photo_approved', 'nin_failed') then
    raise exception 'nin_not_available_at_status_%', me.status;
  end if;
  if me.nin_checks_used >= me.nin_checks_allowed then
    raise exception 'nin_check_limit_reached';  -- T034: one paid check unless admin allows more
  end if;
  update public.profiles
     set status = 'nin_submitted', nin_checks_used = nin_checks_used + 1
   where id = me.id;
  return 'ok';
end $$;

create function public.record_nin_result(
  p_user uuid, p_provider text, p_provider_reference text, p_nin_hmac text,
  p_consent_given_at timestamptz, p_nin_full_name text, p_nin_date_of_birth date,
  p_nin_gender public.gender
) returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
  name_ok boolean;
  dob_ok boolean;
  gender_ok boolean;
  reason text;
begin
  select * into me from public.profiles where id = p_user for update;
  if not found or me.status <> 'nin_submitted' then
    raise exception 'profile_not_awaiting_nin';
  end if;
  -- Names match when every word on the profile appears in the NIN name,
  -- ignoring case and order (NIN records often add a middle name).
  name_ok := p_nin_full_name is not null and not exists (
    select 1 from unnest(string_to_array(lower(trim(me.full_name)), ' ')) w
    where w <> '' and not (w = any (string_to_array(lower(trim(p_nin_full_name)), ' ')))
  );
  dob_ok := p_nin_date_of_birth = me.date_of_birth;
  gender_ok := p_nin_gender = me.gender;
  if p_nin_hmac is not null and exists (
       select 1 from public.verification_records v
       where v.nin_hmac = p_nin_hmac and v.outcome = 'verified' and v.user_id <> p_user) then
    reason := 'nin_already_used';
  elsif not name_ok then reason := 'name_mismatch';
  elsif not dob_ok then reason := 'date_of_birth_mismatch';
  elsif not gender_ok then reason := 'gender_mismatch';
  end if;
  insert into public.verification_records
    (user_id, provider, provider_reference, nin_hmac, consent_given_at,
     name_match, dob_match, gender_match, outcome, failure_reason)
  values
    (p_user, p_provider, p_provider_reference, case when reason is null then p_nin_hmac end,
     p_consent_given_at, name_ok, dob_ok, gender_ok,
     case when reason is null then 'verified' else 'failed' end, reason);
  update public.profiles
     set status = case when reason is null then 'verified'::public.account_status
                       else 'nin_failed'::public.account_status end,
         verified_at = case when reason is null then now() end
   where id = p_user;
  perform private.notify(p_user, case when reason is null then 'verified' else 'nin_failed' end,
                         null, null, jsonb_build_object('reason', reason));
  return coalesce(reason, 'verified');
end $$;

-- ---------------------------------------------------------------------------
-- Search and journey detail (T053-T055)
-- ---------------------------------------------------------------------------
create function public.search_journeys(
  p_direction public.journey_direction,
  p_airport_id smallint,
  p_area_ids integer[] default null,     -- null or empty = all areas
  p_date date default null,              -- Lagos date
  p_time_from time default null,
  p_time_to time default null,
  p_seats smallint default 1
) returns table (
  id uuid, direction public.journey_direction, airport_id smallint, area_id integer,
  area_name text, departs_at timestamptz, seats_left smallint, passengers smallint,
  luggage text, contribution_naira integer, notes text, who_may_join public.who_may_join,
  min_age smallint, max_age smallint, poster_name text, is_mine boolean
) language sql stable security definer set search_path = '' as $$
  select j.id, j.direction, j.airport_id, j.area_id, a.name, j.departs_at,
         (j.seats_total - j.seats_taken)::smallint, j.passengers, j.luggage,
         j.contribution_naira, j.notes, j.who_may_join, j.min_age, j.max_age,
         private.display_name(j.poster_id), j.poster_id = auth.uid()
  from public.journeys j
  join public.areas a on a.id = j.area_id
  where j.status = 'active'
    and j.direction = p_direction
    and j.airport_id = p_airport_id
    and (p_area_ids is null or cardinality(p_area_ids) = 0 or j.area_id = any (p_area_ids))
    and (p_date is null or (j.departs_at at time zone 'Africa/Lagos')::date = p_date)
    and (p_time_from is null or (j.departs_at at time zone 'Africa/Lagos')::time >= p_time_from)
    and (p_time_to is null or (j.departs_at at time zone 'Africa/Lagos')::time <= p_time_to)
    and j.seats_total - j.seats_taken >= coalesce(p_seats, 1)
    and j.poster_id <> auth.uid()
    and private.can_view_journey(j.id)
  order by j.departs_at
  limit 100
$$;

-- Direct link. Returns no row when the viewer may not see it ('not found').
create function public.get_journey(p_journey uuid)
returns table (
  id uuid, direction public.journey_direction, airport_id smallint, area_id integer,
  area_name text, departs_at timestamptz, seats_left smallint, passengers smallint,
  luggage text, contribution_naira integer, notes text, who_may_join public.who_may_join,
  min_age smallint, max_age smallint, status public.journey_status, poster_name text, is_mine boolean
) language sql stable security definer set search_path = '' as $$
  select j.id, j.direction, j.airport_id, j.area_id, a.name, j.departs_at,
         (j.seats_total - j.seats_taken)::smallint, j.passengers, j.luggage,
         j.contribution_naira, j.notes, j.who_may_join, j.min_age, j.max_age,
         j.status, private.display_name(j.poster_id), j.poster_id = auth.uid()
  from public.journeys j
  join public.areas a on a.id = j.area_id
  where j.id = p_journey and private.can_view_journey(j.id)
$$;

-- ---------------------------------------------------------------------------
-- Requests, seats, cancellation, contact (T065-T069)
-- ---------------------------------------------------------------------------
create function public.request_to_join(p_journey uuid, p_seats smallint, p_message text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  j public.journeys;
  req_id uuid;
begin
  if (select status from public.profiles where id = auth.uid()) is distinct from 'verified' then
    raise exception 'only_verified_users_can_request';
  end if;
  if not private.can_view_journey(p_journey) then
    raise exception 'journey_not_found';
  end if;
  select * into j from public.journeys where id = p_journey;
  if j.poster_id = auth.uid() then
    raise exception 'cannot_request_own_journey';
  end if;
  if j.status <> 'active' or p_seats < 1 or j.seats_total - j.seats_taken < p_seats then
    raise exception 'not_enough_seats';
  end if;
  insert into public.journey_requests (journey_id, requester_id, seats, message)
  values (p_journey, auth.uid(), p_seats, p_message)
  returning id into req_id;
  perform private.notify(j.poster_id, 'request_received', p_journey, req_id);
  return req_id;
end $$;

create function public.respond_to_request(p_request uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.journey_requests;
  j public.journeys;
begin
  select * into r from public.journey_requests where id = p_request;
  if not found then
    raise exception 'request_not_found';
  end if;
  -- Lock the journey row so two accepts at the same moment queue up (T066).
  select * into j from public.journeys where id = r.journey_id for update;
  if j.poster_id is distinct from auth.uid() then
    raise exception 'only_the_poster_can_respond';
  end if;
  select * into r from public.journey_requests where id = p_request for update;
  if r.status <> 'pending' then
    raise exception 'request_not_pending';
  end if;
  if p_accept then
    if j.status <> 'active' or j.seats_taken + r.seats > j.seats_total then
      raise exception 'not_enough_seats';
    end if;
    update public.journeys set seats_taken = seats_taken + r.seats where id = j.id;
  end if;
  update public.journey_requests
     set status = case when p_accept then 'accepted'::public.request_status
                       else 'declined'::public.request_status end,
         decided_at = now()
   where id = r.id;
  perform private.notify(r.requester_id, case when p_accept then 'request_accepted' else 'request_declined' end,
                         j.id, r.id);
end $$;

create function public.cancel_request(p_request uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.journey_requests;
  j public.journeys;
begin
  select * into r from public.journey_requests where id = p_request;
  if not found or r.requester_id is distinct from auth.uid() then
    raise exception 'request_not_found';
  end if;
  select * into j from public.journeys where id = r.journey_id for update;
  select * into r from public.journey_requests where id = p_request for update;
  if r.status not in ('pending', 'accepted') then
    raise exception 'request_not_open';
  end if;
  if r.status = 'accepted' then
    update public.journeys set seats_taken = seats_taken - r.seats where id = j.id;  -- T068
  end if;
  update public.journey_requests set status = 'cancelled', decided_at = now() where id = r.id;
  perform private.notify(j.poster_id, 'request_cancelled', j.id, r.id);
end $$;

create function public.cancel_journey(p_journey uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  j public.journeys;
  r record;
begin
  select * into j from public.journeys where id = p_journey for update;
  if not found or j.poster_id is distinct from auth.uid() then
    raise exception 'journey_not_found';
  end if;
  if j.status <> 'active' then
    raise exception 'journey_not_active';
  end if;
  update public.journeys set status = 'cancelled', seats_taken = 0 where id = j.id;
  for r in
    update public.journey_requests set status = 'cancelled', decided_at = now()
     where journey_id = j.id and status in ('pending', 'accepted')
    returning id, requester_id
  loop
    perform private.notify(r.requester_id, 'journey_cancelled', j.id, r.id);
  end loop;
end $$;

-- Contact is shown only once a request is accepted, and only to the two people in it (T069, D7).
create function public.get_contact(p_request uuid)
returns table (full_name text, phone text) language plpgsql stable security definer set search_path = '' as $$
declare
  r public.journey_requests;
  j public.journeys;
  other uuid;
begin
  select * into r from public.journey_requests where id = p_request;
  if not found or r.status <> 'accepted' then
    return;
  end if;
  select * into j from public.journeys where id = r.journey_id;
  if auth.uid() = j.poster_id then
    other := r.requester_id;
  elsif auth.uid() = r.requester_id then
    other := j.poster_id;
  else
    return;
  end if;
  return query select p.full_name, p.phone from public.profiles p where p.id = other;
end $$;

create function public.block_user(p_user uuid)
returns void language sql security definer set search_path = '' as $$
  insert into public.user_blocks (blocker_id, blocked_id)
  values (auth.uid(), p_user) on conflict do nothing
$$;

-- Report someone (T072). Reaches every admin as a notification.
create function public.report_user(p_user uuid, p_reason text, p_journey uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  rep_id uuid;
  a record;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if p_user = auth.uid() then
    raise exception 'cannot_report_yourself';
  end if;
  insert into public.reports (reporter_id, reported_user_id, journey_id, reason)
  values (auth.uid(), p_user, p_journey, trim(p_reason))
  returning id into rep_id;
  for a in select user_id from public.admins loop
    perform private.notify(a.user_id, 'report_received', p_journey, null, jsonb_build_object('report_id', rep_id));
  end loop;
  return rep_id;
end $$;

create function public.admin_close_report(p_report uuid, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  update public.reports set status = 'closed', closed_by = auth.uid(), closed_at = now()
   where id = p_report and status = 'open';
  if not found then
    raise exception 'report_not_open';
  end if;
  perform private.audit('report_closed', (select reported_user_id from public.reports where id = p_report),
                        jsonb_build_object('report_id', p_report, 'note', p_note));
end $$;

create function public.mark_notifications_read(p_ids uuid[] default null)
returns void language sql security definer set search_path = '' as $$
  update public.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null
    and (p_ids is null or id = any (p_ids))
$$;

-- ---------------------------------------------------------------------------
-- Row Level Security. Tables are read-only to the app except where a policy
-- says otherwise; all changes go through the functions above.
-- ---------------------------------------------------------------------------
alter table public.airports enable row level security;
alter table public.areas enable row level security;
alter table public.profiles enable row level security;
alter table public.admins enable row level security;
alter table public.user_blocks enable row level security;
alter table public.verification_records enable row level security;
alter table public.audit_log enable row level security;
alter table public.notifications enable row level security;
alter table public.journeys enable row level security;
alter table public.journey_requests enable row level security;
alter table public.reports enable row level security;

revoke all on all tables in schema public from anon, authenticated;
-- Supabase grants new functions to anon and authenticated by default, so take
-- everything back and grant only the list below.
revoke all on all functions in schema public from public, anon, authenticated;
revoke all on all functions in schema private from public, anon, authenticated;

grant select on public.airports, public.areas to anon, authenticated;
create policy "reference data is public" on public.airports for select using (true);
create policy "reference data is public " on public.areas for select using (is_active);

grant select on public.profiles to authenticated;
create policy "see own profile" on public.profiles for select to authenticated
  using (id = auth.uid() or private.is_admin());

grant select on public.admins to authenticated;
create policy "admins see admins" on public.admins for select to authenticated
  using (private.is_admin());

grant select, delete on public.user_blocks to authenticated;
create policy "see own blocks" on public.user_blocks for select to authenticated
  using (blocker_id = auth.uid());
create policy "remove own blocks" on public.user_blocks for delete to authenticated
  using (blocker_id = auth.uid());

grant select on public.verification_records to authenticated;
create policy "admins see verification records" on public.verification_records for select to authenticated
  using (private.is_admin());

grant select on public.audit_log to authenticated;
create policy "admins see audit log" on public.audit_log for select to authenticated
  using (private.is_admin());

grant select on public.notifications to authenticated;
create policy "see own notifications" on public.notifications for select to authenticated
  using (user_id = auth.uid());

grant select on public.journeys to authenticated;
grant insert (direction, airport_id, area_id, departs_at, seats_total, passengers, luggage,
              contribution_naira, notes, who_may_join, min_age, max_age)
  on public.journeys to authenticated;
create policy "see journeys allowed by the visibility rules" on public.journeys for select to authenticated
  -- poster_id check first so a new row can be returned to its poster in the same statement
  using (poster_id = auth.uid() or private.can_view_journey(id));
create policy "verified users post their own journeys" on public.journeys for insert to authenticated
  with check (poster_id = auth.uid());

grant select on public.journey_requests to authenticated;
create policy "see requests you made or received" on public.journey_requests for select to authenticated
  using (
    requester_id = auth.uid()
    or exists (select 1 from public.journeys j where j.id = journey_id and j.poster_id = auth.uid())
  );

grant select on public.reports to authenticated;
create policy "admins see reports" on public.reports for select to authenticated
  using (private.is_admin());

-- Functions the app may call.
grant execute on function
  public.set_birth_and_gender(date, public.gender),
  public.submit_profile_for_review(text),
  public.admin_review_queue(),
  public.admin_review_photo(uuid, boolean, text),
  public.admin_allow_nin_retry(uuid),
  public.admin_suspend(uuid, text),
  public.admin_reinstate(uuid),
  public.admin_set_identity(uuid, text, date, public.gender, text),
  public.start_nin_check(),
  public.search_journeys(public.journey_direction, smallint, integer[], date, time, time, smallint),
  public.get_journey(uuid),
  public.request_to_join(uuid, smallint, text),
  public.respond_to_request(uuid, boolean),
  public.cancel_request(uuid),
  public.cancel_journey(uuid),
  public.get_contact(uuid),
  public.block_user(uuid),
  public.mark_notifications_read(uuid[]),
  public.report_user(uuid, text, uuid),
  public.admin_close_report(uuid, text)
to authenticated;
-- Policies call these two helpers as the signed-in user; the rest of the
-- private schema stays closed.
grant execute on function private.is_admin(uuid), private.can_view_journey(uuid, uuid) to authenticated;
-- record_nin_result is for the Edge Function only (service role).
grant execute on function public.record_nin_result(uuid, text, text, text, timestamptz, text, date, public.gender) to service_role;

-- ---------------------------------------------------------------------------
-- Private photo storage (T019, T043): selfies/<user id>/<file>
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('selfies', 'selfies', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy "upload own selfie" on storage.objects for insert to authenticated
  with check (bucket_id = 'selfies' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "read own selfie or admin" on storage.objects for select to authenticated
  using (bucket_id = 'selfies' and ((storage.foldername(name))[1] = auth.uid()::text or private.is_admin()));
create policy "replace own selfie" on storage.objects for update to authenticated
  using (bucket_id = 'selfies' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "delete own selfie" on storage.objects for delete to authenticated
  using (bucket_id = 'selfies' and (storage.foldername(name))[1] = auth.uid()::text);
