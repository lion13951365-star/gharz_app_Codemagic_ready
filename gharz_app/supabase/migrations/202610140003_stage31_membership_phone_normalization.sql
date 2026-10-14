-- Stage 31: ensure phone-mapped email accounts can claim old 0-prefixed memberships.
create or replace function public.claim_memberships_for_current_user()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  auth_phone text := coalesce(auth.jwt() ->> 'phone', auth.jwt() -> 'user_metadata' ->> 'phone');
  local_phone text;
  claimed_count integer := 0;
begin
  if auth.uid() is null or auth_phone is null or auth_phone = '' then
    return 0;
  end if;

  local_phone := case
    when left(auth_phone, 3) = '+98' then '0' || substr(auth_phone, 4)
    else auth_phone
  end;

  insert into public.profiles (id, phone, full_name)
  values (
    auth.uid(),
    auth_phone,
    coalesce(nullif(trim(auth.jwt() -> 'user_metadata' ->> 'full_name'), ''), '')
  )
  on conflict (id) do update
    set phone = excluded.phone,
        updated_at = now();

  update public.fund_members
  set user_id = auth.uid(),
      status = 'active',
      joined_at = coalesce(joined_at, now()),
      updated_at = now()
  where (user_id is null or user_id = auth.uid())
    and status in ('invited', 'active')
    and phone in (auth_phone, local_phone);

  get diagnostics claimed_count = row_count;
  return claimed_count;
end;
$$;

revoke all on function public.claim_memberships_for_current_user() from public;
grant execute on function public.claim_memberships_for_current_user() to authenticated;
