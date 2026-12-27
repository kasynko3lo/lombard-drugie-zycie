-- Lombix: handel między graczami (kupno, wymiana, dopłata). Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje. Można wkleić ponownie.
-- Jak to działa: serwer sam bierze rzecz z zapisu sprzedawcy i trzyma ją u siebie, aż ktoś ją kupi albo oferta wróci.
-- Każda zmiana (rzecz, pieniądze) idzie do skrytki gracza z numerem. Gra odbiera ją raz, nawet gdy zerwie internet.

do $$ begin
  if to_regprocedure('public.vis_save(uuid)') is null then raise exception 'Najpierw musi być wgrany plik supabase_sasiedzi.sql.'; end if;
  if to_regprocedure('public.pe_solo_table()') is null then raise exception 'Najpierw musi być wgrany plik supabase_gracz.sql.'; end if;
end $$;

create table if not exists public.tr_offers (
  id bigint generated always as identity primary key,
  seller uuid not null references auth.users(id) on delete cascade,
  uid text not null, item jsonb not null, price numeric not null check (price > 0),
  state text not null default 'open' check (state in ('open', 'sold', 'back')),
  buyer uuid references auth.users(id) on delete set null,
  at timestamptz not null default now(), ends timestamptz not null default now() + interval '3 days', done_at timestamptz);
create index if not exists tr_offers_open on public.tr_offers(at desc) where state = 'open';
create index if not exists tr_offers_seller on public.tr_offers(seller, id desc);
create table if not exists public.tr_bids (
  id bigint generated always as identity primary key,
  offer bigint not null references public.tr_offers(id) on delete cascade,
  who uuid not null references auth.users(id) on delete cascade,
  uid text, item jsonb, cash numeric not null default 0 check (cash >= 0),
  state text not null default 'open' check (state in ('open', 'yes', 'no', 'back')),
  at timestamptz not null default now());
create unique index if not exists tr_bids_one on public.tr_bids(offer, who) where state = 'open';
create index if not exists tr_bids_who on public.tr_bids(who, id desc);
create table if not exists public.tr_box (               -- skrytka: co gra ma dopisać graczowi
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null, money numeric not null default 0, item jsonb, info jsonb not null default '{}',
  at timestamptz not null default now(), done_at timestamptz);
create index if not exists tr_box_wait on public.tr_box(user_id, id) where done_at is null;
create table if not exists public.tr_gone (              -- rzeczy, których gracz już nie ma: nie wrócą ze starego zapisu
  user_id uuid not null references auth.users(id) on delete cascade, uid text not null, primary key (user_id, uid));
