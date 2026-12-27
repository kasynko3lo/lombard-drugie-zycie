-- Lombix: powiadomienia na telefon i historia cen w handlu. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje. Można wkleić ponownie. Najpierw musi być wgrany supabase_handel.sql.
-- Jak to działa: baza dodaje wiadomość do kolejki i podaje serwerowi w Cloudflare jej jednorazowy numer.
-- Serwer odbiera ją raz, szyfruje i wysyła na telefon. Żadnych haseł ani kluczy w tym pliku nie ma.

do $$ begin
  if to_regclass('public.tr_box') is null then raise exception 'Najpierw wklej plik supabase_handel.sql (handel między graczami).'; end if;
end $$;
do $$ begin create extension if not exists pg_net; exception when others then raise warning 'pg_net: %', sqlerrm; end $$;

create table if not exists public.push_subs (
  endpoint text primary key, user_id uuid not null references auth.users(id) on delete cascade,
  p256dh text not null, auth text not null, handel boolean not null default true, ekipa boolean not null default true,
  at timestamptz not null default now());
create index if not exists push_subs_user on public.push_subs(user_id);
create table if not exists public.push_queue (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null, title text not null, body text not null, url text not null default '', at timestamptz not null default now(), taken_at timestamptz);
create index if not exists push_queue_user on public.push_queue(user_id, at desc);
create table if not exists public.push_crew_at (shop text primary key, at timestamptz not null default now());
do $$ declare t text; begin
  foreach t in array array['push_subs', 'push_queue', 'push_crew_at'] loop
    execute format('alter table public.%I enable row level security', t);   -- brak polityk: dostęp tylko przez funkcje
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- adres musi należeć do prawdziwego serwera powiadomień (Google, Apple, Mozilla, Microsoft)
create or replace function public.push_ok(p text) returns boolean language sql immutable set search_path = public, pg_temp as
$$ select coalesce(length(p) between 30 and 900 and p ~ '^https://(fcm\.googleapis\.com|web\.push\.apple\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+(\.[a-z0-9-]+)*\.notify\.windows\.com)/[!-~]+$', false) $$;

create or replace function public.push_send(p_user uuid, p_kind text, p_title text, p_body text, p_url text) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare k uuid; h int := extract(hour from now() at time zone 'Europe/Warsaw'); begin
  if not exists (select 1 from push_subs where user_id = p_user and (p_kind = 'test' or p_kind = 'handel' and handel or p_kind = 'ekipa' and ekipa)) then return; end if;
  if p_kind <> 'test' and (h >= 22 or h < 7) then return; end if;                                                   -- w nocy cisza
  if (select count(*) from push_queue where user_id = p_user and at > now() - interval '1 hour') >= 8 then return; end if;
  insert into push_queue(user_id, kind, title, body, url) values (p_user, p_kind, left(p_title, 60), left(p_body, 140), left(p_url, 40)) returning id into k;
  if to_regnamespace('net') is not null then
    execute 'select net.http_post(url := $1, body := $2)' using 'https://lombix-powiadom.zielonabrodawka.workers.dev/wyslij'::text, jsonb_build_object('k', k); end if;
  if random() < .02 then delete from push_queue where at < now() - interval '3 days'; end if;
exception when others then raise warning 'powiadomienie: %', sqlerrm; end $$;

-- ===== serwer wysyłki: wiadomość wydajemy raz, tylko za jej tajny numer =====
create or replace function public.push_take(p_key uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare q push_queue; begin
  update push_queue set taken_at = now() where id = p_key and taken_at is null and at > now() - interval '10 minutes' returning * into q; if not found then return null; end if;
  return jsonb_build_object('title', q.title, 'body', q.body, 'url', q.url, 'tag', q.kind || case when q.kind = 'handel' then left(q.id::text, 8) else '' end,
    'subs', (select coalesce(jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth)), '[]') from (select * from push_subs where user_id = q.user_id and (q.kind = 'test' or q.kind = 'handel' and handel or q.kind = 'ekipa' and ekipa) order by at desc limit 5) s)); end $$;
-- telefon wyłączył powiadomienia albo usunął grę
create or replace function public.push_dead(p_key uuid, p_endpoint text) returns void language sql security definer set search_path = public, pg_temp as
$$ delete from push_subs where endpoint = p_endpoint and user_id = (select user_id from push_queue where id = p_key and taken_at > now() - interval '10 minutes') $$;

-- ===== gracz =====
create or replace function public.push_save(p_endpoint text, p_p256dh text, p_auth text, p_handel boolean default true, p_ekipa boolean default true) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); begin
  if u is null then raise exception 'no_auth'; end if;
  if not push_ok(p_endpoint) or coalesce(p_p256dh, '') !~ '^[\w-]{80,100}$' or coalesce(p_auth, '') !~ '^[\w-]{16,40}$' then raise exception 'push_bad'; end if;
  insert into push_subs(endpoint, user_id, p256dh, auth, handel, ekipa) values (p_endpoint, u, p_p256dh, p_auth, coalesce(p_handel, true), coalesce(p_ekipa, true))
    on conflict (endpoint) do update set user_id = u, p256dh = excluded.p256dh, auth = excluded.auth, handel = excluded.handel, ekipa = excluded.ekipa, at = now();
  delete from push_subs where user_id = u and endpoint not in (select endpoint from push_subs where user_id = u order by at desc limit 5); end $$;
