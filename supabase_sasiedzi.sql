-- LOMBIX: ulica lombardów (odwiedziny i polubienia) oraz zaproszenia znajomych.
-- Wklej całość w Supabase → SQL Editor → Run. Można uruchamiać wiele razy, nic nie kasuje.
-- Wymaga wcześniej wgranego supabase_admin.sql (nagrody przychodzą listem do skrzynki gracza).

do $$ begin
  if to_regprocedure('public.adm_check()') is null or to_regclass('public.adm_inbox') is null then
    raise exception 'Najpierw wgraj plik panelu administratora (supabase_admin.sql).';
  end if;
end $$;

-- ===== tabele =====
create table if not exists public.vis_shops (
  user_id uuid primary key,
  card jsonb not null default '{}',              -- wystrój, napis i poziom do pokazania na ulicy
  likes int not null default 0,
  visits int not null default 0,
  seen_likes int not null default 0,             -- ile polubień właściciel już widział
  closed boolean not null default false,         -- właściciel nie wpuszcza gości
  mute boolean not null default false,           -- administrator schował napis
  seen_at timestamptz not null default now());
create index if not exists vis_shops_likes on public.vis_shops(likes desc, seen_at desc);
create index if not exists vis_shops_seen on public.vis_shops(seen_at desc);
create table if not exists public.vis_likes (
  shop uuid not null, user_id uuid not null, at timestamptz not null default now(), primary key (shop, user_id));
create table if not exists public.vis_days (
  shop uuid not null, user_id uuid not null, day date not null default current_date, primary key (shop, user_id, day));
create table if not exists public.ref_codes (
  user_id uuid primary key, code text not null unique, created_at timestamptz not null default now());
create table if not exists public.ref_uses (
  user_id uuid primary key,                      -- zaproszony (każdy tylko raz)
  inviter uuid not null, at timestamptz not null default now(),
  paid_at timestamptz, gave boolean not null default false);  -- gave: czy zapraszający też dostał nagrodę
