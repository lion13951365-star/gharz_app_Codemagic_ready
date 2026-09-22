-- Gharz Stages 22-26: cloud runtime hardening
-- Run after Stage 16-18 migrations.

create or replace function public.current_user_is_manager(target_fund_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.fund_members
    where fund_id = target_fund_id
      and user_id = auth.uid()
      and role in ('manager','accountant','operator','super_admin')
      and status = 'active'
  );
$$;

-- Tighten loan-request visibility: a member sees only their own requests;
-- a manager sees requests belonging to funds they manage.
drop policy if exists loan_requests_member_select on public.loan_requests;
drop policy if exists loan_requests_member_insert on public.loan_requests;
drop policy if exists loan_requests_manager_update on public.loan_requests;
drop policy if exists loan_requests_manager_select on public.loan_requests;

create policy loan_requests_member_select
on public.loan_requests for select
using (
  exists (
    select 1 from public.fund_members fm
    where fm.id = member_id
      and fm.user_id = auth.uid()
      and fm.status = 'active'
  )
);

create policy loan_requests_member_insert
on public.loan_requests for insert
with check (
  exists (
    select 1 from public.fund_members fm
    where fm.id = member_id
      and fm.fund_id = loan_requests.fund_id
      and fm.user_id = auth.uid()
      and fm.status = 'active'
      and fm.role = 'member'
  )
);

create policy loan_requests_manager_select
on public.loan_requests for select
using (public.current_user_is_manager(fund_id));

create policy loan_requests_manager_update
on public.loan_requests for update
using (public.current_user_is_manager(fund_id))
with check (public.current_user_is_manager(fund_id));

-- Notification reads/writes are limited to the owning authenticated user.
drop policy if exists notifications_self_select on public.notifications;
drop policy if exists notifications_self_update on public.notifications;
drop policy if exists notifications_user_select on public.notifications;
drop policy if exists notifications_user_update on public.notifications;

create policy notifications_user_select
on public.notifications for select
using (user_id = auth.uid());

create policy notifications_user_update
on public.notifications for update
using (user_id = auth.uid())
with check (user_id = auth.uid());

create index if not exists idx_loan_requests_member_created
on public.loan_requests(member_id, created_at desc);

create index if not exists idx_notifications_user_created
on public.notifications(user_id, created_at desc);

-- Add realtime tables only when they are not already present in the publication.
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'loan_requests'
  ) then
    alter publication supabase_realtime add table public.loan_requests;
  end if;
end $$;
