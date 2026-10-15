-- One-time clean reset for a not-yet-launched demo environment.
-- This intentionally clears all rows in public application tables, then creates
-- a fresh profile, fund, subscription, and primary-manager membership.
create table if not exists public.primary_manager_recovery_state (
  id boolean primary key default true check (id),
  completed_at timestamptz,
  manager_user_id uuid references auth.users(id) on delete set null,
  manager_phone text
);
insert into public.primary_manager_recovery_state (id) values (true)
on conflict (id) do nothing;
alter table public.primary_manager_recovery_state enable row level security;
revoke all on public.primary_manager_recovery_state from public, anon, authenticated;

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

  if exists (select 1 from public.primary_manager_recovery_state where id = true and completed_at is not null) then
    raise exception 'بازیابی مدیر اصلی قبلاً انجام شده است';
  end if;

  -- Clear all application data in public tables in this pre-launch test reset.
  -- Keep only the one-time recovery latch. CASCADE handles foreign-key ordering.
  select string_agg(format('%I.%I', schemaname, tablename), ', ')
    into table_list
  from pg_tables
  where schemaname = 'public'
    and tablename <> 'primary_manager_recovery_state';

  if table_list is not null then
    execute 'truncate table ' || table_list || ' restart identity cascade';
  end if;

  -- Recreate the target profile after the wipe.
  insert into public.profiles (id, phone, full_name)
  values (target_user_id, target_phone, target_name)
  on conflict (id) do update
    set phone = excluded.phone, full_name = excluded.full_name;

  -- Create a clean starter fund for the new primary manager.
  insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
  values ('صندوق همدلی', target_user_id, 'start', 5, 0);
  get diagnostics affected_funds = row_count;

  insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
  select id, 'start', 'active', 5, current_date
  from public.funds where owner_id = target_user_id
  on conflict (fund_id) do nothing;

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  select f.id, target_user_id, target_phone, target_name, 'super_admin', 'active', now(), false
  from public.funds f
  where f.owner_id = target_user_id;

  insert into public.primary_manager_recovery_state (id, completed_at, manager_user_id, manager_phone)
  values (true, now(), target_user_id, target_phone)
  on conflict (id) do update
    set completed_at = excluded.completed_at,
        manager_user_id = excluded.manager_user_id,
        manager_phone = excluded.manager_phone;

  return affected_funds;
end;
$$;

revoke all on function public.reset_primary_manager(uuid, text, text) from public;
revoke all on function public.reset_primary_manager(uuid, text, text) from anon;
revoke all on function public.reset_primary_manager(uuid, text, text) from authenticated;
grant execute on function public.reset_primary_manager(uuid, text, text) to service_role;
