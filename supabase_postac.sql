-- LOMBIX: jedna postać w całej grze i lepszy handel z graczami.
-- Wklej całość w Supabase → SQL Editor → Run. Można uruchamiać wiele razy, nic nie kasuje.
-- Wymaga wcześniej wgranych plików: supabase_avatary.sql, supabase_sasiedzi.sql, supabase_handel.sql.

do $$ begin
  if to_regprocedure('public.av_set(text,text,text)') is null then raise exception 'Najpierw wgraj plik supabase_avatary.sql.'; end if;
  if to_regprocedure('public.vis_card(uuid,jsonb)') is null then raise exception 'Najpierw wgraj plik supabase_sasiedzi.sql.'; end if;
  if to_regprocedure('public.tr_answer(bigint,boolean)') is null then raise exception 'Najpierw wgraj plik supabase_handel.sql.'; end if;
end $$;

-- ===== postać z szafy: tylko bezpieczny napis z ustawieniami wyglądu =====
create or replace function public.skin_txt(s jsonb) returns text language sql immutable set search_path = public, pg_temp as
$$ select case when s#>>'{zsz,on}' ~ '^[a-z0-9]{0,4}(\.[a-z0-9]{0,4}){9}$' then s#>>'{zsz,on}' end $$;

create or replace function public.skin_of(p_user uuid) returns text language plpgsql stable security definer set search_path = public, pg_temp as
$$ begin if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if exists (select 1 from profiles where id = p_user and banned is true) then return null; end if;
  return skin_txt(vis_save(p_user)); end $$;

-- avatar może być postacią z szafy: 's:wygląd:numer'
create or replace function public.av_set(p_v text, p_img text default null, p_gif text default null) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); a avatars; begin
  if u is null then raise exception 'not_authenticated'; end if;
  if coalesce((select banned from profiles where id = u), false) then raise exception 'banned'; end if;
  if p_v is null or p_v !~ '^(|p|c:(trader|collector|regular|demanding|urgent|ignorant|menel):\d{1,6}|s:[a-z0-9]{0,4}(\.[a-z0-9]{0,4}){9}:\d{1,2})$' then raise exception 'av_bad'; end if;
  insert into avatars(user_id) values (u) on conflict do nothing;
  select * into a from avatars where user_id = u for update;
  if a.at > now() - (case when p_img is null then interval '2 seconds' else interval '8 seconds' end) then raise exception 'av_fast'; end if;
  if p_v = 'p' then
    if a.block then raise exception 'av_block'; end if;
    if p_img is not null then
      if length(p_img) > 40000 or p_img !~ '^data:image/jpeg;base64,/9j/[A-Za-z0-9+/]+={0,2}$' then raise exception 'av_bad'; end if;
      if p_gif is not null then
        if not av_vip(u) then raise exception 'av_vip'; end if;
        if length(p_gif) > 420000 or p_gif !~ '^data:image/gif;base64,R0lGOD[A-Za-z0-9+/]+={0,2}$' then raise exception 'av_bad'; end if;
      end if;
      update avatars set pend = p_img, pgif = p_gif, at = now() where user_id = u;
    elsif a.img is null then raise exception 'av_bad';
    else update avatars set v = 'p', at = now() where user_id = u; end if;
  else update avatars set v = p_v, at = now() where user_id = u; end if;
  return av_me(); end $$;

-- ulica lombardów: za ladą stoi postać właściciela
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
  return jsonb_build_object('on', o, 'txt', vis_text(s#>>'{deco,txt}'), 'lv', vis_level(s), 'vip', v, 'fit', skin_txt(s),
    'day', case when s->>'day' ~ '^\d{1,6}$' then (s->>'day')::int else 1 end);
end $$;

-- ===== handel: zmiana ceny, kontra i szukanie po nazwie =====
alter table public.tr_offers add column if not exists was numeric;        -- cena przed obniżką
alter table public.tr_offers add column if not exists priced_at timestamptz;
alter table public.tr_bids add column if not exists ask numeric;          -- kontra: tyle gotówki chce sprzedający

create or replace function public.tr_price(p_id bigint, p_price numeric) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); o tr_offers; p numeric := round(p_price); begin
  perform tr_who(u); select * into o from tr_offers where id = p_id and seller = u and state = 'open' and ends > now() for update; if not found then raise exception 'tr_gone'; end if;
  if o.priced_at > now() - interval '20 seconds' then raise exception 'tr_slow'; end if;
  if p is null or p < greatest(1, (o.item->>'base')::numeric * .05) or p > (o.item->>'base')::numeric * 4 then raise exception 'tr_price'; end if;
  update tr_offers set price = p, was = case when p < o.price then greatest(coalesce(case when was > p then was end, o.price), o.price) end, priced_at = now() where id = o.id; end $$;

-- dobicie targu: wspólne dla zgody sprzedającego i zgody na kontrę
create or replace function public.tr_close(o public.tr_offers, b public.tr_bids) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare q tr_bids; begin
  update tr_bids set state = 'yes', cash = b.cash, ask = null where id = b.id; update tr_offers set state = 'sold', buyer = b.who, done_at = now() where id = o.id;
  for q in select * from tr_bids where offer = o.id and state = 'open' for update loop perform tr_bid_back(q, 'no'); end loop;
  perform tr_put_box(b.who, 'swap', 0, o.item || jsonb_build_object('uid', 'h' || o.id), jsonb_build_object('nick', adm_nick(o.seller), 'was', b.item, 'cash', b.cash));
  perform tr_put_box(o.seller, 'swapped', b.cash - floor(b.cash * .05), case when b.item is not null then b.item || jsonb_build_object('uid', 'w' || b.id) end, jsonb_build_object('nick', adm_nick(b.who), 'was', o.item, 'cash', b.cash)); end $$;