do $$ declare t text; begin
  foreach t in array array['tr_offers', 'tr_bids', 'tr_box', 'tr_gone'] loop
    execute format('alter table public.%I enable row level security', t);   -- brak polityk: dostęp tylko przez funkcje
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- ===== pomocnicze (niedostępne dla graczy) =====
create or replace function public.tr_num(j jsonb, lo numeric, hi numeric, d numeric) returns numeric language sql immutable set search_path = public, pg_temp as
$$ select least(hi, greatest(lo, case when jsonb_typeof(j) = 'number' then (j #>> '{}')::numeric else d end)) $$;

-- kto może handlować; zwraca jego zapis gry
create or replace function public.tr_who(p_user uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare s jsonb; begin
  if p_user is null then raise exception 'no_auth'; end if;
  if exists (select 1 from profiles where id = p_user and banned is true) then raise exception 'tr_ban'; end if;
  s := vis_save(p_user); if s is null or vis_level(s) < 3 then raise exception 'tr_level'; end if;
  return s; end $$;

-- rzecz z półki gracza, przepisana pole po polu (bez ceny zakupu); podróbek i kradzionych nie przyjmujemy
create or replace function public.tr_item(s jsonb, p_user uuid, p_uid text) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare i jsonb; begin
  if p_uid is null or p_uid !~ '^\w{2,40}$' or exists (select 1 from tr_gone where user_id = p_user and uid = p_uid) then raise exception 'tr_noitem'; end if;
  select x into i from jsonb_array_elements(case when jsonb_typeof(s->'shelf') = 'array' then s->'shelf' else '[]' end) x where x->>'uid' = p_uid limit 1;
  if i is null or coalesce(i->>'cat', '') !~ '^\w{2,20}$' or coalesce(i->>'model', '') = '' or tr_num(i->'base', 0, 1e9, 0) < 1 then raise exception 'tr_noitem'; end if;
  if i->'fake' = 'true' or i->'stolen' = 'true' then raise exception 'tr_fake'; end if;
  return jsonb_strip_nulls(jsonb_build_object('uid', p_uid, 'cat', i->>'cat', 'brand', left(i->>'brand', 40), 'model', left(i->>'model', 80), 'rar', tr_num(i->'rar', 0, 5, 0), 'base', tr_num(i->'base', 1, 1e8, 1),
    'cond', tr_num(i->'cond', 1, 100, 50), 'ci', tr_num(i->'ci', 0, 99, 0), 'var', tr_num(i->'var', .8, 1.2, 1), 'cert', case when i->'cert' in ('true', '1') then true end,
    'flaw', case when jsonb_typeof(i->'flaw') = 'object' then jsonb_build_object('n', left(i#>>'{flaw,n}', 60), 'mult', tr_num(i#>'{flaw,mult}', .1, 1, .7)) end,
    'gem', case when jsonb_typeof(i->'gem') = 'object' then jsonb_build_object('n', left(i#>>'{gem,n}', 60), 'mult', tr_num(i#>'{gem,mult}', 1, 2.1, 1.2)) end)); end $$;

-- ile gracz ma naprawdę do wydania: kasa z zapisu minus to, co już zapłacił, a gra jeszcze nie odjęła
create or replace function public.tr_cash(s jsonb, p_user uuid) returns numeric language sql stable security definer set search_path = public, pg_temp as
$$ select tr_num(s->'money', 0, 1e12, 0) + coalesce((select sum(money) from tr_box where user_id = p_user and done_at is null and money < 0 and not (case when jsonb_typeof(s->'trk') = 'array' then s->'trk' else '[]' end @> to_jsonb(id))), 0) $$;

create or replace function public.tr_put_box(p_user uuid, p_kind text, p_money numeric, p_item jsonb, p_info jsonb) returns void language sql security definer set search_path = public, pg_temp as
$$ insert into tr_box(user_id, kind, money, item, info) values (p_user, p_kind, round(p_money), p_item, coalesce(p_info, '{}')) $$;

create or replace function public.tr_name(i jsonb) returns text language sql immutable set search_path = public, pg_temp as $$ select btrim(coalesce(i->>'brand', '') || ' ' || coalesce(i->>'model', '')) $$;

-- zwrot propozycji: rzecz i dopłata wracają w całości
create or replace function public.tr_bid_back(b public.tr_bids, p_state text) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin
  update tr_bids set state = p_state where id = b.id and state = 'open'; if not found then return; end if;
  if b.uid is not null then delete from tr_gone where user_id = b.who and uid = b.uid; end if;
  perform tr_put_box(b.who, 'bid_back', b.cash, b.item, jsonb_build_object('why', p_state, 'for', (select tr_name(item) from tr_offers where id = b.offer))); end $$;

create or replace function public.tr_offer_back(o public.tr_offers, p_why text) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare b tr_bids; begin
  update tr_offers set state = 'back', done_at = now() where id = o.id and state = 'open'; if not found then return; end if;
  for b in select * from tr_bids where offer = o.id and state = 'open' for update loop perform tr_bid_back(b, 'no'); end loop;
  delete from tr_gone where user_id = o.seller and uid = o.uid;
  perform tr_put_box(o.seller, 'back', 0, o.item, jsonb_build_object('why', p_why)); end $$;

create or replace function public.tr_tidy() returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare o tr_offers; begin
  for o in select * from tr_offers where state = 'open' and ends < now() order by ends limit 20 for update skip locked loop perform tr_offer_back(o, 'time'); end loop;
  if random() < .01 then delete from tr_box where done_at < now() - interval '30 days'; end if; end $$;

-- sprzedawca kasuje konto: propozycje innych graczy wracają do nich
create or replace function public.tr_offer_del() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare b tr_bids; begin
  if old.state = 'open' then for b in select * from tr_bids where offer = old.id and state = 'open' loop
    begin if exists (select 1 from auth.users where id = b.who) then perform tr_bid_back(b, 'no'); end if; exception when foreign_key_violation then null; end; end loop; end if;
  return old; end $$;
drop trigger if exists tr_offer_del on public.tr_offers; create trigger tr_offer_del before delete on public.tr_offers for each row execute function public.tr_offer_del();

create or replace function public.tr_limits(a uuid, b uuid) returns void language plpgsql stable security definer set search_path = public, pg_temp as
$$ begin   -- żeby nikt nie przelewał kasy z drugiego konta
  if (select count(*) from tr_offers where buyer = a and state = 'sold' and done_at > now() - interval '1 day') >= 15 then raise exception 'tr_day'; end if;
  if (select count(*) from tr_offers where state = 'sold' and done_at > now() - interval '1 day' and ((seller = a and buyer = b) or (seller = b and buyer = a))) >= 4 then raise exception 'tr_pair'; end if; end $$;

-- ===== gracz =====
create or replace function public.tr_put(p_uid text, p_price numeric) returns bigint language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); s jsonb; i jsonb; n bigint; p numeric := round(p_price); begin
  perform pg_advisory_xact_lock(hashtext('tr' || u)); s := tr_who(u); i := tr_item(s, u, p_uid);
  if (select count(*) from tr_offers where seller = u and state = 'open') >= 6 then raise exception 'tr_many'; end if;
  if (select count(*) from tr_offers where seller = u and at > now() - interval '1 day') >= 30 then raise exception 'tr_day'; end if;
  if p is null or p < greatest(1, (i->>'base')::numeric * .05) or p > (i->>'base')::numeric * 4 then raise exception 'tr_price'; end if;
  insert into tr_gone values (u, p_uid);
  insert into tr_offers(seller, uid, item, price) values (u, p_uid, i, p) returning id into n;
  return n; end $$;

create or replace function public.tr_unput(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare o tr_offers; begin
  select * into o from tr_offers where id = p_id and seller = auth.uid() and state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  perform tr_offer_back(o, 'me'); end $$;

create or replace function public.tr_buy(p_id bigint, p_price numeric) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); s jsonb; o tr_offers; b tr_bids; begin
  perform pg_advisory_xact_lock(hashtext('tr' || u)); s := tr_who(u);
  select * into o from tr_offers where id = p_id and state = 'open' and ends > now() for update; if not found then raise exception 'tr_gone'; end if;
  if o.seller = u then raise exception 'tr_self'; end if; if o.price <> p_price then raise exception 'tr_gone'; end if;
  perform tr_limits(u, o.seller); if tr_cash(s, u) < o.price then raise exception 'tr_poor'; end if;
  update tr_offers set state = 'sold', buyer = u, done_at = now() where id = o.id;
  for b in select * from tr_bids where offer = o.id and state = 'open' for update loop perform tr_bid_back(b, case when b.who = u then 'back' else 'no' end); end loop;
  perform tr_put_box(u, 'buy', -o.price, o.item || jsonb_build_object('uid', 'h' || o.id), jsonb_build_object('nick', adm_nick(o.seller), 'price', o.price));
  perform tr_put_box(o.seller, 'sold', o.price - floor(o.price * .05), null, jsonb_build_object('nick', adm_nick(u), 'price', o.price, 'was', o.item)); end $$;

create or replace function public.tr_bid(p_id bigint, p_uid text default null, p_cash numeric default 0) returns bigint language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); s jsonb; o tr_offers; i jsonb; c numeric := round(coalesce(p_cash, 0)); n bigint; begin
  perform pg_advisory_xact_lock(hashtext('tr' || u)); s := tr_who(u);
  select * into o from tr_offers where id = p_id and state = 'open' and ends > now() for update; if not found then raise exception 'tr_gone'; end if;
  if o.seller = u then raise exception 'tr_self'; end if;
  if exists (select 1 from tr_bids where offer = p_id and who = u and state = 'open') then raise exception 'tr_twice'; end if;
  if (select count(*) from tr_bids where who = u and state = 'open') >= 6 or (select count(*) from tr_bids where offer = p_id and state = 'open') >= 12 then raise exception 'tr_bids'; end if;
  if (select count(*) from tr_bids where who = u and at > now() - interval '1 day') >= 40 then raise exception 'tr_day'; end if;
  perform tr_limits(u, o.seller);
  if p_uid is not null then i := tr_item(s, u, p_uid); end if;
  if c < 0 or c > (o.item->>'base')::numeric * 4 or (i is null and c < greatest(1, (o.item->>'base')::numeric * .05)) then raise exception 'tr_price'; end if;
  if c > 0 and tr_cash(s, u) < c then raise exception 'tr_poor'; end if;
  if i is not null then insert into tr_gone values (u, p_uid); end if;
  insert into tr_bids(offer, who, uid, item, cash) values (p_id, u, p_uid, i, c) returning id into n;
  if c > 0 then perform tr_put_box(u, 'bid', -c, null, '{}'); end if;
  return n; end $$;

create or replace function public.tr_unbid(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare b tr_bids; begin
  perform 1 from tr_offers where id = (select offer from tr_bids where id = p_id and who = auth.uid()) for update;
  select * into b from tr_bids where id = p_id and who = auth.uid() and state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  perform tr_bid_back(b, 'back'); end $$;

create or replace function public.tr_answer(p_id bigint, p_yes boolean) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); o tr_offers; b tr_bids; q tr_bids; begin
  perform tr_who(u);
  select f.* into o from tr_offers f where f.id = (select offer from tr_bids where id = p_id) and f.seller = u and f.state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  select * into b from tr_bids where id = p_id and state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  if not coalesce(p_yes, false) then perform tr_bid_back(b, 'no'); return; end if;
  perform tr_limits(b.who, u);
  update tr_bids set state = 'yes' where id = b.id; update tr_offers set state = 'sold', buyer = b.who, done_at = now() where id = o.id;
  for q in select * from tr_bids where offer = o.id and state = 'open' for update loop perform tr_bid_back(q, 'no'); end loop;
  perform tr_put_box(b.who, 'swap', 0, o.item || jsonb_build_object('uid', 'h' || o.id), jsonb_build_object('nick', adm_nick(u), 'was', b.item, 'cash', b.cash));
  perform tr_put_box(u, 'swapped', b.cash - floor(b.cash * .05), case when b.item is not null then b.item || jsonb_build_object('uid', 'w' || b.id) end, jsonb_build_object('nick', adm_nick(b.who), 'was', o.item, 'cash', b.cash)); end $$;

create or replace function public.tr_list(p_sort text default 'new', p_cat text default null, p_off int default 0) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); begin if u is null then raise exception 'no_auth'; end if; perform tr_tidy();
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'who', q.seller, 'nick', adm_nick(q.seller), 'item', q.item, 'price', q.price, 'at', q.at, 'ends', q.ends,
      'bids', (select count(*) from tr_bids b where b.offer = q.id and b.state = 'open'), 'mine', (select b.id from tr_bids b where b.offer = q.id and b.state = 'open' and b.who = u)) order by q.n), '[]')
    from (select o.*, row_number() over (order by case when p_sort = 'cheap' then o.price end, case when p_sort = 'rare' then (o.item->>'rar')::numeric end desc nulls last, o.id desc) n
      from tr_offers o join profiles p on p.id = o.seller where o.state = 'open' and o.ends > now() and o.seller <> u and p.banned is not true and (p_cat is null or o.item->>'cat' = p_cat)
      order by n limit 24 offset least(greatest(coalesce(p_off, 0), 0), 2000)) q); end $$;

create or replace function public.tr_me() returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); begin if u is null then raise exception 'no_auth'; end if; perform tr_tidy();
  return jsonb_build_object(
    'offers', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'item', o.item, 'price', o.price, 'ends', o.ends, 'bids', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'who', b.who, 'nick', adm_nick(b.who), 'item', b.item, 'cash', b.cash) order by b.id), '[]') from tr_bids b where b.offer = o.id and b.state = 'open')) order by o.id desc), '[]') from tr_offers o where o.seller = u and o.state = 'open'),
    'bids', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'offer', b.offer, 'item', b.item, 'cash', b.cash, 'for', o.item, 'nick', adm_nick(o.seller)) order by b.id desc), '[]') from tr_bids b join tr_offers o on o.id = b.offer where b.who = u and b.state = 'open'),
    'box', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'money', money, 'item', item, 'info', info) order by id), '[]') from (select * from tr_box where user_id = u and done_at is null order by id limit 40) x),
    'gone', (select coalesce(jsonb_agg(uid), '[]') from (select uid from tr_gone where user_id = u limit 3000) g)); end $$;

