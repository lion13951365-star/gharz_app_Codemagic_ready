-- Gharz Stage 27: real accounts and authoritative cloud ledger
-- Depends on stages 16-18 and 22-26.

alter table public.fund_members
  add column if not exists must_change_password boolean not null default false;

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
  existing_fund uuid;
  new_fund uuid;
begin
  if uid is null or auth_phone is null or auth_phone = '' then
    raise exception 'احراز هویت کامل نیست';
  end if;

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

  insert into public.profiles (id, phone, full_name)
  values (uid, auth_phone, '')
  on conflict (id) do update
    set phone = excluded.phone, updated_at = now();

  insert into public.funds (name, owner_id, plan, member_limit, monthly_share)
  values (nullif(trim(target_fund_name), ''), uid, 'start', 5, greatest(target_monthly_share, 0))
  returning id into new_fund;

  insert into public.subscriptions (fund_id, plan, status, member_limit, current_period_start)
  values (new_fund, 'start', 'active', 5, current_date);

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  values
    (new_fund, uid, auth_phone, 'مدیر صندوق', 'manager', 'active', now(), false);

  return new_fund;
end;
$$;

revoke all on function public.bootstrap_manager(text, bigint) from public;
grant execute on function public.bootstrap_manager(text, bigint) to authenticated;

create or replace function public.record_member_transaction(
  target_member_id uuid,
  transaction_type text,
  transaction_amount bigint,
  transaction_description text default ''
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  target_fund uuid;
  new_id uuid;
  allowed boolean := false;
begin
  if uid is null or transaction_amount <= 0 then
    raise exception 'اطلاعات تراکنش نامعتبر است';
  end if;

  select fm.fund_id into target_fund
  from public.fund_members fm
  where fm.id = target_member_id and fm.status = 'active';

  if target_fund is null then
    raise exception 'عضو صندوق پیدا نشد';
  end if;

  if public.current_user_is_manager(target_fund) then
    allowed := true;
  else
    select exists (
      select 1 from public.fund_members fm
      where fm.id = target_member_id and fm.user_id = uid
    ) into allowed;
  end if;

  if not allowed then
    raise exception 'دسترسی ثبت تراکنش ندارید';
  end if;

  if transaction_type not in ('share','savings','donation') then
    raise exception 'نوع تراکنش پشتیبانی نمی‌شود';
  end if;

  insert into public.transactions
    (fund_id, member_id, type, direction, amount, description, created_by)
  values
    (target_fund, target_member_id, transaction_type::public.transaction_type,
     'credit', transaction_amount, coalesce(transaction_description, ''), uid)
  returning id into new_id;

  return new_id;
end;
$$;

revoke all on function public.record_member_transaction(uuid, text, bigint, text) from public;
grant execute on function public.record_member_transaction(uuid, text, bigint, text) to authenticated;

create or replace function public.approve_loan_request(target_request_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  req record;
  new_loan uuid;
  installment_amount bigint;
  i integer;
  first_due date;
begin
  select * into req
  from public.loan_requests
  where id = target_request_id
  for update;

  if req.id is null then
    raise exception 'درخواست وام پیدا نشد';
  end if;
  if not public.current_user_is_manager(req.fund_id) then
    raise exception 'دسترسی تأیید وام ندارید';
  end if;
  if req.status <> 'pending' then
    raise exception 'این درخواست قبلاً بررسی شده است';
  end if;

  installment_amount := ceil(req.amount::numeric / req.term_months)::bigint;
  first_due := (current_date + interval '1 month')::date;

  update public.loan_requests
  set status = 'approved', decided_by = auth.uid(), decided_at = now()
  where id = req.id;

  insert into public.loans
    (fund_id, member_id, request_id, principal_amount, installment_amount,
     total_installments, paid_installments, status, approved_at)
  values
    (req.fund_id, req.member_id, req.id, req.amount, installment_amount,
     req.term_months, 0, 'active', now())
  returning id into new_loan;

  for i in 1..req.term_months loop
    insert into public.installments (loan_id, number, amount, due_date, status)
    values (
      new_loan, i, installment_amount,
      (first_due + make_interval(months => i - 1))::date,
      case when i = 1 then 'next'::public.installment_status
           else 'upcoming'::public.installment_status end
    );
  end loop;

  insert into public.transactions
    (fund_id, member_id, type, direction, amount, reference_type, reference_id, description, created_by)
  values
    (req.fund_id, req.member_id, 'loan_payout', 'debit', req.amount,
     'loan', new_loan, 'پرداخت وام', auth.uid());

  return new_loan;
end;
$$;

revoke all on function public.approve_loan_request(uuid) from public;
grant execute on function public.approve_loan_request(uuid) to authenticated;

create or replace function public.record_installment_payment(target_installment_id uuid)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  item record;
  total bigint;
begin
  select i.id, i.amount, i.late_fee, i.status, i.number,
         l.id as loan_id, l.fund_id, l.member_id, fm.user_id
    into item
  from public.installments i
  join public.loans l on l.id = i.loan_id
  join public.fund_members fm on fm.id = l.member_id
  where i.id = target_installment_id
  for update of i;

  if item.id is null then
    raise exception 'قسط پیدا نشد';
  end if;
  if item.user_id <> auth.uid() then
    raise exception 'این قسط متعلق به حساب شما نیست';
  end if;
  if item.status = 'paid' then
    raise exception 'این قسط قبلاً پرداخت شده است';
  end if;

  total := item.amount + greatest(item.late_fee, 0);

  update public.installments
  set status = 'paid', paid_at = now()
  where id = item.id;

  update public.loans
  set paid_installments = paid_installments + 1,
      status = case when paid_installments + 1 >= total_installments
                    then 'completed'::public.loan_status else status end
  where id = item.loan_id;

  update public.installments
  set status = 'next'
  where loan_id = item.loan_id
    and number = item.number + 1
    and status <> 'paid';

  insert into public.transactions
    (fund_id, member_id, type, direction, amount, reference_type, reference_id, description, created_by)
  values
    (item.fund_id, item.member_id, 'installment_payment', 'credit', total,
     'installment', item.id, 'پرداخت قسط', auth.uid());

  return total;
end;
$$;

revoke all on function public.record_installment_payment(uuid) from public;
grant execute on function public.record_installment_payment(uuid) to authenticated;

drop policy if exists fund_members_select on public.fund_members;
create policy fund_members_select on public.fund_members for select using (
  public.current_user_is_manager(fund_id) or user_id = auth.uid()
);

drop policy if exists transactions_member_select on public.transactions;
create policy transactions_member_select on public.transactions for select using (
  public.current_user_is_manager(fund_id)
  or exists (
    select 1 from public.fund_members fm
    where fm.id = member_id and fm.user_id = auth.uid() and fm.status = 'active'
  )
);

drop policy if exists loans_member_select on public.loans;
create policy loans_member_select on public.loans for select using (
  public.current_user_is_manager(fund_id)
  or exists (
    select 1 from public.fund_members fm
    where fm.id = member_id and fm.user_id = auth.uid() and fm.status = 'active'
  )
);

drop policy if exists installments_member_select on public.installments;
create policy installments_member_select on public.installments for select using (
  exists (
    select 1 from public.loans l
    where l.id = loan_id
      and (
        public.current_user_is_manager(l.fund_id)
        or exists (
          select 1 from public.fund_members fm
          where fm.id = l.member_id and fm.user_id = auth.uid() and fm.status = 'active'
        )
      )
  )
);

create index if not exists idx_fund_members_must_change_password
on public.fund_members(user_id, must_change_password);
