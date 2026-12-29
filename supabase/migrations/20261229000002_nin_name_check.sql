-- T032 fix: a profile with no name must not count as a name match.
-- (Every word of an empty name "appears" in any NIN name.)
create or replace function public.record_nin_result(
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
  name_ok := p_nin_full_name is not null
    and coalesce(array_length(array_remove(string_to_array(lower(trim(me.full_name)), ' '), ''), 1), 0) > 0
    and not exists (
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
