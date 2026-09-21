-- Gharz / Stage 18: member notifications
-- Run after Stage 16 + Stage 17 migrations.

create or replace function public.trg_loan_request_member_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_user_id uuid;
  member_name text;
  notification_title text;
  notification_body text;
begin
  if new.status = old.status then return new; end if;
  if new.status not in ('approved', 'rejected', 'تأیید شد', 'رد شد') then return new; end if;

  select fm.user_id, fm.full_name
    into member_user_id, member_name
  from public.fund_members fm
  where fm.id = new.member_id;

  if member_user_id is null then return new; end if;

  if new.status in ('approved', 'تأیید شد') then
    notification_title := 'درخواست وام تأیید شد';
    notification_body := coalesce(member_name, 'عضو صندوق') || '، درخواست وام شما به مبلغ ' || new.amount::text || ' تومان تأیید شد.';
  else
    notification_title := 'درخواست وام رد شد';
    notification_body := coalesce(member_name, 'عضو صندوق') || '، درخواست وام شما توسط مدیر صندوق رد شد.';
  end if;

  insert into public.notifications (fund_id, user_id, type, title, body)
  values (new.fund_id, member_user_id, 'loan', notification_title, notification_body);

  return new;
end;
$$;

drop trigger if exists loan_request_member_notification on public.loan_requests;
create trigger loan_request_member_notification
after update of status on public.loan_requests
for each row execute function public.trg_loan_request_member_notification();

create index if not exists idx_notifications_user_unread
on public.notifications(user_id, read_at, created_at desc);
