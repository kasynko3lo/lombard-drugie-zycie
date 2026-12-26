-- Lombix: avatary graczy. Wklej całość w Supabase → SQL Editor → Run. Można wkleić ponownie, niczego nie kasuje.
do $$ begin if to_regprocedure('public.adm_check()') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if; end $$;

create table if not exists public.avatars (
  user_id uuid primary key references auth.users(id) on delete cascade,
  v text not null default '',        -- '' = litera, 'c:rodzaj:numer' = postać z gry, 'p' = zdjęcie
  img text,                          -- zdjęcie zatwierdzone przez admina
  pend text,                         -- zdjęcie czekające na sprawdzenie
  block boolean not null default false,
  at timestamptz not null default now() - interval '1 day'
);
alter table public.avatars enable row level security;  -- brak polityk: dostęp tylko przez funkcje niżej
revoke all on public.avatars from anon, authenticated;

create or replace function public.av_me() returns jsonb language sql stable security definer set search_path = public, pg_temp as
$$ select coalesce((select jsonb_build_object('v', case when v = 'p' then coalesce(img, '') else v end, 'img', img, 'pend', pend, 'block', block) from avatars where user_id = auth.uid()), '{"v":""}') $$;

create or replace function public.av_set(p_v text, p_img text default null) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); a avatars; begin
  if u is null then raise exception 'not_authenticated'; end if;
  if coalesce((select banned from profiles where id = u), false) then raise exception 'banned'; end if;
  if p_v is null or p_v !~ '^(|p|c:(trader|collector|regular|demanding|urgent|ignorant|menel):\d{1,6})$' then raise exception 'av_bad'; end if;
  insert into avatars(user_id) values (u) on conflict do nothing;
  select * into a from avatars where user_id = u for update;
  if a.at > now() - (case when p_img is null then interval '2 seconds' else interval '8 seconds' end) then raise exception 'av_fast'; end if;
  if p_v = 'p' then
    if a.block then raise exception 'av_block'; end if;
    if p_img is not null then
      if length(p_img) > 40000 or p_img !~ '^data:image/jpeg;base64,/9j/[A-Za-z0-9+/]+={0,2}$' then raise exception 'av_bad'; end if;
      update avatars set pend = p_img, at = now() where user_id = u;
    elsif a.img is null then raise exception 'av_bad';
    else update avatars set v = 'p', at = now() where user_id = u; end if;
  else update avatars set v = p_v, at = now() where user_id = u; end if;
  return av_me(); end $$;

-- avatary innych: po numerze konta albo po nicku z rankingu; zdjęcie tylko zatwierdzone
create or replace function public.av_many(p_ids uuid[] default '{}', p_nicks text[] default '{}') returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if coalesce(cardinality(p_ids), 0) + coalesce(cardinality(p_nicks), 0) > 80 then raise exception 'av_bad'; end if;
  return jsonb_build_object(
    'u', (select coalesce(jsonb_object_agg(a.user_id, case when a.v = 'p' then coalesce(a.img, '') else a.v end), '{}') from avatars a join profiles p on p.id = a.user_id where a.user_id = any(p_ids) and p.banned is not true),
    'n', (select coalesce(jsonb_object_agg(q.nick, q.v), '{}') from (select distinct on (p.nick) p.nick, case when a.v = 'p' then coalesce(a.img, '') else a.v end v from avatars a join profiles p on p.id = a.user_id where p.nick = any(p_nicks) and p.banned is not true order by p.nick, p.last_seen desc nulls last) q));
end $$;

create or replace function public.admin_avatars() returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); return jsonb_build_object(
    'pend', (select coalesce(jsonb_agg(jsonb_build_object('id', q.user_id, 'nick', adm_nick(q.user_id), 'img', q.pend, 'at', q.at) order by q.at), '[]') from (select * from avatars where pend is not null order by at limit 60) q),
    'img', (select coalesce(jsonb_object_agg(q.user_id, q.img), '{}') from (select user_id, img from avatars where v = 'p' and img is not null order by at desc limit 200) q),
    'block', (select coalesce(jsonb_agg(user_id), '[]') from avatars where block)); end $$;

create or replace function public.admin_avatar_set(p_user uuid, p_act text) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check();
  if p_act = 'ok' then update avatars set img = pend, v = 'p', pend = null where user_id = p_user and pend is not null;
  elsif p_act = 'no' then update avatars set pend = null where user_id = p_user;
  elsif p_act = 'del' then update avatars set img = null, pend = null, v = case when v = 'p' then '' else v end where user_id = p_user;
  elsif p_act = 'block' then insert into avatars(user_id, block) values (p_user, true) on conflict (user_id) do update set block = true, img = null, pend = null, v = case when avatars.v = 'p' then '' else avatars.v end;
  elsif p_act = 'unblock' then update avatars set block = false where user_id = p_user;
  else raise exception 'av_bad'; end if;
  perform adm_write(case p_act when 'ok' then 'Zatwierdzone zdjęcie' when 'no' then 'Odrzucone zdjęcie' when 'del' then 'Usunięte zdjęcie' when 'block' then 'Zakaz zdjęć' else 'Zdjęty zakaz zdjęć' end, adm_nick(p_user)); end $$;

revoke all on function public.av_me(), public.av_set(text, text), public.av_many(uuid[], text[]), public.admin_avatars(), public.admin_avatar_set(uuid, text) from public, anon, authenticated;
grant execute on function public.av_me(), public.av_set(text, text), public.av_many(uuid[], text[]), public.admin_avatars(), public.admin_avatar_set(uuid, text) to authenticated;
notify pgrst, 'reload schema';
select 'Gotowe! Avatary włączone.' as wynik;