create index if not exists ref_uses_inviter on public.ref_uses(inviter);
do $$ declare t text; begin
  foreach t in array array['vis_shops', 'vis_likes', 'vis_days', 'ref_codes', 'ref_uses'] loop
    execute format('alter table public.%I enable row level security', t);   -- brak polityk: dostęp tylko przez funkcje
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- ===== pomocnicze (niedostępne dla graczy) =====
-- zapis gry solo; tabela znajdowana po kolumnach user_id i state
create or replace function public.vis_save(p_user uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text; s jsonb;
begin
  select c.table_name into t from information_schema.columns c join information_schema.columns k on k.table_schema = c.table_schema and k.table_name = c.table_name and k.column_name = 'user_id'
    where c.table_schema = 'public' and c.column_name = 'state' and c.data_type in ('jsonb', 'json') and c.table_name <> 'shops' order by (c.table_name like '%solo%') desc limit 1;
  if t is null then return null; end if;
  execute format('select to_jsonb(state) from public.%I where user_id = $1 limit 1', t) into s using p_user;
  return s;
end $$;

create or replace function public.vis_level(s jsonb) returns int language sql immutable as $$
  select case when s->>'level' ~ '^\d{1,4}$' then (s->>'level')::int else 0 end $$;

-- napis na neonie: dozwolone znaki, długość, bez wulgaryzmów i numerów telefonu; inaczej null
create or replace function public.vis_text(p text) returns text language plpgsql immutable as $$
declare t text := upper(btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g'))); n text; j text;
begin
  if char_length(t) not between 2 and 18 or t !~ '^[A-Z0-9ĄĆĘŁŃÓŚŹŻ &.!''-]+$' or t !~ '[A-ZĄĆĘŁŃÓŚŹŻ]' then return null; end if;
  if char_length(regexp_replace(t, '\D', '', 'g')) >= 7 then return null; end if;
  n := translate(t, 'ĄĆĘŁŃÓŚŹŻ013457!', 'ACELNOSZZOIEASTI');
  j := regexp_replace(n, '[^A-Z ]', '', 'g');
  j := regexp_replace(j, '(?<=\y[A-Z]) (?=[A-Z]\y)', '', 'g');   -- „K U R…” pisane z odstępami
  j := regexp_replace(j, '([A-Z])\1+', '\1', 'g');
  if j ~ '(KURW|KUREW|CHUJ|PIERDOL|PIERDAL|JEBA|JEBI|JEBN|ZJEB|WYJEB|PIZD|KUTAS|CWEL|DZIWK|SKURW|SZMAT|PEDAL|CZARNUCH|DEBIL|RUCHAN|FUCK|NIGER|NIGA|HITLER|PORN|SPERM|CIPK|CIPSK|ZYDOW|GWALT|PEDOFIL)'
    or j ~ '\y(HUJ|HUJE|SUKA|SUKI|DUPA|DUPY|CIPA|CIPY|SEX|SEKS|SHIT|HEIL|NAZI|JEB|JEBE|JEBAC|BITCH|FIUT|CYCKI)\y' then return null; end if;
  return t;
end $$;

-- co widać na ulicy: tylko wygląd, napis i poziom
create or replace function public.vis_card(p_user uuid, s jsonb) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v boolean := false; o jsonb := '{}'; k text;
begin
  if to_regclass('public.vips') is not null then
    begin execute 'select exists(select 1 from public.vips where user_id = $1 and (until is null or until > now()))' into v using p_user;
    exception when undefined_column then execute 'select exists(select 1 from public.vips where user_id = $1)' into v using p_user; end;
  end if;
  foreach k in array array['neon', 'wall', 'light', 'ctr', 'prop', 'cat', 'shape', 'sign'] loop
    if s#>>array['deco', 'on', k] ~ '^[a-z][0-9v]$' then o := o || jsonb_build_object(k, s#>>array['deco', 'on', k]); end if;
  end loop;
  return jsonb_build_object('on', o, 'txt', vis_text(s#>>'{deco,txt}'), 'lv', vis_level(s), 'vip', v,
    'day', case when s->>'day' ~ '^\d{1,6}$' then (s->>'day')::int else 1 end);
end $$;

create or replace function public.vis_row(v public.vis_shops) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('id', v.user_id, 'nick', coalesce((select nick from profiles where id = v.user_id), 'Gracz'), 'likes', v.likes, 'visits', v.visits,
    'card', case when v.mute then v.card - 'txt' else v.card end,
    'liked', exists(select 1 from vis_likes l where l.shop = v.user_id and l.user_id = auth.uid()), 'me', v.user_id = auth.uid()) $$;

-- ===== dla graczy =====
-- mój lombard: zapisuje obecny wygląd i zwraca liczniki
create or replace function public.vis_me(p_seen boolean default false, p_closed boolean default null) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); s jsonb; v vis_shops;
begin
  if u is null then raise exception 'no_auth'; end if;
  s := vis_save(u);
  if s is null then return jsonb_build_object('none', true); end if;
  insert into vis_shops(user_id, card) values (u, vis_card(u, s))
    on conflict (user_id) do update set card = excluded.card, seen_at = now(), closed = coalesce(p_closed, vis_shops.closed) returning * into v;
  if p_closed is not null and v.closed <> p_closed then update vis_shops set closed = p_closed where user_id = u returning * into v; end if;
  s := jsonb_build_object('fresh', greatest(0, v.likes - v.seen_likes), 'closed', v.closed) || vis_row(v);
  if p_seen then update vis_shops set seen_likes = likes where user_id = u; end if;
  return s;
end $$;

-- ulica: top = najwięcej polubień, new = ostatnio grający, liked = polubione przeze mnie
create or replace function public.vis_list(p_kind text default 'top', p_off int default 0) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(vis_row(q.v) order by q.n), '[]') from (
    select v, row_number() over (order by case when p_kind = 'top' then v.likes else 0 end desc, v.seen_at desc, v.user_id) n
    from vis_shops v join profiles p on p.id = v.user_id
    where not v.closed and p.banned is not true
      and (p_kind <> 'liked' or exists(select 1 from vis_likes l where l.shop = v.user_id and l.user_id = auth.uid()))
    order by 2 limit 24 offset least(greatest(coalesce(p_off, 0), 0), 2000)) q $$;

-- wejście do środka: po identyfikatorze albo po nicku z rankingu
create or replace function public.vis_open(p_user uuid default null, p_nick text default null) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); w uuid := p_user; s jsonb; v vis_shops; shelf jsonb;
begin
  if w is null and p_nick is not null then
    select p.id into w from profiles p left join vis_shops x on x.user_id = p.id where p.nick = p_nick and p.banned is not true order by x.seen_at desc nulls last limit 1;
  end if;
  if w is null or exists(select 1 from profiles where id = w and banned is true) then raise exception 'vis_none'; end if;
  s := vis_save(w);
  if s is null then raise exception 'vis_none'; end if;
  insert into vis_shops(user_id, card, seen_at) values (w, vis_card(w, s), now() - interval '1 day') on conflict (user_id) do update set card = excluded.card returning * into v;
  if v.closed and w is distinct from u then raise exception 'vis_closed'; end if;
  if u is not null and u <> w then
    insert into vis_days(shop, user_id) values (w, u) on conflict do nothing;
    if found then update vis_shops set visits = visits + 1 where user_id = w returning * into v; end if;
  end if;
  -- z półki tylko to, co widzi klient: bez ceny zakupu i bez informacji o podróbkach
  select coalesce(jsonb_agg(jsonb_build_object('uid', left(i->>'uid', 24), 'brand', left(i->>'brand', 40), 'model', left(i->>'model', 80), 'cat', left(i->>'cat', 20), 'ci', i->'ci', 'cond', i->'cond', 'tag', i->'tag') order by n), '[]') into shelf
    from jsonb_array_elements(case when jsonb_typeof(s->'shelf') = 'array' then s->'shelf' else '[]' end) with ordinality t(i, n) where n <= 12 and i->>'uid' ~ '^\w+$' and i->>'cat' ~ '^\w+$';
  return vis_row(v) || jsonb_build_object('shelf', shelf, 'items', case when jsonb_typeof(s->'shelf') = 'array' then jsonb_array_length(s->'shelf') else 0 end,
    'sold', s#>'{stats,sold}', 'jack', s#>'{stats,jackpots}');
end $$;

create or replace function public.vis_like(p_user uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); n int; onn boolean;
begin
  if u is null then raise exception 'no_auth'; end if;
  if p_user = u then raise exception 'vis_self'; end if;
  if exists(select 1 from profiles where id = u and banned is true) then raise exception 'vis_none'; end if;
  if vis_level(vis_save(u)) < 2 then raise exception 'vis_new'; end if;   -- żeby nie nabijać polubień pustymi kontami
  perform 1 from vis_shops where user_id = p_user and not closed for update;
  if not found then raise exception 'vis_none'; end if;
  delete from vis_likes where shop = p_user and user_id = u;
  onn := not found;
  if onn then insert into vis_likes(shop, user_id) values (p_user, u); end if;
  select count(*) into n from vis_likes where shop = p_user;
  update vis_shops set likes = n, seen_likes = least(seen_likes, n) where user_id = p_user;
  return jsonb_build_object('liked', onn, 'likes', n);
end $$;

-- administrator może schować komuś napis z neonu (wystrój zostaje)
create or replace function public.vis_mute(p_user uuid, p_on boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); update vis_shops set mute = p_on where user_id = p_user; perform adm_write(case when p_on then 'Schowany napis z neonu' else 'Przywrócony napis z neonu' end, adm_nick(p_user)); end $$;

-- ===== zaproszenia =====
-- nagroda: 3000 zł dla obu stron, gdy zaproszony dobije do 3. poziomu; zapraszający dostaje ją najwyżej 10 razy w 30 dni
create or replace function public.ref_settle(p_user uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r ref_uses; g boolean;
begin
  select * into r from ref_uses where user_id = p_user and paid_at is null for update;
  if not found or vis_level(vis_save(p_user)) < 3 then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('ref:' || r.inviter::text, 0));
  g := (select count(*) from ref_uses where inviter = r.inviter and gave and paid_at > now() - interval '30 days') < 10;
  update ref_uses set paid_at = now(), gave = g where user_id = p_user;
  insert into adm_inbox(user_id, title, body, money, expires_at) values (p_user, 'Nagroda za zaproszenie', 'Masz już 3. poziom! Tu jest Twoja premia za wejście z zaproszenia.', 3000, now() + interval '60 days');
  if g then insert into adm_inbox(user_id, title, body, money, expires_at) values (r.inviter, 'Znajomy się rozkręcił', adm_nick(p_user) || ' ma już 3. poziom. Dzięki, że go zaprosiłeś!', 3000, now() + interval '60 days'); end if;
end $$;

-- mój kod i lista zaproszonych; przy okazji wypłaca należne nagrody
create or replace function public.ref_me() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); c text; x uuid; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  if u is null then raise exception 'no_auth'; end if;
  select code into c from ref_codes where user_id = u;
  while c is null loop
    c := (select string_agg(substr(a, 1 + floor(random() * 32)::int, 1), '') from generate_series(1, 6));
    insert into ref_codes(user_id, code) values (u, c) on conflict do nothing;
    select code into c from ref_codes where user_id = u;
  end loop;
  perform ref_settle(u);
  for x in select user_id from ref_uses where inviter = u and paid_at is null order by at limit 30 loop perform ref_settle(x); end loop;
  return jsonb_build_object('code', c, 'prize', 3000, 'need', 3,
    'by', (select jsonb_build_object('nick', adm_nick(inviter), 'paid', paid_at is not null) from ref_uses where user_id = u),
    'left', greatest(0, 10 - (select count(*) from ref_uses where inviter = u and gave and paid_at > now() - interval '30 days')),
    'list', (select coalesce(jsonb_agg(jsonb_build_object('nick', adm_nick(q.user_id), 'lv', greatest(1, vis_level(vis_save(q.user_id))), 'paid', q.paid_at is not null, 'at', q.at) order by q.at desc), '[]')
      from (select * from ref_uses where inviter = u order by at desc limit 30) q));
