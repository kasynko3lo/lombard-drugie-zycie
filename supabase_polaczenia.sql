-- Lombix, połączenia: kto, z jakiego urządzenia i skąd wchodzi do gry. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje z zapisów graczy. Można wkleić ponownie.
-- Prywatność: pełny adres IP nie jest nigdzie zapisywany. Zostaje jego początek (np. 83.21.x.x) i skrót do porównywania sieci.
-- Wpisy starsze niż 30 dni kasują się same, a po usunięciu konta znikają od razu.

do $$ begin if to_regprocedure('public.adm_check()') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if; end $$;

create table if not exists public.conn_key (id int primary key default 1 check (id = 1), k text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''));
insert into public.conn_key(id) values (1) on conflict do nothing;
create table if not exists public.conn_log (
  id bigint generated always as identity primary key,
  visitor text not null, user_id uuid references auth.users(id) on delete cascade, net text not null, ip text not null default '',
  cc text not null default '', city text not null default '', region text not null default '', isp text not null default '',
  ua text not null default '', info jsonb not null default '{}', hits int not null default 1,
  first_at timestamptz not null default now(), last_at timestamptz not null default now());
create unique index if not exists conn_log_one on public.conn_log(visitor, net, coalesce(user_id, '00000000-0000-0000-0000-000000000000'::uuid));
create index if not exists conn_log_last on public.conn_log(last_at desc);
create index if not exists conn_log_net on public.conn_log(net, first_at);
create index if not exists conn_log_user on public.conn_log(user_id);
alter table public.conn_key enable row level security; alter table public.conn_log enable row level security;
revoke all on public.conn_key, public.conn_log from public, anon, authenticated;

-- gra zgłasza się raz przy wejściu i co kilka minut; adres i przeglądarkę odczytuje sama baza, więc gracz ich nie podmieni
create or replace function public.conn_ping(p_visitor text, p_info jsonb default '{}') returns boolean language plpgsql security definer set search_path = public, pg_temp as
$$ declare h jsonb; raw text; a inet; n text; m text; u uuid := auth.uid(); i jsonb := case when jsonb_typeof(p_info) = 'object' then p_info else '{}'::jsonb end;
begin
  if p_visitor is null or p_visitor !~ '^[A-Za-z0-9_-]{4,40}$' then return false; end if;
  begin h := nullif(current_setting('request.headers', true), '')::jsonb; exception when others then h := null; end; h := coalesce(h, '{}');
  raw := trim(coalesce(nullif(h->>'cf-connecting-ip', ''), split_part(coalesce(h->>'x-forwarded-for', ''), ',', 1), ''));
  begin a := raw::inet; exception when others then a := null; end;
  if a is null then n := '?'; m := '';
  elsif family(a) = 4 then n := host(a); m := split_part(host(a), '.', 1) || '.' || split_part(host(a), '.', 2) || '.x.x';
  else n := host(network(set_masklen(a, 64))); m := split_part(host(a), ':', 1) || ':' || split_part(host(a), ':', 2) || ':…'; end if;
  n := left(encode(sha256(convert_to((select k from conn_key where id = 1) || n, 'UTF8')), 'hex'), 14);
  update conn_log set hits = hits + case when last_at < now() - interval '10 minutes' or (i->>'s') = '1' then 1 else 0 end, last_at = now(), ip = m, ua = left(coalesce(h->>'user-agent', ''), 400),
      cc = coalesce(nullif(conn_t(i, 'cc', 2), ''), cc), city = coalesce(nullif(conn_t(i, 'city', 60), ''), city), region = coalesce(nullif(conn_t(i, 'region', 60), ''), region), isp = coalesce(nullif(conn_t(i, 'isp', 60), ''), isp),
      info = info || jsonb_build_object('model', conn_t(i, 'model', 40), 'app', conn_t(i, 'app', 1), 't', conn_t(i, 't', 1), 'w', conn_t(i, 'w', 9), 'host', conn_t(i, 'host', 40))
    where visitor = p_visitor and net = n and user_id is not distinct from u;
  if found then return true; end if;
  if (select count(*) from conn_log where net = n and first_at > now() - interval '1 day') >= 300 then return false; end if;
  insert into conn_log(visitor, user_id, net, ip, cc, city, region, isp, ua, info)
    values (p_visitor, u, n, m, coalesce(nullif(conn_t(i, 'cc', 2), ''), left(coalesce(h->>'cf-ipcountry', ''), 2)), conn_t(i, 'city', 60), conn_t(i, 'region', 60), conn_t(i, 'isp', 60), left(coalesce(h->>'user-agent', ''), 400),
      jsonb_build_object('model', conn_t(i, 'model', 40), 'app', conn_t(i, 'app', 1), 't', conn_t(i, 't', 1), 'w', conn_t(i, 'w', 9), 'host', conn_t(i, 'host', 40)))
    on conflict do nothing;
  if random() < .03 then delete from conn_log where last_at < now() - interval '30 days'; end if;
  return true; end $$;
create or replace function public.conn_t(i jsonb, k text, n int) returns text language sql immutable set search_path = public, pg_temp as
$$ select left(regexp_replace(coalesce(i->>k, ''), '[<>"''`&\\[:cntrl:]]', '', 'g'), n) $$;

create or replace function public.admin_conn(p_days int default 1) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); delete from conn_log where last_at < now() - interval '30 days';
  return jsonb_build_object('me', auth.uid(), 'rows', (select coalesce(jsonb_agg(to_jsonb(q) order by q.last_at desc), '[]') from (
    select c.visitor, c.user_id, p.nick, coalesce(p.banned, false) banned, c.net, c.ip, c.cc, c.city, c.region, c.isp, c.ua, c.info, c.hits, c.first_at, c.last_at
    from conn_log c left join profiles p on p.id = c.user_id where c.last_at > now() - make_interval(days => least(30, greatest(1, p_days))) order by c.last_at desc limit 2000) q)); end $$;

revoke all on function public.conn_ping(text, jsonb), public.conn_t(jsonb, text, int), public.admin_conn(int) from public, anon, authenticated;
grant execute on function public.conn_ping(text, jsonb) to anon, authenticated;
grant execute on function public.admin_conn(int) to authenticated;
notify pgrst, 'reload schema';
select 'Gotowe! Połączenia zapisują się od teraz.' as wynik;