create or replace function public.push_off(p_endpoint text) returns void language sql security definer set search_path = public, pg_temp as $$ delete from push_subs where endpoint = p_endpoint and user_id = auth.uid() $$;
create or replace function public.push_test() returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin if auth.uid() is null then raise exception 'no_auth'; end if;
  if exists (select 1 from push_queue where user_id = auth.uid() and kind = 'test' and at > now() - interval '30 seconds') then raise exception 'push_wait'; end if;
  perform push_send(auth.uid(), 'test', 'Działa!', 'Tak będą wyglądać wiadomości z Twojego lombardu.', ''); end $$;

-- ktoś z ekipy otworzył Zadymę: reszta lombardu dostaje wiadomość, najwyżej raz na pół godziny
create or replace function public.push_crew(p_shop uuid) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); m uuid; ok boolean; begin
  if u is null then raise exception 'no_auth'; end if;
  execute 'select exists (select 1 from public.shop_members where shop_id = $1 and user_id = $2)' into ok using p_shop, u; if not ok then return; end if;
  insert into push_crew_at as c values (p_shop::text, now()) on conflict (shop) do update set at = now() where c.at < now() - interval '30 minutes'; if not found then return; end if;
  for m in execute 'select user_id from public.shop_members where shop_id = $1 and user_id <> $2 limit 10' using p_shop, u loop
    perform push_send(m, 'ekipa', adm_nick(u) || ' robi Zadymę!', 'Ekipa czeka na Ciebie w lombardzie. Wbijasz?', 'zadyma'); end loop; end $$;

-- ===== handel: kiedy wysyłamy =====
create or replace function public.push_zl(n numeric) returns text language sql immutable set search_path = public, pg_temp as $$ select replace(to_char(round(n), 'FM999G999G999G999'), ',', ' ') || ' zł' $$;
create or replace function public.push_box() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare w text := tr_name(new.info->'was'); k text := coalesce(new.info->>'nick', 'Gracz'); begin
  begin
    if new.kind = 'sold' then perform push_send(new.user_id, 'handel', 'Sprzedane!', k || ' kupuje: ' || w || '. Masz +' || push_zl(new.money) || '.', 'handel');
    elsif new.kind = 'swap' then perform push_send(new.user_id, 'handel', 'Wymiana przyjęta!', tr_name(new.item) || ' od gracza ' || k || ' czeka na Twojej półce.', 'handel');
    elsif new.kind = 'back' and new.info->>'why' = 'time' then perform push_send(new.user_id, 'handel', 'Nikt nie kupił', tr_name(new.item) || ' wraca na półkę. Spróbuj z niższą ceną.', 'handel'); end if;
  exception when others then raise warning 'powiadomienie: %', sqlerrm; end; return null; end $$;
drop trigger if exists push_box on public.tr_box; create trigger push_box after insert on public.tr_box for each row execute function public.push_box();
create or replace function public.push_bid() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare o tr_offers; begin
  begin select * into o from tr_offers where id = new.offer;
    perform push_send(o.seller, 'handel', adm_nick(new.who) || ' chce się wymienić', 'Za ' || tr_name(o.item) || ' daje: ' || concat_ws(' i ', case when new.item is not null then tr_name(new.item) end, case when new.cash > 0 then push_zl(new.cash) end) || '.', 'handel');
  exception when others then raise warning 'powiadomienie: %', sqlerrm; end; return null; end $$;
drop trigger if exists push_bid on public.tr_bids; create trigger push_bid after insert on public.tr_bids for each row execute function public.push_bid();

-- ===== historia cen: za ile ta rzecz schodziła między graczami (tylko za gotówkę, 90 dni) =====
create index if not exists tr_offers_model on public.tr_offers((item->>'cat'), (item->>'model'), done_at desc) where state = 'sold';
create or replace function public.tr_prices(p_cat text, p_model text) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ begin if auth.uid() is null then raise exception 'no_auth'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('p', q.p, 'c', q.item->'cond', 'at', q.done_at) order by q.done_at), '[]') from (
    select o.item, o.done_at, case when b.id is null then o.price else b.cash end p from tr_offers o left join tr_bids b on b.offer = o.id and b.state = 'yes'
    where o.state = 'sold' and o.item->>'cat' = p_cat and o.item->>'model' = p_model and o.done_at > now() - interval '90 days' and b.item is null order by o.done_at desc limit 40) q); end $$;

-- ===== uprawnienia =====
do $$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname nm from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('push_ok', 'push_send', 'push_take', 'push_dead', 'push_save', 'push_off', 'push_test', 'push_crew', 'push_zl', 'push_box', 'push_bid', 'tr_prices') loop
    execute 'revoke all on function ' || f.sig || ' from public, anon, authenticated';
    if f.nm in ('push_save', 'push_off', 'push_test', 'push_crew', 'tr_prices') then execute 'grant execute on function ' || f.sig || ' to authenticated'; end if;
    if f.nm in ('push_take', 'push_dead') then execute 'grant execute on function ' || f.sig || ' to anon'; end if;   -- działa tylko z tajnym, jednorazowym numerem
  end loop;
end $$;
notify pgrst, 'reload schema';
select case when to_regnamespace('net') is null then 'Prawie gotowe: włącz jeszcze rozszerzenie pg_net (Database → Extensions) i wklej plik ponownie.' else 'Gotowe! Powiadomienia i historia cen działają.' end as wynik;
