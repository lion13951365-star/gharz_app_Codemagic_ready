-- Stage 28: manager invitation flow without exposing Supabase service role
create or replace function public.invite_manager(
  target_phone text,
  target_full_name text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  manager_fund uuid;
  member_id uuid;
begin
  select fund_id into manager_fund
  from public.fund_members
  where user_id = uid
    and status = 'active'
    and role in ('manager','super_admin')
  order by created_at
  limit 1;

  if manager_fund is null then
    raise exception 'فقط مدیر صندوق می‌تواند مدیر دیگری دعوت کند';
  end if;

  if exists (
    select 1 from public.fund_members
    where fund_id = manager_fund
      and phone = target_phone
      and status = 'active'
  ) then
    raise exception 'این شماره قبلاً در صندوق ثبت شده است';
  end if;

  insert into public.fund_members
    (fund_id, user_id, phone, full_name, role, status, joined_at, must_change_password)
  values
    (manager_fund, null, target_phone, target_full_name, 'manager', 'active', now(), true)
  returning id into member_id;

  return member_id;
end;
$$;

revoke all on function public.invite_manager(text, text) from public;
grant execute on function public.invite_manager(text, text) to authenticated;
