-- One-time, owner-authorized primary manager recovery.
-- Existing financial/member records are retained. Former management access is suspended.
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

  -- Keep all members, loans, installments, transactions and notifications.
  -- Remove management permissions from every former manager account.
  update public.fund_members
  set role = 'member', status = 'suspended', updated_at = now()
  where role in ('manager', 'super_admin', 'accountant', 'operator');

  -- Preserve every existing fund and its financial data, but assign ownership
  -- to the requested primary manager.
  update public.funds set owner_id = target_user_id, updated_at = now();
  get diagnostics affected_funds = row_count;

  if affected_funds = 0 then
    insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
    values ('صندوق همدلی', target_user_id, 'start', 5, 0);
    get diagnostics affected_funds = row_count;
    insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
    select id, 'start', 'active', 5, current_date
    from public.funds where owner_id = target_user_id
    on conflict (fund_id) do nothing;
  end if;

  -- Add/reclaim the new primary manager in every existing fund. If this phone
  -- already has a member row, reuse it instead of creating a duplicate.
  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  select f.id, target_user_id, target_phone, target_name, 'super_admin', 'active', now(), false
  from public.funds f
  on conflict (fund_id, phone) do update
    set user_id = excluded.user_id,
        full_name = excluded.full_name,
        role = 'super_admin',
        status = 'active',
        joined_at = coalesce(public.fund_members.joined_at, now()),
        must_change_password = false,
        updated_at = now();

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