-- ===== zapis gry: oddane rzeczy nie wracają, odebrane skrytki są odhaczane =====
create or replace function public.tr_strip() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); u uuid; k jsonb; begin
  begin u := (j->>'user_id')::uuid;
    if jsonb_typeof(j#>'{state,shelf}') = 'array' and exists (select 1 from tr_gone where user_id = u) then
      select coalesce(jsonb_agg(x order by n), '[]') into k from jsonb_array_elements(j#>'{state,shelf}') with ordinality t(x, n) where not exists (select 1 from tr_gone g where g.user_id = u and g.uid = x->>'uid');
      if jsonb_array_length(k) <> jsonb_array_length(j#>'{state,shelf}') then new := jsonb_populate_record(new, jsonb_build_object('state', jsonb_set(j->'state', '{shelf}', k))); end if;
    end if;
  exception when others then raise warning 'handel: %', sqlerrm; end; return new; end $$;
create or replace function public.tr_done() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); u uuid; m numeric; begin
  begin if jsonb_typeof(j#>'{state,trk}') is distinct from 'array' then return null; end if; u := (j->>'user_id')::uuid;
    with d as (update tr_box set done_at = now() where user_id = u and done_at is null and j#>'{state,trk}' @> to_jsonb(id) returning money) select sum(money) into m from d;
    -- Guard: pieniądze z handlu mają źródło, więc nie są podejrzane
    if coalesce(m, 0) <> 0 and to_regclass('public.guard_last') is not null then execute 'update public.guard_last set other = coalesce(other, 0) + $2, stock = coalesce(stock, 0) + greatest($2, 0) where key = $1' using 'u:' || u, m; end if;
  exception when others then raise warning 'handel: %', sqlerrm; end; return null; end $$;
do $$ declare t text := public.pe_solo_table(); begin
  if t is null then raise exception 'Nie znalazłem tabeli z zapisami solo.'; end if;
  execute format('drop trigger if exists tr_strip on public.%I', t); execute format('create trigger tr_strip before insert or update on public.%I for each row execute function public.tr_strip()', t);
  execute format('drop trigger if exists b_tr_done on public.%I', t); execute format('create trigger b_tr_done after insert or update on public.%I for each row execute function public.tr_done()', t);   -- alfabetycznie przed guard_solo
end $$;

-- ===== uprawnienia =====
do $$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname nm from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('tr_num', 'tr_who', 'tr_item', 'tr_cash', 'tr_put_box', 'tr_name', 'tr_bid_back', 'tr_offer_back', 'tr_tidy', 'tr_offer_del', 'tr_limits', 'tr_strip', 'tr_done', 'tr_put', 'tr_unput', 'tr_buy', 'tr_bid', 'tr_unbid', 'tr_answer', 'tr_list', 'tr_me') loop
    execute 'revoke all on function ' || f.sig || ' from public, anon, authenticated';
    if f.nm in ('tr_put', 'tr_unput', 'tr_buy', 'tr_bid', 'tr_unbid', 'tr_answer', 'tr_list', 'tr_me') then execute 'grant execute on function ' || f.sig || ' to authenticated'; end if;
  end loop;
end $$;
notify pgrst, 'reload schema';
select 'Gotowe! Handel między graczami działa.' as wynik;
