-- Stage 32: safely create the first manager without email/SMS confirmation.
-- Only the service-role edge function may call this RPC. The advisory lock
-- prevents two simultaneous first-manager registrations from both succeeding.

create or replace function public.bootstrap_first_manager(
  target_user_id uuid,
  target_phone text,
  target_full_name text default 'مدیر صندوق',
  target_fund_name text default 'صندوق همدلی',
  target_monthly_share bigint default 0
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  new_fund uuid;
  normalized_name text := coalesce(nullif(trim(target_full_name), ''), 'مدیر صندوق');
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'دسترسی مجاز نیست';
  end if;

  if target_user_id is null or target_phone is null or length(trim(target_phone)) < 8 then
    raise exception 'اطلاعات مدیر نامعتبر است';
  end if;

  perform pg_advisory_xact_lock(hashtext('gharz-first-manager-bootstrap'));

  if exists (
    select 1
    from public.fund_members fm
    where fm.role in ('manager', 'super_admin')
      and fm.status = 'active'
      and fm.user_id is not null
  ) then
    raise exception 'سامانه قبلاً مدیر فعال دارد؛ مدیر جدید باید از داخل صندوق ساخته شود';
  end if;

  insert into public.profiles (id, phone, full_name)
  values (target_user_id, target_phone, normalized_name);

  insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
  values (
    coalesce(nullif(trim(target_fund_name), ''), 'صندوق همدلی'),
    target_user_id,
    'start',
    5,
    greatest(coalesce(target_monthly_share, 0), 0)
  )
  returning id into new_fund;

  insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
  values (new_fund, 'start', 'active', 5, current_date);

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  values
    (new_fund, target_user_id, target_phone, normalized_name, 'manager', 'active', now(), false);

  return new_fund;
end;
$$;

revoke all on function public.bootstrap_first_manager(uuid, text, text, text, bigint) from public;
revoke all on function public.bootstrap_first_manager(uuid, text, text, text, bigint) from anon;
revoke all on function public.bootstrap_first_manager(uuid, text, text, text, bigint) from authenticated;
grant execute on function public.bootstrap_first_manager(uuid, text, text, text, bigint) to service_role;
