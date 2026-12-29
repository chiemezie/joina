-- T032: the NIN check with Dojah. Two cases the provider can hand back that
-- record_nin_result does not cover:
--  * Dojah could not be reached or refused the call: the check is given back,
--    so the person can try again and their one check is not used up.
--  * Dojah has no record for the number: that counts as the person's check
--    (so numbers cannot be tried one after another) and the team can allow another.

-- A check that never reached the provider goes back to where it started.
create or replace function private.status_move_allowed(old_s public.account_status, new_s public.account_status)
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
        ('nin_submitted', 'photo_approved'),
        ('nin_submitted', 'verified'),
        ('nin_submitted', 'nin_failed'),
        ('nin_failed', 'nin_submitted')
      )
$$;

create function public.end_nin_check_without_result(
  p_user uuid, p_outcome text, p_provider text, p_consent_given_at timestamptz
) returns text language plpgsql security definer set search_path = '' as $$
declare
  me public.profiles;
begin
  select * into me from public.profiles where id = p_user for update;
  if not found or me.status <> 'nin_submitted' then
    raise exception 'profile_not_awaiting_nin';
  end if;
  if p_outcome = 'provider_error' then
    update public.profiles
       set status = case when exists (select 1 from public.verification_records v where v.user_id = p_user)
                         then 'nin_failed'::public.account_status
                         else 'photo_approved'::public.account_status end,
           nin_checks_used = greatest(nin_checks_used - 1, 0)
     where id = p_user;
    return 'error';
  elsif p_outcome = 'nin_not_found' then
    insert into public.verification_records
      (user_id, provider, consent_given_at, outcome, failure_reason)
    values (p_user, p_provider, p_consent_given_at, 'failed', 'nin_not_found');
    update public.profiles set status = 'nin_failed' where id = p_user;
    perform private.notify(p_user, 'nin_failed', null, null, jsonb_build_object('reason', 'nin_not_found'));
    return 'nin_not_found';
  end if;
  raise exception 'unknown_outcome';
end $$;

revoke all on function public.end_nin_check_without_result(uuid, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.end_nin_check_without_result(uuid, text, text, timestamptz) to service_role;
