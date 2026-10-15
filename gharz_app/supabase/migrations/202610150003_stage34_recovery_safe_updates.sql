-- Stage 34: make the one-time recovery RPC compatible with safe-update guards.
-- The previous function used ON CONFLICT DO UPDATE statements without explicit
-- WHERE clauses. Use a plain profile insert after the deliberate table reset,
-- and an explicit keyed UPDATE for the recovery latch instead.

create or replace function public.reset_primary_manager(
  target_user_id uuid,
  target_phone text,
  target_full_name text default 'مدیر اصلی صندوق'
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  affected_funds integer := 0;
  target_name text := coalesce(nullif(trim(target_full_name), ''), 'مدیر اصلی صندوق');
  table_list text;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'دسترسی مجاز نیست';
  end if;
  if target_user_id is null or target_phone is null or length(trim(target_phone)) < 8 then
    raise exception 'اطلاعات مدیر اصلی نامعتبر است';
  end if;

  perform pg_advisory_xact_lock(hashtext('gharz-primary-manager-recovery'));

  if exists (
    select 1 from public.primary_manager_recovery_state
    where id = true and completed_at is not null
  ) then
    raise exception 'بازیابی مدیر اصلی قبلاً انجام شده است';
  end if;

  -- Clear all application data in public tables, retaining the one-time latch.
  select string_agg(format('%I.%I', schemaname, tablename), ', ')
    into table_list
  from pg_tables
  where schemaname = 'public'
    and tablename <> 'primary_manager_recovery_state';

  if table_list is not null then
    execute 'truncate table ' || table_list || ' restart identity cascade';
  end if;

  -- The profiles table was cleared above, so a plain insert is intentional.
  insert into public.profiles (id, phone, full_name)
  values (target_user_id, target_phone, target_name);

  insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
  values ('صندوق همدلی', target_user_id, 'start', 5, 0);
  get diagnostics affected_funds = row_count;

  insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
  select id, 'start', 'active', 5, current_date
  from public.funds
  where owner_id = target_user_id;

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  select f.id, target_user_id, target_phone, target_name, 'super_admin', 'active', now(), false
  from public.funds f
  where f.owner_id = target_user_id;

  update public.primary_manager_recovery_state
  set completed_at = now(),
      manager_user_id = target_user_id,
      manager_phone = target_phone
  where id = true;

  if not found then
    raise exception 'سجل بازیابی مدیر اصلی پیدا نشد';
  end if;

  return affected_funds;
end;
$$;

revoke all on function public.reset_primary_manager(uuid, text, text) from public;
revoke all on function public.reset_primary_manager(uuid, text, text) from anon;
revoke all on function public.reset_primary_manager(uuid, text, text) from authenticated;
grant execute on function public.reset_primary_manager(uuid, text, text) to service_role;