create or replace function public.tr_answer(p_id bigint, p_yes boolean) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); o tr_offers; b tr_bids; begin
  perform tr_who(u);
  select f.* into o from tr_offers f where f.id = (select offer from tr_bids where id = p_id) and f.seller = u and f.state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  select * into b from tr_bids where id = p_id and state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  if not coalesce(p_yes, false) then perform tr_bid_back(b, 'no'); return; end if;
  perform tr_limits(b.who, u); perform tr_close(o, b); end $$;

-- kontra: „dorzuć jeszcze trochę” (p_cash = cała gotówka, jaką chce sprzedający)
create or replace function public.tr_ask(p_id bigint, p_cash numeric) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); o tr_offers; b tr_bids; c numeric := round(p_cash); begin
  perform tr_who(u);
  select f.* into o from tr_offers f where f.id = (select offer from tr_bids where id = p_id) and f.seller = u and f.state = 'open' and f.ends > now() for update; if not found then raise exception 'tr_gone'; end if;
  select * into b from tr_bids where id = p_id and state = 'open' for update; if not found then raise exception 'tr_gone'; end if;
  if c is null or c <= b.cash or c > (o.item->>'base')::numeric * 4 then raise exception 'tr_price'; end if;
  update tr_bids set ask = c where id = b.id; end $$;

-- zgoda na kontrę: dopłata i od razu dobity targ
create or replace function public.tr_more(p_id bigint, p_cash numeric) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); s jsonb; o tr_offers; b tr_bids; d numeric; begin
  perform pg_advisory_xact_lock(hashtext('tr' || u)); s := tr_who(u);
  select f.* into o from tr_offers f where f.id = (select offer from tr_bids where id = p_id and who = u) and f.state = 'open' and f.ends > now() for update; if not found then raise exception 'tr_gone'; end if;
  select * into b from tr_bids where id = p_id and who = u and state = 'open' for update; if not found or b.ask is null or b.ask <> round(p_cash) then raise exception 'tr_gone'; end if;
  perform tr_who(o.seller); perform tr_limits(u, o.seller); d := b.ask - b.cash; if tr_cash(s, u) < d then raise exception 'tr_poor'; end if;
  perform tr_put_box(u, 'bid', -d, null, '{}'); b.cash := b.ask; perform tr_close(o, b); end $$;

create or replace function public.tr_find(p_q text default null, p_sort text default 'new', p_cat text default null, p_off int default 0) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); w text := lower(left(btrim(coalesce(p_q, '')), 40)); begin if u is null then raise exception 'no_auth'; end if; perform tr_tidy();
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'who', q.seller, 'nick', adm_nick(q.seller), 'item', q.item, 'price', q.price, 'was', q.was, 'at', q.at, 'ends', q.ends,
      'bids', (select count(*) from tr_bids b where b.offer = q.id and b.state = 'open'), 'mine', (select b.id from tr_bids b where b.offer = q.id and b.state = 'open' and b.who = u)) order by q.n), '[]')
    from (select o.*, row_number() over (order by case when p_sort = 'cheap' then o.price end, case when p_sort = 'rare' then (o.item->>'rar')::numeric end desc nulls last, o.id desc) n
      from tr_offers o join profiles p on p.id = o.seller where o.state = 'open' and o.ends > now() and o.seller <> u and p.banned is not true and (p_cat is null or o.item->>'cat' = p_cat)
        and (w = '' or position(w in lower(tr_name(o.item))) > 0 or position(w in lower(adm_nick(o.seller))) > 0)
      order by n limit 24 offset least(greatest(coalesce(p_off, 0), 0), 2000)) q); end $$;

create or replace function public.tr_me() returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); begin if u is null then raise exception 'no_auth'; end if; perform tr_tidy();
  return jsonb_build_object(
    'offers', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'item', o.item, 'price', o.price, 'was', o.was, 'ends', o.ends, 'bids', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'who', b.who, 'nick', adm_nick(b.who), 'item', b.item, 'cash', b.cash, 'ask', b.ask) order by b.id), '[]') from tr_bids b where b.offer = o.id and b.state = 'open')) order by o.id desc), '[]') from tr_offers o where o.seller = u and o.state = 'open'),
    'bids', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'offer', b.offer, 'item', b.item, 'cash', b.cash, 'ask', b.ask, 'who', o.seller, 'for', o.item, 'nick', adm_nick(o.seller)) order by b.id desc), '[]') from tr_bids b join tr_offers o on o.id = b.offer where b.who = u and b.state = 'open'),
    'box', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'money', money, 'item', item, 'info', info) order by id), '[]') from (select * from tr_box where user_id = u and done_at is null order by id limit 40) x),
    'gone', (select coalesce(jsonb_agg(uid), '[]') from (select uid from tr_gone where user_id = u limit 3000) g)); end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname nm from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('skin_txt', 'skin_of', 'av_set', 'vis_card', 'tr_price', 'tr_close', 'tr_answer', 'tr_ask', 'tr_more', 'tr_find', 'tr_me') loop
    execute 'revoke all on function ' || f.sig || ' from public, anon, authenticated';
    if f.nm in ('skin_of', 'av_set', 'tr_price', 'tr_answer', 'tr_ask', 'tr_more', 'tr_find', 'tr_me') then execute 'grant execute on function ' || f.sig || ' to authenticated'; end if;
  end loop;
end $$;
notify pgrst, 'reload schema';
select 'Gotowe! Postać i nowy handel włączone.' as wynik;
