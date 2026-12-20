-- Protected admin login (T026) and the review queue (T027-T029).
--
-- An admin is a normal account listed in public.admins. Admin tools now also
-- need the second sign-in step (an authenticator app code, "aal2" in the
-- Supabase token), so a stolen password alone cannot open the review queue or
-- the selfie photos.

-- T026: "you and one backup reviewer only".
create function private.limit_admins() returns trigger
language plpgsql as $$
begin
  if (select count(*) from public.admins) >= 2 then
    raise exception 'admin_limit_reached';
  end if;
  return new;
end $$;
create trigger admins_limit before insert on public.admins
  for each row execute function private.limit_admins();

-- Admin rights for the signed-in person need the second step. Checking
-- someone else (uid passed in) is only about membership.
create or replace function private.is_admin(uid uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins a where a.user_id = uid)
     and (uid is distinct from auth.uid() or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2')
$$;

-- Tells the app where an admin stands: not_admin, needs_second_step or ok.
create function public.my_admin_status() returns text
language sql stable security definer set search_path = '' as $$
  select case
    when not exists (select 1 from public.admins a where a.user_id = auth.uid()) then 'not_admin'
    when coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then 'needs_second_step'
    else 'ok'
  end
$$;

revoke all on function private.limit_admins() from public, anon, authenticated;
revoke all on function public.my_admin_status() from public, anon, authenticated;
grant execute on function public.my_admin_status() to authenticated;