end $$;

-- czyje to zaproszenie (także przed założeniem konta)
create or replace function public.ref_who(p_code text) returns text language sql stable security definer set search_path = public, pg_temp as $$
  select p.nick from ref_codes c join profiles p on p.id = c.user_id where c.code = upper(btrim(p_code)) and p.banned is not true $$;

create or replace function public.ref_use(p_code text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); w uuid; made timestamptz; same boolean := false;
begin
  if u is null then raise exception 'no_auth'; end if;
  perform pg_advisory_xact_lock(hashtextextended('refu:' || u::text, 0));
  if exists(select 1 from ref_uses where user_id = u) then raise exception 'ref_done'; end if;
  select c.user_id into w from ref_codes c join profiles p on p.id = c.user_id where c.code = upper(btrim(p_code)) and p.banned is not true;
  if w is null then raise exception 'ref_bad'; end if;
  if w = u then raise exception 'ref_self'; end if;
  select (to_jsonb(a)->>'created_at')::timestamptz into made from auth.users a where a.id = u;
  if vis_level(vis_save(u)) >= 3 or made < now() - interval '14 days' or exists(select 1 from ref_uses where user_id = w and inviter = u) then raise exception 'ref_old'; end if;
  if to_regclass('public.guard_devices') is not null then   -- drugie konto na tym samym urządzeniu
    execute 'select exists(select 1 from public.guard_devices a join public.guard_devices b on b.visitor = a.visitor where a.user_id = $1 and b.user_id = $2)' into same using u, w;
    if same then raise exception 'ref_self'; end if;
  end if;
  insert into ref_uses(user_id, inviter) values (u, w);
  return jsonb_build_object('nick', adm_nick(w));
end $$;

-- ===== uprawnienia =====
do $$ declare f text; begin
  foreach f in array array['vis_save(uuid)', 'vis_level(jsonb)', 'vis_text(text)', 'vis_card(uuid, jsonb)', 'vis_row(public.vis_shops)', 'ref_settle(uuid)',
    'vis_me(boolean, boolean)', 'vis_list(text, int)', 'vis_open(uuid, text)', 'vis_like(uuid)', 'vis_mute(uuid, boolean)', 'ref_me()', 'ref_who(text)', 'ref_use(text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
  end loop;
  foreach f in array array['vis_me(boolean, boolean)', 'vis_like(uuid)', 'vis_mute(uuid, boolean)', 'ref_me()', 'ref_use(text)'] loop
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
  foreach f in array array['vis_list(text, int)', 'vis_open(uuid, text)', 'ref_who(text)'] loop
    execute 'grant execute on function public.' || f || ' to anon, authenticated';
  end loop;
end $$;

notify pgrst, 'reload schema';
select 'Gotowe! Ulica lombardów i zaproszenia działają.' as wynik;
