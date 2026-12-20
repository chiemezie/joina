-- Phone check (T018): test mode with a fixed code, attempt limits and resend limits.
-- When the real SMS provider is switched on (T037), otp_mode becomes 'sms' and the
-- code is sent by text message instead.

create table private.app_settings (
  key text primary key,
  value text not null
);
insert into private.app_settings (key, value) values
  ('otp_mode', 'test'),        -- 'test' = fixed code below, 'sms' = real text message
  ('otp_test_code', '123456');

create table private.phone_verifications (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  phone text not null,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts smallint not null default 0,
  sends_in_window smallint not null default 0,
  window_started_at timestamptz not null default now(),
  last_sent_at timestamptz not null default now(),
  locked_until timestamptz
);

-- Nigerian mobile numbers only: 0803..., 803..., 234803..., +234803... -> +234803...
create function private.normalise_ng_phone(p text) returns text
language plpgsql immutable as $$
declare
  d text := regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g');
begin
  if d like '234%' then d := substr(d, 4);
  elsif d like '0%' then d := substr(d, 2);
  end if;
  if d ~ '^[789][01][0-9]{8}$' then
    return '+234' || d;
  end if;
  return null;
end $$;

create function private.otp_hash(p_user uuid, p_code text) returns text
language sql immutable as $$
  select encode(sha256(convert_to(p_user::text || ':' || p_code, 'UTF8')), 'hex')
$$;

-- Sends (or, in test mode, pretends to send) a 6-digit code.
-- Returns: sent | invalid_phone | phone_in_use | wait_before_resend | too_many_codes | locked
create function public.start_phone_verification(p_phone text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
  v private.phone_verifications;
  new_phone text := private.normalise_ng_phone(p_phone);
  mode text := (select value from private.app_settings where key = 'otp_mode');
  code text;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found then
    raise exception 'not_signed_in';
  end if;
  if me.status <> 'email_verified' then
    raise exception 'phone_step_not_open_at_status_%', me.status;
  end if;
  if new_phone is null then
    return 'invalid_phone';
  end if;
  if exists (select 1 from public.profiles p
             where p.phone = new_phone and p.id <> me.id
               and p.status not in ('email_unverified', 'email_verified')) then
    return 'phone_in_use';
  end if;

  select * into v from private.phone_verifications where user_id = me.id for update;
  if found then
    if v.locked_until is not null and v.locked_until > now() then
      return 'locked';
    end if;
    if v.last_sent_at > now() - interval '60 seconds' then
      return 'wait_before_resend';
    end if;
    if v.window_started_at > now() - interval '1 hour' and v.sends_in_window >= 5 then
      return 'too_many_codes';
    end if;
  end if;

  if mode = 'test' then
    code := (select value from private.app_settings where key = 'otp_test_code');
  else
    -- T037 adds the SMS sender here. The code must never go anywhere the user can read it.
    raise exception 'sms_not_configured';
  end if;

  insert into private.phone_verifications as pv
    (user_id, phone, code_hash, expires_at, attempts, sends_in_window, window_started_at, last_sent_at, locked_until)
  values (me.id, new_phone, private.otp_hash(me.id, code), now() + interval '10 minutes', 0, 1, now(), now(), null)
  on conflict (user_id) do update set
    phone = excluded.phone,
    code_hash = excluded.code_hash,
    expires_at = excluded.expires_at,
    attempts = 0,
    locked_until = null,
    last_sent_at = now(),
    sends_in_window = case when pv.window_started_at > now() - interval '1 hour' then pv.sends_in_window + 1 else 1 end,
    window_started_at = case when pv.window_started_at > now() - interval '1 hour' then pv.window_started_at else now() end;
  return 'sent';
end $$;

-- Checks the code. Five wrong tries lock the step for 15 minutes.
-- Returns: ok | wrong_code | expired | too_many_attempts | locked | no_code
create function public.verify_phone(p_code text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
  v private.phone_verifications;
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'not_signed_in';
  end if;
  select * into v from private.phone_verifications where user_id = me.id for update;
  if not found or me.status <> 'email_verified' then
    return 'no_code';
  end if;
  if v.locked_until is not null and v.locked_until > now() then
    return 'locked';
  end if;
  if v.expires_at < now() then
    return 'expired';
  end if;
  if v.code_hash <> private.otp_hash(me.id, trim(coalesce(p_code, ''))) then
    update private.phone_verifications
       set attempts = attempts + 1,
           locked_until = case when attempts + 1 >= 5 then now() + interval '15 minutes' end
     where user_id = me.id;
    return case when v.attempts + 1 >= 5 then 'too_many_attempts' else 'wrong_code' end;
  end if;
  update public.profiles set phone = v.phone, status = 'phone_verified' where id = me.id;
  delete from private.phone_verifications where user_id = me.id;
  return 'ok';
end $$;

-- Supabase grants new functions to everyone by default: close these, then open
-- the two the app calls.
revoke all on function private.normalise_ng_phone(text), private.otp_hash(uuid, text) from public, anon, authenticated;
revoke all on function public.start_phone_verification(text), public.verify_phone(text) from public, anon, authenticated;
grant execute on function public.start_phone_verification(text), public.verify_phone(text) to authenticated;
revoke all on private.app_settings, private.phone_verifications from public, anon, authenticated;
