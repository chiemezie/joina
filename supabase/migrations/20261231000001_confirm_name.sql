-- Sign-in with Google or Apple (T014).
-- The name on such an account comes from Google (often a nickname) or is missing (Apple), and
-- Joina checks the name against the NIN. So the person confirms their name once, before the phone
-- step. People who sign up by email typed their name on the sign-up form, so theirs is confirmed
-- already.

alter table public.profiles add column name_confirmed_at timestamptz;

-- Everyone so far signed up by email.
update public.profiles set name_confirmed_at = created_at;

create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, email, phone, status, name_confirmed_at)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.email,
    new.phone,
    case when new.email_confirmed_at is not null then 'email_verified'::public.account_status
         else 'email_unverified'::public.account_status end,
    -- Anything that is not an email sign-up is left unconfirmed, so the app asks.
    case when new.raw_app_meta_data ->> 'provider' = 'email' then now() end
  );
  return new;
end $$;

create or replace function private.handle_user_confirmations() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.email_confirmed_at is not null and old.email_confirmed_at is null then
    update public.profiles set status = 'email_verified', email = new.email
    where id = new.id and status = 'email_unverified';
  end if;
  -- Google or Apple has just been added to an account that started with an email sign-up. If the
  -- person has not reached the phone step, ask for the name again: the typed name may not be
  -- theirs (someone else can start a sign-up with their email address and any name, and never
  -- confirm it). Supabase lists an account's sign-in methods under "providers".
  if new.raw_app_meta_data -> 'providers' is distinct from old.raw_app_meta_data -> 'providers'
     and exists (
       select 1
       from jsonb_array_elements_text(
              case when jsonb_typeof(new.raw_app_meta_data -> 'providers') = 'array'
                   then new.raw_app_meta_data -> 'providers' else '[]'::jsonb end) as p(name)
       where p.name <> 'email'
     ) then
    update public.profiles set name_confirmed_at = null
    where id = new.id and status in ('email_unverified', 'email_verified');
  end if;
  if new.phone_confirmed_at is not null
     and (old.phone_confirmed_at is null or new.phone is distinct from old.phone) then
    update public.profiles set phone = new.phone where id = new.id;
    update public.profiles set status = 'phone_verified'
    where id = new.id and status = 'email_verified';
  end if;
  return new;
end $$;

-- The person's own answer to "Confirm your name". Once only, and only before the phone step:
-- after that the name is part of the identity that is reviewed and checked, and only
-- admin_set_identity changes it.
create function public.confirm_my_name(p_full_name text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
  cleaned text := regexp_replace(trim(coalesce(p_full_name, '')), '\s+', ' ', 'g');
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'not_signed_in';
  end if;
  if me.name_confirmed_at is not null then
    return 'already_confirmed';
  end if;
  if me.status <> 'email_verified' then
    raise exception 'name_locked_at_status_%', me.status;
  end if;
  -- First and last name at least, as on the sign-up form.
  if coalesce(array_length(string_to_array(cleaned, ' '), 1), 0) < 2 or length(cleaned) > 120 then
    return 'invalid_name';
  end if;
  update public.profiles set full_name = cleaned, name_confirmed_at = now() where id = me.id;
  return 'ok';
end $$;

revoke all on function public.confirm_my_name(text) from public, anon, authenticated;
grant execute on function public.confirm_my_name(text) to authenticated;
