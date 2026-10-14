-- Gharz Stage 29: let the first real account bootstrap even if orphan/demo fund rows exist.
-- A new account can bootstrap only when no active manager membership exists anywhere.
-- Additional managers must still be provisioned by an authenticated manager in-app.

create or replace function public.bootstrap_manager(
  target_fund_name text default 'صندوق همدلی',
  target_monthly_share bigint default 0
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  auth_phone text := auth.jwt() ->> 'phone';
  auth_name text := coalesce(nullif(trim(auth.jwt() -> 'user_metadata' ->> 'full_name'), ''), 'مدیر صندوق');
  existing_fund uuid;
  new_fund uuid;
begin
  if uid is null or auth_phone is null or auth_phone = '' then
    raise exception 'احراز هویت کامل نیست';
  end if;

  -- If this user is already a manager, return their existing fund.
  select fm.fund_id into existing_fund
  from public.fund_members fm
  where fm.user_id = uid
    and fm.role in ('manager','accountant','operator','super_admin')
    and fm.status = 'active'
  order by fm.created_at
  limit 1;

  if existing_fund is not null then
    return existing_fund;
  end if;

  -- Do not allow a random account to become a second manager. Existing orphan
  -- fund rows do not block setup when no real manager account exists yet.
  if exists (
    select 1 from public.fund_members fm
    where fm.role in ('manager','super_admin')
      and fm.status = 'active'
      and fm.user_id is not null
  ) then
    raise exception 'این سامانه قبلاً مدیر دارد؛ حساب جدید باید توسط مدیر صندوق ساخته شود';
  end if;

  insert into public.profiles (id, phone, full_name)
  values (uid, auth_phone, auth_name)
  on conflict (id) do update
    set phone = excluded.phone,
        full_name = case when public.profiles.full_name = '' then excluded.full_name else public.profiles.full_name end,
        updated_at = now();

  insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
  values (
    nullif(trim(target_fund_name), ''),
    uid,
    'start',
    5,
    greatest(target_monthly_share, 0)
  )
  returning id into new_fund;

  insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
  values (new_fund, 'start', 'active', 5, current_date);

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  values
    (new_fund, uid, auth_phone, auth_name, 'manager', 'active', now(), false);

  return new_fund;
end;
$$;

revoke all on function public.bootstrap_manager(text, bigint) from public;
grant execute on function public.bootstrap_manager(text, bigint) to authenticated;
