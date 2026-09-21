-- Gharz / Stage 17: manager notifications
-- Database-side notification fan-out. Run after the Stage 16 foundation migration.

create or replace function public.notify_fund_managers(
  target_fund_id uuid,
  notification_type text,
  notification_title text,
  notification_body text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications (fund_id, user_id, type, title, body)
  select target_fund_id, fm.user_id, notification_type, notification_title, notification_body
  from public.fund_members fm
  where fm.fund_id = target_fund_id
    and fm.user_id is not null
    and fm.role in ('manager', 'accountant', 'operator', 'super_admin')
    and fm.status = 'active';
end;
$$;

create or replace function public.trg_loan_request_manager_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_name text;
begin
  select full_name into member_name from public.fund_members where id = new.member_id;
  perform public.notify_fund_managers(
    new.fund_id,
    'loan',
    'درخواست وام جدید',
    coalesce(member_name, 'عضو صندوق') || ' درخواست وام ' || new.amount::text || ' تومان برای ' || new.term_months::text || ' قسط ثبت کرد.'
  );
  return new;
end;
$$;

drop trigger if exists loan_request_manager_notification on public.loan_requests;
create trigger loan_request_manager_notification
after insert on public.loan_requests
for each row execute function public.trg_loan_request_manager_notification();

create or replace function public.trg_transaction_manager_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_name text;
  notification_title text;
begin
  if new.member_id is null then return new; end if;
  if new.type not in ('share', 'savings', 'donation', 'installment_payment') then return new; end if;

  select full_name into member_name from public.fund_members where id = new.member_id;
  notification_title := case new.type
    when 'share' then 'پرداخت سهم جدید'
    when 'savings' then 'پس‌انداز جدید'
    when 'donation' then 'وجه بلاعوض جدید'
    when 'installment_payment' then 'پرداخت قسط جدید'
    else 'تراکنش جدید'
  end;

  perform public.notify_fund_managers(
    new.fund_id,
    case when new.type = 'installment_payment' then 'payment' else 'payment' end,
    notification_title,
    coalesce(member_name, 'عضو صندوق') || ' مبلغ ' || new.amount::text || ' تومان ثبت کرد.'
  );
  return new;
end;
$$;

drop trigger if exists transaction_manager_notification on public.transactions;
create trigger transaction_manager_notification
after insert on public.transactions
for each row execute function public.trg_transaction_manager_notification();

create or replace function public.trg_member_manager_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'invited' then
    perform public.notify_fund_managers(
      new.fund_id,
      'info',
      'عضو جدید اضافه شد',
      new.full_name || ' به فهرست اعضای صندوق اضافه شد.'
    );
  end if;
  return new;
end;
$$;

drop trigger if exists member_manager_notification on public.fund_members;
create trigger member_manager_notification
after insert on public.fund_members
for each row execute function public.trg_member_manager_notification();

-- Enable Realtime delivery for the notifications table when it is not already enabled.
do $$
begin
  begin
    alter publication supabase_realtime add table public.notifications;
  exception
    when duplicate_object then null;
    when undefined_object then null;
  end;
end
$$;
