-- Lombix: VIP. Wklej całość w Supabase → SQL Editor → Run. Niczego nie kasuje.
create table if not exists public.vips (
  user_id uuid primary key references auth.users(id) on delete cascade,
  since timestamptz not null default now(),
  granted_by uuid
);
alter table public.vips enable row level security;  -- brak polityk: dostęp tylko przez funkcje niżej
revoke all on public.vips from anon, authenticated;

create or replace function public.my_vip() returns boolean
language sql security definer set search_path = public as
$$ select exists(select 1 from public.vips where user_id = auth.uid()) $$;

create or replace function public.admin_vips() returns setof uuid
language plpgsql security definer set search_path = public as
$$ begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  return query select user_id from public.vips;
end $$;

create or replace function public.admin_set_vip(p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = public as
$$ begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  if p_on then
    insert into public.vips(user_id, granted_by) values (p_user, auth.uid()) on conflict (user_id) do nothing;
  else
    delete from public.vips where user_id = p_user;
  end if;
end $$;

revoke all on function public.my_vip(), public.admin_vips(), public.admin_set_vip(uuid, boolean) from public, anon;
grant execute on function public.my_vip(), public.admin_vips(), public.admin_set_vip(uuid, boolean) to authenticated;
notify pgrst, 'reload schema';
select 'Gotowe!' as wynik;
