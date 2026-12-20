-- Admin: find a person to suspend or reinstate (T039) and read the audit log (T038).

create function public.admin_find_users(p_query text)
returns table (
  id uuid, full_name text, email text, phone text,
  status public.account_status, is_admin boolean
) language plpgsql stable security definer set search_path = '' as $$
declare
  q text := lower(trim(coalesce(p_query, '')));
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  if length(q) < 2 then
    return;
  end if;
  return query
    select p.id, p.full_name, p.email, p.phone, p.status,
           exists (select 1 from public.admins a where a.user_id = p.id)
    from public.profiles p
    where lower(p.full_name) like '%' || q || '%'
       or lower(coalesce(p.email, '')) like '%' || q || '%'
       or coalesce(p.phone, '') like '%' || regexp_replace(q, '[^0-9]', '', 'g') || '%'
          and regexp_replace(q, '[^0-9]', '', 'g') <> ''
    order by p.full_name
    limit 50;
end $$;

-- Newest first, with names instead of ids.
create function public.admin_audit_log(p_limit integer default 100)
returns table (
  id bigint, created_at timestamptz, action text,
  admin_name text, target_name text, target_email text, details jsonb
) language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  return query
    select l.id, l.created_at, l.action,
           coalesce(a.full_name, 'Removed account'), coalesce(t.full_name, 'Removed account'), t.email, l.details
    from public.audit_log l
    left join public.profiles a on a.id = l.admin_id
    left join public.profiles t on t.id = l.target_user_id
    order by l.created_at desc, l.id desc
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end $$;

revoke all on function public.admin_find_users(text), public.admin_audit_log(integer) from public, anon, authenticated;
grant execute on function public.admin_find_users(text), public.admin_audit_log(integer) to authenticated;

-- Suspending now needs a reason, and an admin cannot suspend an admin
-- (that could lock both reviewers out). Otherwise unchanged.
create or replace function public.admin_suspend(p_user uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'admins_only';
  end if;
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'suspension_reason_required';
  end if;
  if exists (select 1 from public.admins a where a.user_id = p_user) then
    raise exception 'cannot_suspend_admin';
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
