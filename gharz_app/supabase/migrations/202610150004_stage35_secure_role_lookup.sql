-- Stage 35: resolve the authenticated user's role without relying on client-side table RLS.
create or replace function public.get_current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when exists (
      select 1
      from public.fund_members fm
      where fm.user_id = auth.uid()
        and fm.status = 'active'
        and fm.role in ('manager', 'accountant', 'operator', 'super_admin')
    ) then 'manager'
    when exists (
      select 1
      from public.fund_members fm
      where fm.user_id = auth.uid()
        and fm.status = 'active'
        and fm.role = 'member'
    ) then 'member'
    else null
  end;
$$;

revoke all on function public.get_current_user_role() from public;
revoke all on function public.get_current_user_role() from anon;
grant execute on function public.get_current_user_role() to authenticated;
