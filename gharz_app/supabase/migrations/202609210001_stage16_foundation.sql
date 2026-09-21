-- Gharz / صندوق قرض الحسنه
-- Stage 16: cloud database foundation
-- Run this migration in Supabase SQL Editor.
-- This schema is deliberately independent from Flutter's local mock data.

create extension if not exists pgcrypto;

create type public.user_role as enum ('member', 'manager', 'accountant', 'operator', 'super_admin');
create type public.membership_status as enum ('invited', 'active', 'suspended', 'left');
create type public.loan_request_status as enum ('pending', 'approved', 'rejected', 'cancelled');
create type public.loan_status as enum ('pending', 'active', 'completed', 'rejected', 'cancelled');
create type public.installment_status as enum ('upcoming', 'next', 'overdue', 'paid');
create type public.transaction_type as enum ('share', 'savings', 'donation', 'loan_payout', 'installment_payment', 'late_fee', 'adjustment');
create type public.transaction_direction as enum ('credit', 'debit');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  phone text unique,
  full_name text not null default '',
  national_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.funds (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid not null references public.profiles(id) on delete restrict,
  plan text not null default 'start',
  member_limit integer not null default 5 check (member_limit > 0),
  monthly_share bigint not null default 0 check (monthly_share >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.fund_members (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null references public.funds(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  phone text not null,
  full_name text not null,
  national_id text,
  role public.user_role not null default 'member',
  status public.membership_status not null default 'invited',
  joined_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (fund_id, phone)
);

create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null unique references public.funds(id) on delete cascade,
  plan text not null default 'start',
  status text not null default 'active',
  member_limit integer not null default 5 check (member_limit > 0),
  current_period_start date,
  current_period_end date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.invitations (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null references public.funds(id) on delete cascade,
  phone text not null,
  member_name text not null,
  national_id text,
  token_hash text not null,
  status text not null default 'pending',
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  accepted_at timestamptz
);

create table public.loan_requests (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null references public.funds(id) on delete cascade,
  member_id uuid not null references public.fund_members(id) on delete restrict,
  amount bigint not null check (amount > 0),
  term_months integer not null check (term_months > 0),
  note text not null default '',
  status public.loan_request_status not null default 'pending',
  decided_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  decided_at timestamptz
);

create table public.loans (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null references public.funds(id) on delete cascade,
  member_id uuid not null references public.fund_members(id) on delete restrict,
  request_id uuid references public.loan_requests(id) on delete set null,
  principal_amount bigint not null check (principal_amount > 0),
  installment_amount bigint not null check (installment_amount > 0),
  total_installments integer not null check (total_installments > 0),
  paid_installments integer not null default 0 check (paid_installments >= 0),
  status public.loan_status not null default 'active',
  approved_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.installments (
  id uuid primary key default gen_random_uuid(),
  loan_id uuid not null references public.loans(id) on delete cascade,
  number integer not null check (number > 0),
  amount bigint not null check (amount > 0),
  due_date date not null,
  late_fee bigint not null default 0 check (late_fee >= 0),
  status public.installment_status not null default 'upcoming',
  paid_at timestamptz,
  unique (loan_id, number)
);

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid not null references public.funds(id) on delete cascade,
  member_id uuid references public.fund_members(id) on delete set null,
  type public.transaction_type not null,
  direction public.transaction_direction not null,
  amount bigint not null check (amount > 0),
  reference_type text,
  reference_id uuid,
  description text not null default '',
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid references public.funds(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  type text not null default 'info',
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  fund_id uuid references public.funds(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index idx_fund_members_fund on public.fund_members(fund_id);
create index idx_fund_members_user on public.fund_members(user_id);
create index idx_fund_members_phone on public.fund_members(phone);
create index idx_loan_requests_fund_status on public.loan_requests(fund_id, status);
create index idx_loans_member on public.loans(member_id);
create index idx_installments_loan_due on public.installments(loan_id, due_date);
create index idx_transactions_fund_created on public.transactions(fund_id, created_at desc);
create index idx_transactions_member_created on public.transactions(member_id, created_at desc);
create index idx_notifications_user_created on public.notifications(user_id, created_at desc);

-- Helper: whether the current authenticated user belongs to a fund.
create or replace function public.is_fund_member(target_fund_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.fund_members fm
    where fm.fund_id = target_fund_id
      and fm.user_id = auth.uid()
      and fm.status in ('invited', 'active')
  );
$$;

-- Helper: whether the current user has a management role in a fund.
create or replace function public.is_fund_manager(target_fund_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.fund_members fm
    where fm.fund_id = target_fund_id
      and fm.user_id = auth.uid()
      and fm.role in ('manager', 'accountant', 'operator', 'super_admin')
      and fm.status = 'active'
  );
$$;

alter table public.profiles enable row level security;
alter table public.funds enable row level security;
alter table public.fund_members enable row level security;
alter table public.subscriptions enable row level security;
alter table public.invitations enable row level security;
alter table public.loan_requests enable row level security;
alter table public.loans enable row level security;
alter table public.installments enable row level security;
alter table public.transactions enable row level security;
alter table public.notifications enable row level security;
alter table public.audit_logs enable row level security;

create policy profiles_self_select on public.profiles for select using (id = auth.uid());
create policy profiles_self_update on public.profiles for update using (id = auth.uid());

create policy funds_member_select on public.funds for select using (public.is_fund_member(id));
create policy funds_manager_insert on public.funds for insert with check (owner_id = auth.uid());
create policy funds_manager_update on public.funds for update using (public.is_fund_manager(id));

create policy fund_members_select on public.fund_members for select using (public.is_fund_member(fund_id));
create policy fund_members_manager_insert on public.fund_members for insert with check (public.is_fund_manager(fund_id));
create policy fund_members_manager_update on public.fund_members for update using (public.is_fund_manager(fund_id));

create policy subscriptions_manager_select on public.subscriptions for select using (public.is_fund_manager(fund_id));

create policy invitations_manager_all on public.invitations for all using (public.is_fund_manager(fund_id)) with check (public.is_fund_manager(fund_id));

create policy loan_requests_member_select on public.loan_requests for select using (
  public.is_fund_member(fund_id)
);
create policy loan_requests_member_insert on public.loan_requests for insert with check (
  public.is_fund_member(fund_id)
);
create policy loan_requests_manager_update on public.loan_requests for update using (
  public.is_fund_manager(fund_id)
);

create policy loans_member_select on public.loans for select using (public.is_fund_member(fund_id));
create policy loans_manager_insert on public.loans for insert with check (public.is_fund_manager(fund_id));
create policy loans_manager_update on public.loans for update using (public.is_fund_manager(fund_id));

create policy installments_member_select on public.installments for select using (
  exists (
    select 1 from public.loans l
    where l.id = loan_id and public.is_fund_member(l.fund_id)
  )
);
create policy installments_manager_all on public.installments for all using (
  exists (
    select 1 from public.loans l
    where l.id = loan_id and public.is_fund_manager(l.fund_id)
  )
) with check (
  exists (
    select 1 from public.loans l
    where l.id = loan_id and public.is_fund_manager(l.fund_id)
  )
);

create policy transactions_member_select on public.transactions for select using (public.is_fund_member(fund_id));
create policy transactions_manager_insert on public.transactions for insert with check (public.is_fund_manager(fund_id));

create policy notifications_self_select on public.notifications for select using (user_id = auth.uid());
create policy notifications_self_update on public.notifications for update using (user_id = auth.uid());
create policy notifications_manager_insert on public.notifications for insert with check (public.is_fund_manager(fund_id));

create policy audit_manager_select on public.audit_logs for select using (public.is_fund_manager(fund_id));
create policy audit_manager_insert on public.audit_logs for insert with check (public.is_fund_manager(fund_id));
