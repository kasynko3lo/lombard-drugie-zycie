-- Lombix: Guard pilnuje nicków, czatu i nazw lombardów, daje kary, zbiera zgłoszenia i robi kopie zapisów. Wklej całość w Supabase → SQL Editor → Run. Można wkleić ponownie.
-- Guard zmienia zły nick na „Bez nicku”, a gracz przy wejściu do gry musi wybrać nowy. Kont i zapisów gry nie rusza.
do $$ begin if to_regprocedure('public.adm_check()') is null or to_regprocedure('public.adm_write(text,text)') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if; end $$;

create table if not exists public.guard_words (w text not null, kind text not null check (kind in ('bad', 'ok', 'tok', 'raw', 'cfg')), own boolean not null default false, at timestamptz not null default now(), primary key (w, kind));
create table if not exists public.guard_nicks (id bigint generated always as identity primary key, user_id uuid not null, old text not null, why text not null default 'auto', at timestamptz not null default now(), fixed text, fixed_at timestamptz);
create index if not exists guard_nicks_user on public.guard_nicks(user_id, id desc);
alter table public.guard_words enable row level security; alter table public.guard_nicks enable row level security;
revoke all on public.guard_words, public.guard_nicks from anon, authenticated;
alter table public.guard_words drop constraint if exists guard_words_kind_check; alter table public.guard_words add constraint guard_words_kind_check check (kind in ('bad', 'ok', 'tok', 'raw', 'cfg', 'noc'));
delete from public.guard_words where not own and kind <> 'cfg';
insert into public.guard_words(w, kind) values
  ('admin','bad'), ('administrator','bad'), ('adolfh','bad'), ('alkaida','bad'), ('amfetam','bad'), ('asfaltow','bad'), ('ashole','bad'), ('aushwitz','bad'), ('banderow','bad'), ('binladen','bad'),
  ('bith','bad'), ('blowjob','bad'), ('burdel','bad'), ('ceolombix','bad'), ('cfel','bad'), ('cfwel','bad'), ('ciapat','bad'), ('ciota','bad'), ('ciote','bad'), ('cioty','bad'),
  ('cipa','bad'), ('cipe','bad'), ('cipeczk','bad'), ('cipk','bad'), ('cipolizk','bad'), ('cipsko','bad'), ('cipy','bad'), ('cock','bad'), ('cpun','bad'), ('ctulej','bad'),
  ('cumshot','bad'), ('cumslut','bad'), ('cunt','bad'), ('cwel','bad'), ('cweluh','bad'), ('cwiel','bad'), ('cycat','bad'), ('cycki','bad'), ('cyckow','bad'), ('cycuh','bad'),
  ('czarnuh','bad'), ('czfel','bad'), ('czwel','bad'), ('debil','bad'), ('dick','bad'), ('dildo','bad'), ('downiarz','bad'), ('dupa','bad'), ('dupcz','bad'), ('dupek','bad'),
  ('dupsk','bad'), ('dupy','bad'), ('dzifk','bad'), ('dziwk','bad'), ('erotic','bad'), ('erotyk','bad'), ('fagot','bad'), ('fck','bad'), ('fijut','bad'), ('fiuci','bad'),
  ('fiut','bad'), ('frajer','bad'), ('fuck','bad'), ('gazowac','bad'), ('gazujz','bad'), ('gestapo','bad'), ('gobels','bad'), ('goebels','bad'), ('gowna','bad'), ('gowni','bad'),
  ('gowno','bad'), ('gwalc','bad'), ('gwalci','bad'), ('gwalciciel','bad'), ('gwalt','bad'), ('handjob','bad'), ('hentai','bad'), ('heroina','bad'), ('heroinis','bad'), ('himler','bad'),
  ('hitler','bad'), ('holocaust','bad'), ('holokaust','bad'), ('huiow','bad'), ('huj','bad'), ('imbecyl','bad'), ('jeb','bad'), ('jebn','bad'), ('jerkof','bad'), ('kilyourself','bad'),
  ('kokain','bad'), ('korwa','bad'), ('korwica','bad'), ('kretyn','bad'), ('krwa','bad'), ('kuhwa','bad'), ('kurew','bad'), ('kurewk','bad'), ('kurf','bad'), ('kurw','bad'),
  ('kutac','bad'), ('kutaf','bad'), ('kutang','bad'), ('kutas','bad'), ('lafirynd','bad'), ('lahociag','bad'), ('lahonar','bad'), ('lampucer','bad'), ('lehtaczk','bad'), ('lesba','bad'),
  ('lezba','bad'), ('lodzik','bad'), ('lombixoficial','bad'), ('lombixpomoc','bad'), ('lombixteam','bad'), ('marihuan','bad'), ('masturb','bad'), ('mefedron','bad'), ('milf','bad'), ('minecior','bad'),
  ('minetk','bad'), ('moderacj','bad'), ('moderator','bad'), ('motherf','bad'), ('murzyn','bad'), ('napalon','bad'), ('naplet','bad'), ('narkoman','bad'), ('nazi','bad'), ('naziol','bad'),
  ('negro','bad'), ('nekrofil','bad'), ('niga','bad'), ('niger','bad'), ('nigr','bad'), ('obciag','bad'), ('obciagara','bad'), ('obciong','bad'), ('odbyt','bad'), ('odbytnic','bad'),
  ('onlyfans','bad'), ('orgasm','bad'), ('orgazm','bad'), ('osral','bad'), ('pedal','bad'), ('pedof','bad'), ('pedofil','bad'), ('pedryl','bad'), ('pedzio','bad'), ('pejsat','bad'),
  ('penis','bad'), ('pierd','bad'), ('pierdz','bad'), ('pindol','bad'), ('pisior','bad'), ('pizd','bad'), ('pizdz','bad'), ('pohwa','bad'), ('pojeb','bad'), ('porn','bad'),
  ('powiesie','bad'), ('prostytut','bad'), ('przeruha','bad'), ('pusy','bad'), ('rapist','bad'), ('retard','bad'), ('robieloda','bad'), ('robilod','bad'), ('robiloda','bad'), ('rubulod','bad'),
  ('rudolfhes','bad'), ('ruhac','bad'), ('ruhad','bad'), ('ruhaj','bad'), ('ruhal','bad'), ('ruham','bad'), ('ruhan','bad'), ('samoboj','bad'), ('shit','bad'), ('sijko','bad'),
  ('sijpal','bad'), ('siusiak','bad'), ('skurw','bad'), ('slut','bad'), ('sperm','bad'), ('sperma','bad'), ('spermi','bad'), ('srac','bad'), ('srajd','bad'), ('srajt','bad'),
  ('srak','bad'), ('sraka','bad'), ('sralem','bad'), ('stoleik','bad'), ('striptiz','bad'), ('stulej','bad'), ('suka','bad'), ('sukinsyn','bad'), ('suportlombix','bad'), ('sutek','bad'),
  ('swastyk','bad'), ('systemlombix','bad'), ('szczoh','bad'), ('szczyny','bad'), ('szmata','bad'), ('szmaty','bad'), ('szonowat','bad'), ('teamlombix','bad'), ('teroryst','bad'), ('trzepiekon','bad'),
  ('trzepkon','bad'), ('tzwel','bad'), ('wagina','bad'), ('walekonia','bad'), ('walgruh','bad'), ('walimkonia','bad'), ('waliszkonia','bad'), ('walkonia','bad'), ('wanker','bad'), ('whore','bad'),
  ('wibrator','bad'), ('wlascicielgry','bad'), ('wulwa','bad'), ('wyruha','bad'), ('wytrysk','bad'), ('xhamster','bad'), ('xwideos','bad'), ('zabijsie','bad'), ('zaruh','bad'), ('zasran','bad'),
  ('zboczen','bad'), ('zboku','bad'), ('zdzira','bad'), ('zesral','bad'), ('zjeb','bad'), ('zofil','bad'), ('zrobloda','bad'), ('zruha','bad'), ('zydek','bad'), ('zydow','bad'),
  ('zydzi','bad'),
  ('anticip','ok'), ('ashita','ok'), ('asuka','ok'), ('badminton','ok'), ('bambo','ok'), ('bambusow','ok'), ('bobsled','ok'), ('bobslej','ok'), ('buhuj','ok'), ('cockatiel','ok'),
  ('cockato','ok'), ('cockney','ok'), ('cockpit','ok'), ('cockroah','ok'), ('cocktail','ok'), ('coctail','ok'), ('denigr','ok'), ('dickens','ok'), ('dickson','ok'), ('dikobraz','ok'),
  ('dmuhuj','ok'), ('duhuj','ok'), ('emancip','ok'), ('eskulap','ok'), ('fagoty','ok'), ('fukac','ok'), ('fuks','ok'), ('fukuoka','ok'), ('fukushima','ok'), ('gwaltow','ok'),
  ('hancock','ok'), ('hithcock','ok'), ('hojn','ok'), ('hojrak','ok'), ('januariusz','ok'), ('jebediah','ok'), ('jebus','ok'), ('jokosuka','ok'), ('kocioty','ok'), ('kohoj','ok'),
  ('kokard','ok'), ('kokon','ok'), ('kokos','ok'), ('kokoszk','ok'), ('kokoszn','ok'), ('kokot','ok'), ('medikit','ok'), ('milford','ok'), ('miniga','ok'), ('minigr','ok'),
  ('montenegro','ok'), ('municip','ok'), ('nanigan','ok'), ('naziem','ok'), ('nazir','ok'), ('nigerczyk','ok'), ('nigeria','ok'), ('odbyta','ok'), ('odbyte','ok'), ('odbyto','ok'),
  ('odbyty','ok'), ('odporn','ok'), ('oporn','ok'), ('particip','ok'), ('peacock','ok'), ('pohwal','ok'), ('poporn','ok'), ('princip','ok'), ('rahuj','ok'), ('recipe','ok'),
  ('ruhami','ok'), ('scunthorpe','ok'), ('sheila','ok'), ('shitake','ok'), ('sluhuj','ok'), ('sporn','ok'), ('spustosz','ok'), ('sukarno','ok'), ('sukiyaki','ok'), ('therapist','ok'),
  ('trapist','ok'), ('trzydzi','ok'), ('uporn','ok'), ('wodcock','ok'),
  ('anal','tok'), ('anus','tok'), ('bobs','tok'), ('cip','tok'), ('cipa','tok'), ('ciul','tok'), ('ciule','tok'), ('cock','tok'), ('cums','tok'), ('cwl','tok'),
  ('cyc','tok'), ('cyce','tok'), ('cycek','tok'), ('czwl','tok'), ('dick','tok'), ('dik','tok'), ('dupe','tok'), ('dupie','tok'), ('dupo','tok'), ('dupsko','tok'),
  ('fag','tok'), ('fagot','tok'), ('fuk','tok'), ('gej','tok'), ('geje','tok'), ('heil','tok'), ('hoe','tok'), ('hoj','tok'), ('hoje','tok'), ('horny','tok'),
  ('huy','tok'), ('krw','tok'), ('kwel','tok'), ('lesbijka','tok'), ('penis','tok'), ('pipa','tok'), ('pipka','tok'), ('rape','tok'), ('seks','tok'), ('seksi','tok'),
  ('sex','tok'), ('sexi','tok'), ('sexy','tok'), ('sman','tok'), ('suka','tok'), ('suki','tok'), ('szon','tok'), ('szonek','tok'), ('szony','tok'), ('tit','tok'),
  ('tits','tok'), ('zyd','tok'),
  ('kkk','raw'), ('1488','raw'), ('hh88','raw'), ('88hh','raw'),
  ('admin','noc'), ('administrator','noc'), ('ceolombix','noc'), ('gej','noc'), ('geje','noc'), ('hoe','noc'), ('kilyourself','noc'), ('lesbijka','noc'), ('lombixoficial','noc'), ('lombixpomoc','noc'),
  ('lombixteam','noc'), ('moderacj','noc'), ('moderator','noc'), ('pedal','noc'), ('powiesie','noc'), ('rape','noc'), ('samoboj','noc'), ('suportlombix','noc'), ('systemlombix','noc'), ('teamlombix','noc'),
  ('wlascicielgry','noc'), ('zabijsie','noc'), ('zyd','noc'), ('zydow','noc'), ('zydzi','noc')
on conflict do nothing;

/* sprowadza nick do gołych liter: cyfry zamiast liter, kropki, powtórzenia i obce alfabety nic nie dadzą */
create or replace function public.guard_canon(t text, p1 text default 'i', pv text default 'w') returns text language sql immutable set search_path = public, pg_temp as
$$ select regexp_replace(replace(replace(replace(replace(regexp_replace(translate(replace(lower(normalize(coalesce(t, ''), NFKC)), '1', p1), 'ąćęłńóśźżäáàâãåéèëêíìïîöôõøüúùûýñçšžčřßавсенкмортухіјѕԁһӏαεικορτυνлйбгджзипфцчшщыэюяё03456789@$€£!|¡+', 'acelnoszzaaaaaaeeeeiiiioooouuuuyncszcrsabcenkmoptuxijsdhlaeikoptuvljbgdzzipfccssyeuaeoeasgtbgaseliiit'), '[^a-z*]', '', 'g'), 'ch', 'h'), 'ph', 'f'), 'v', pv), 'q', 'k'), '(.)\1+', '\1', 'g') $$;
create or replace function public.guard_nick_bad(p text) returns boolean language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare n text; k text; f record; begin p := normalize(coalesce(p, ''), NFKC);
  if exists (select 1 from guard_words where kind = 'raw' and position(w in regexp_replace(lower(p), '[^0-9a-z]', '', 'g')) > 0) then return true; end if;
  for k in select guard_canon(x) from regexp_split_to_table(lower(p), '[^[:alpha:]]+') x union select guard_canon(regexp_replace(lower(p), '\d+$', '')) loop
    if k <> '' and exists (select 1 from guard_words where kind = 'tok' and w in (k, ltrim(k, 'x'), rtrim(k, 'x'))) then return true; end if; end loop;
  for f in select * from (values ('i', 'w'), ('l', 'w'), ('i', 'u')) v(a, b) loop n := guard_canon(p, f.a, f.b);
    for k in select w from guard_words where kind = 'ok' order by length(w) desc loop n := replace(n, k, '.'); end loop;
    if exists (select 1 from guard_words where kind = 'bad' and (position(w in n) > 0 or (position('*' in n) > 0 and n !~ '\*{3,}' and n ~ regexp_replace(w, '(.)', '[\1*]', 'g')))) then return true; end if;
  end loop; return false; end $$;

/* zastępczy nick; jeśli baza nie pozwala na dwa takie same, dostaje numer */
create or replace function public.guard_nick_free() returns text language plpgsql volatile security definer set search_path = public, pg_temp as
$$ declare b text := coalesce((select w from guard_words where kind = 'cfg' limit 1), 'Bez nicku'); n text := b; i int := 0; begin
  if exists (select 1 from pg_index where indrelid = 'public.profiles'::regclass and indisunique and pg_get_indexdef(indexrelid) ~* '\mnick\M') then
    loop n := b || ' ' || (1000 + floor(random() * 899000))::int; i := i + 1; exit when i > 50 or not exists (select 1 from profiles where lower(nick) = lower(n)); end loop; end if; return n; end $$;
create or replace function public.guard_is_none(p text) returns boolean language sql immutable set search_path = public, pg_temp as $$ select guard_canon(p) ~ '^beznic?k' $$;

create or replace function public.guard_t_nick() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ begin
  if new.nick is null or coalesce(current_setting('guard.nick', true), '') = '1' or coalesce(new.is_admin, false) then return new; end if;
  if tg_op = 'UPDATE' then if new.nick is not distinct from old.nick then return new; end if; end if;
  if guard_nick_bad(new.nick) or guard_is_none(new.nick) then
    if tg_op = 'INSERT' then insert into guard_nicks(user_id, old) values (new.id, left(new.nick, 60)); new.nick := guard_nick_free(); return new; end if;
    raise exception 'Ten nick jest niedozwolony. Wybierz inny.'; end if;
  if tg_op = 'UPDATE' and length(btrim(new.nick)) < 3 then raise exception 'Ten nick jest za krótki. Wpisz co najmniej 3 znaki.'; end if;
  if tg_op = 'UPDATE' then update guard_nicks set fixed = left(new.nick, 60), fixed_at = now() where user_id = new.id and fixed_at is null; end if;
  return new; end $$;
drop trigger if exists guard_nick on public.profiles;
create trigger guard_nick before insert or update of nick on public.profiles for each row execute function public.guard_t_nick();

/* sprawdza, czy baza przyjmie nick ze spacją */
do $$ declare u uuid; begin delete from public.guard_words where kind = 'cfg'; select id into u from public.profiles limit 1;
  if u is not null then begin perform set_config('guard.nick', '1', true); update public.profiles set nick = public.guard_nick_free() where id = u; raise exception 'cofnij' using errcode = 'LX001';
    exception when sqlstate 'LX001' then null; when check_violation then insert into public.guard_words(w, kind, own) values ('BezNicku', 'cfg', true); end; end if; perform set_config('guard.nick', '', true); end $$;

create or replace function public.guard_nick_take(p_user uuid, p_why text) returns boolean language plpgsql security definer set search_path = public, pg_temp as
$$ declare o text; begin select nick into o from profiles where id = p_user; if o is null or guard_is_none(o) then return false; end if;
  perform set_config('guard.nick', '1', true); update profiles set nick = guard_nick_free() where id = p_user; perform set_config('guard.nick', '', true);
  update guard_nicks set fixed_at = now(), fixed = o where user_id = p_user and fixed_at is null; insert into guard_nicks(user_id, old, why) values (p_user, left(o, 60), p_why); return true; end $$;
create or replace function public.guard_nick_sweep() returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare r record; n int := 0; begin for r in select id from profiles where not coalesce(is_admin, false) and nick is not null and guard_nick_bad(nick) loop
  begin if guard_nick_take(r.id, 'auto') then n := n + 1; end if; exception when others then perform set_config('guard.nick', '', true); end; end loop; return n; end $$;

/* oddaje nick zabrany przez pomyłkę (np. Janusz), jeśli gracz nie wybrał jeszcze nowego */
create or replace function public.guard_nick_back() returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare r record; n int := 0; begin for r in select g.id, g.user_id, g.old from guard_nicks g join profiles p on p.id = g.user_id where g.why = 'auto' and g.fixed_at is null and guard_is_none(p.nick) and not guard_nick_bad(g.old) and not guard_is_none(g.old) loop
  begin perform set_config('guard.nick', '1', true); update profiles set nick = r.old where id = r.user_id; delete from guard_nicks where id = r.id; n := n + 1; exception when others then null; end; perform set_config('guard.nick', '', true); end loop; return n; end $$;

/* gra pyta przy wejściu, czy trzeba wybrać nowy nick */
create or replace function public.nick_status() returns jsonb language sql stable security definer set search_path = public, pg_temp as
$$ select jsonb_build_object('need', coalesce((select guard_is_none(nick) from profiles where id = auth.uid()), false), 'why', (select why from guard_nicks where user_id = auth.uid() and fixed_at is null order by id desc limit 1)) $$;

/* panel */
create or replace function public.admin_nicks() returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); return jsonb_build_object(
  'own', (select coalesce(jsonb_agg(jsonb_build_object('w', w, 'kind', kind) order by at desc), '[]') from guard_words where own and kind <> 'cfg'), 'n', (select count(*) from guard_words where kind in ('bad', 'tok', 'raw')),
  'log', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select g.id, g.user_id, g.old, g.why, g.at, g.fixed_at, p.nick now from guard_nicks g left join profiles p on p.id = g.user_id order by g.id desc limit 200) q)); end $$;
create or replace function public.admin_nick_word(p_w text, p_kind text default 'bad', p_del boolean default false) returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare c text := guard_canon(p_w); n int := 0; begin perform adm_check(); if p_kind not in ('bad', 'ok') then raise exception 'bad_kind'; end if; if length(c) < 3 then raise exception 'Słowo musi mieć co najmniej 3 różne litery.'; end if;
  if p_del then delete from guard_words where w = c and kind = p_kind and own; else insert into guard_words(w, kind, own) values (c, p_kind, true) on conflict do nothing; end if;
  if p_kind = 'bad' and not p_del and (select count(*) from profiles where not coalesce(is_admin, false) and guard_canon(nick) like '%' || c || '%') > 200 then delete from guard_words where w = c and kind = 'bad' and own; raise exception 'To słowo pasuje do ponad 200 graczy, więc go nie dodałem.'; end if;
  if p_kind = 'bad' and not p_del then n := guard_nick_sweep(); end if; perform adm_write('Nicki: ' || case when p_del then 'usunięte słowo' when p_kind = 'ok' then 'dozwolone słowo' else 'zakazane słowo' end, c || case when n > 0 then ', zmienione nicki: ' || n else '' end); return n; end $$;
create or replace function public.admin_nick_reset(p_user uuid) returns boolean language plpgsql security definer set search_path = public, pg_temp as
$$ declare o text; b boolean; begin perform adm_check(); select nick into o from profiles where id = p_user; b := guard_nick_take(p_user, 'admin'); if b then perform adm_write('Usunięty nick', o); end if; return b; end $$;
create or replace function public.admin_nick_scan() returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare n int; begin perform adm_check(); n := guard_nick_sweep(); perform adm_write('Nicki: sprawdzenie wszystkich', 'zmienione: ' || n); return n; end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure sig, p.proname n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname in ('guard_canon', 'guard_is_none', 'guard_t_nick', 'nick_status') or p.proname like 'guard\_nick%' or p.proname like 'admin\_nick%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig); if f.n like 'admin%' or f.n = 'nick_status' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop; end $$;

/* ==================== CZAT, KARY, ZGŁOSZENIA, POWRÓT PO BANIE, COFANIE ZAPISU ==================== */
do $$ begin if to_regclass('public.guard_flags') is null or to_regprocedure('public.guard_solo_table()') is null then raise exception 'Najpierw wklej plik supabase_guard.sql (Guard).'; end if; end $$;
create table if not exists public.guard_chat (id bigint generated always as identity primary key, user_id uuid not null, shop text, text text not null, act text not null, undone boolean not null default false, at timestamptz not null default now());
create index if not exists guard_chat_user on public.guard_chat(user_id, at desc);
create table if not exists public.guard_mutes (user_id uuid primary key, until timestamptz not null, by_admin boolean not null default false);
create table if not exists public.guard_reports (id bigint generated always as identity primary key, by_user uuid not null, target uuid not null, shop text, why text not null, text text not null default '', msgs jsonb not null default '[]', at timestamptz not null default now(), done_at timestamptz, done_by uuid);
alter table public.guard_reports add column if not exists nick text, add column if not exists verdict text, add column if not exists act text;
create index if not exists guard_reports_by on public.guard_reports(by_user, at desc);
create table if not exists public.guard_snaps (id bigint generated always as identity primary key, user_id uuid not null, kind text not null, rule text, day numeric, level numeric, money numeric, xp numeric, state jsonb not null, at timestamptz not null default now());
create index if not exists guard_snaps_user on public.guard_snaps(user_id, id desc);
create table if not exists public.guard_restores (id bigint generated always as identity primary key, user_id uuid not null, day numeric, state jsonb, by_user uuid, at timestamptz not null default now(), applied_at timestamptz);
create index if not exists guard_restores_wait on public.guard_restores(user_id) where applied_at is null;
do $$ declare t text; begin foreach t in array array['guard_chat', 'guard_mutes', 'guard_reports', 'guard_snaps', 'guard_restores'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

/* ---------- filtr: słowo po słowie, żeby dwa zwykłe słowa obok siebie nie dały przypadkiem brzydkiego ---------- */
create or replace function public.guard_word_bad(p text) returns boolean language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare n text; k text; f record; al int; begin p := normalize(coalesce(p, ''), NFKC); al := length(regexp_replace(p, '[^[:alpha:]]', '', 'g')); if al < 2 then return false; end if;
  k := guard_canon(p); if exists (select 1 from guard_words where kind = 'tok' and w = k) and not exists (select 1 from guard_words where kind = 'noc' and w = k) then return true; end if;
  for f in select * from (values ('i', 'w'), ('l', 'w'), ('i', 'u')) v(a, b) loop n := guard_canon(p, f.a, f.b);
    for k in select w from guard_words where kind = 'ok' order by length(w) desc loop n := replace(n, k, '.'); end loop;
    if exists (select 1 from guard_words b where kind = 'bad' and not exists (select 1 from guard_words x where x.kind = 'noc' and x.w = b.w) and (position(w in n) > 0 or (position('*' in n) > 0 and n ~ regexp_replace(w, '(.)', '[\1*]', 'g')))) then return true; end if;
  end loop; return false; end $$;
create or replace function public.guard_mask(p text) returns text language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare r text := ''; m text[]; t text := left(coalesce(p, ''), 2000); begin
  for m in select regexp_matches(t, '(?:^|\s)((?:\S\s+){2,}\S)(?=\s|$)', 'g') loop if guard_word_bad(regexp_replace(m[1], '\s', '', 'g')) then t := replace(t, m[1], '****'); end if; end loop;
  for m in select regexp_matches(t, '(\s*)(\S+)', 'g') loop r := r || m[1] || case when guard_word_bad(m[2]) then repeat('*', least(8, greatest(3, length(m[2])))) else m[2] end; end loop; return r; end $$;

/* ---------- czat ekipy: gwiazdki i kary (ostrzeżenie, godzina, doba); liczą się ostatnie 30 dni ---------- */
create or replace function public.guard_t_chat() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare u timestamptz; c text; n int; l timestamptz; a text; begin
  if new.kind = 'chat' then select until into u from guard_mutes where user_id = new.user_id; if u > now() then raise exception 'chat_mute'; end if; end if;
  begin c := guard_mask(new.text);
    if c is distinct from new.text and new.text is not null then
      if new.kind = 'chat' and not coalesce((select is_admin from profiles where id = new.user_id), false) then
        select count(*) filter (where act <> 'same'), max(at) into n, l from guard_chat where user_id = new.user_id and not undone and at > now() - interval '30 days';
        a := case when l > now() - interval '20 seconds' then 'same' when n = 0 then 'warn' when n = 1 then 'h1' else 'd1' end;
        insert into guard_chat(user_id, shop, text, act) values (new.user_id, new.shop_id::text, left(new.text, 300), a);
        if a in ('h1', 'd1') then insert into guard_mutes(user_id, until) values (new.user_id, now() + case a when 'h1' then interval '1 hour' else interval '1 day' end) on conflict (user_id) do update set until = excluded.until, by_admin = false; end if;
        if random() < .02 then delete from guard_chat where at < now() - interval '90 days'; delete from guard_reports where done_at < now() - interval '180 days'; end if;
      end if; new.text := c; end if;
  exception when others then raise warning 'guard: %', sqlerrm; end; return new; end $$;
drop trigger if exists guard_chat on public.shop_log; create trigger guard_chat before insert on public.shop_log for each row execute function public.guard_t_chat();

create or replace function public.chat_me() returns jsonb language sql stable security definer set search_path = public, pg_temp as
$$ select jsonb_build_object('until', (select until from guard_mutes where user_id = auth.uid() and until > now()), 'admin', coalesce((select by_admin from guard_mutes where user_id = auth.uid() and until > now()), false),
  'last', (select jsonb_build_object('id', id, 'act', act, 'at', at) from guard_chat where user_id = auth.uid() and not undone and act <> 'same' and at > now() - interval '2 days' order by id desc limit 1),
  'rep', (select jsonb_build_object('id', id, 'nick', coalesce(nick, adm_nick(target)), 'v', verdict, 'k', extract(epoch from done_at)::bigint) from guard_reports where by_user = auth.uid() and verdict is not null and done_at > now() - interval '5 days' order by done_at desc limit 1)) $$;

/* ---------- nazwy lombardów ---------- */
create or replace function public.guard_t_shopname() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ begin begin if tg_op = 'INSERT' or new.name is distinct from old.name then if guard_nick_bad(new.name) then new.name := 'Lombard bez nazwy'; end if; end if; exception when others then raise warning 'guard: %', sqlerrm; end; return new; end $$;
drop trigger if exists guard_shopname on public.shops; create trigger guard_shopname before insert or update of name on public.shops for each row execute function public.guard_t_shopname();
create or replace function public.guard_shop_sweep() returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare r record; n int := 0; begin for r in select id from shops where guard_nick_bad(name) loop begin update shops set name = 'Lombard bez nazwy' where id = r.id; n := n + 1; exception when others then null; end; end loop; return n; end $$;

/* ---------- zgłoś gracza ---------- */
drop function if exists public.report_player(uuid, uuid, text, text);
/* ta nazwa gryzła się ze starszą funkcją panelu (trzy pola); znika tylko nowsza, z dwoma polami */
drop function if exists public.admin_report_done(bigint, boolean);
create or replace function public.report_player(p_user uuid, p_shop uuid, p_why text, p_text text default '', p_marks text[] default '{}') returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid := auth.uid(); mk text[] := coalesce(p_marks[1:5], '{}'); begin
  if u is null then raise exception 'not_authenticated'; end if; if u = p_user then raise exception 'cannot_self'; end if; if p_why is null or p_why not in ('chat', 'cheat', 'nick', 'shop', 'other') then raise exception 'bad_kind'; end if;
  if coalesce((select banned from profiles where id = u), false) then raise exception 'banned'; end if;
  if not exists (select 1 from shop_members where shop_id = p_shop and user_id = u) then raise exception 'not_member'; end if;
  if not exists (select 1 from shop_members where shop_id = p_shop and user_id = p_user) and not exists (select 1 from shop_log where shop_id = p_shop and user_id = p_user) then raise exception 'not_member'; end if;
  if exists (select 1 from guard_reports where by_user = u and target = p_user and at > now() - interval '12 hours') then raise exception 'report_dup'; end if;
  if (select count(*) from guard_reports where by_user = u and at > now() - interval '1 day') >= 5 then raise exception 'report_limit'; end if;
  insert into guard_reports(by_user, target, shop, why, text, nick, msgs) values (u, p_user, p_shop::text, p_why, left(trim(coalesce(p_text, '')), 300), left(adm_nick(p_user), 60),
    (select coalesce(jsonb_agg(jsonb_build_object('u', user_id, 'n', nick, 't', left(text, 200), 'at', created_at, 'm', user_id = p_user and id::text = any(mk)) order by id), '[]') from (
      select id, user_id, nick, text, created_at from (select * from shop_log where shop_id = p_shop and kind = 'chat' order by id desc limit 30) a
      union select id, user_id, nick, text, created_at from (select * from shop_log where shop_id = p_shop and kind = 'chat' and user_id = p_user and id::text = any(mk) order by id desc limit 5) b) q)); end $$;

/* ---------- powrót po banie: nowe konto na urządzeniu, z którego grał zablokowany ---------- */
create or replace function public.guard_ban_back(p_visitor text, p_user uuid) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare r record; begin
  if exists (select 1 from profiles where id = p_user and (coalesce(banned, false) or coalesce(is_admin, false))) or exists (select 1 from guard_people where user_id = p_user and trusted) then return; end if;
  for r in select d.user_id id, p.nick from guard_devices d join profiles p on p.id = d.user_id where d.visitor = p_visitor and d.user_id <> p_user and p.banned loop
    if not exists (select 1 from guard_flags where user_id = p_user and rule = 'ban_back' and info->>'id' = r.id::text) then perform guard_add(p_user, null, 'ban_back', 2, jsonb_build_object('id', r.id, 'nick', r.nick)); end if; end loop; end $$;
create or replace function public.guard_t_device() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ begin begin perform guard_ban_back(new.visitor, new.user_id); exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;
drop trigger if exists guard_device on public.guard_devices; create trigger guard_device after insert or update on public.guard_devices for each row execute function public.guard_t_device();
do $$ declare r record; begin for r in select visitor, user_id from public.guard_devices where last_at > now() - interval '30 days' loop perform public.guard_ban_back(r.visitor, r.user_id); end loop; end $$;

/* ---------- kopie zapisu: co kilka godzin i tuż przed alarmem ---------- */
create or replace function public.guard_snap(p_user uuid, p_kind text, p_rule text, s jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin if jsonb_typeof(s) is distinct from 'object' or length(s::text) > 800000 then return; end if;
  insert into guard_snaps(user_id, kind, rule, day, level, money, xp, state) values (p_user, p_kind, p_rule, guard_num(s->'day'), guard_num(s->'level'), guard_num(s->'money'), guard_num(s->'xp'), s);
  delete from guard_snaps where user_id = p_user and kind = p_kind and id not in (select id from guard_snaps where user_id = p_user and kind = p_kind order by id desc limit case p_kind when 'time' then 5 else 3 end);
  if random() < .01 then delete from guard_snaps where at < now() - interval '45 days'; end if; end $$;
create or replace function public.guard_t_snap() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(old); u uuid; ru text; begin begin u := (j->>'user_id')::uuid;
  /* alarm z tego samego zapisu (guard_solo działa tuż przed tym wyzwalaczem): stary stan jest sprzed oszustwa */
  select rule into ru from guard_flags where user_id = u and shop is null and rule in ('range', 'xp_level', 'money_book', 'money_source', 'xp_jump') and last_at = now() order by sev desc limit 1;
  if ru is not null then if not exists (select 1 from guard_snaps where user_id = u and kind = 'alarm' and at > now() - interval '3 days') then perform guard_snap(u, 'alarm', ru, j->'state'); end if;
  elsif not exists (select 1 from guard_snaps where user_id = u and kind = 'time' and at > now() - interval '8 hours') then perform guard_snap(u, 'time', null, j->'state'); end if;
  exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;

/* gra odbiera cofnięty zapis, wczytuje go i odsyła z numerem (rst); wtedy Guard zaczyna liczyć od nowa */
create or replace function public.my_restore() returns jsonb language sql stable security definer set search_path = public, pg_temp as
$$ select jsonb_build_object('id', id, 'state', state) from guard_restores where user_id = auth.uid() and applied_at is null order by id desc limit 1 $$;
create or replace function public.guard_t_restored() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); a text := j#>>'{state,rst}'; u uuid; n int; begin begin
  if a is null or a !~ '^\d{1,15}$' then return null; end if; u := (j->>'user_id')::uuid; update guard_restores set applied_at = now(), state = null where user_id = u and id <= a::bigint and applied_at is null; get diagnostics n = row_count;
  if n > 0 then delete from guard_last where key = 'u:' || u; end if; exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;
do $$ declare t text := public.guard_solo_table(); begin if t is null then raise exception 'Nie znalazłem tabeli z zapisami solo.'; end if;
  execute format('drop trigger if exists guard_a_restored on public.%I', t); execute format('create trigger guard_a_restored after insert or update on public.%I for each row execute function public.guard_t_restored()', t);
  execute format('drop trigger if exists guard_z_snap on public.%I', t); execute format('create trigger guard_z_snap after update on public.%I for each row execute function public.guard_t_snap()', t); end $$;

/* ---------- panel ---------- */
create or replace function public.admin_chat() returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ declare r jsonb; begin perform adm_check();
  select coalesce(jsonb_agg(to_jsonb(q)), '[]') into r from (select g.*, adm_nick(g.by_user) by_nick_, adm_nick(g.target) target_nick, (select s.name from shops s where s.id::text = g.shop) shop_name from guard_reports g order by (g.done_at is null) desc, coalesce(g.done_at, g.at) desc limit 150) q;
  return jsonb_build_object('v', 2, 'reports', r,
  'people', (select coalesce(jsonb_object_agg(x.id, jsonb_build_object('banned', coalesce((select banned from profiles where id = x.id), false), 'strikes', (select count(*) from guard_chat where user_id = x.id and not undone and act <> 'same' and at > now() - interval '30 days'), 'mute', (select until from guard_mutes where user_id = x.id and until > now()),
    'alarms', (select count(*) from guard_flags where user_id = x.id and status = 'open'), 'hit', (select count(*) from guard_reports where target = x.id and verdict = 'bad'), 'was', (select count(*) from guard_reports where target = x.id and done_at is not null), 'good', (select count(*) from guard_reports where by_user = x.id and verdict = 'bad'), 'miss', (select count(*) from guard_reports where by_user = x.id and verdict = 'no'))), '{}')
    from (select (e->>'target')::uuid id from jsonb_array_elements(r) e union select (e->>'by_user')::uuid from jsonb_array_elements(r) e) x),
  'strikes', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select c.*, adm_nick(c.user_id) who from guard_chat c order by c.id desc limit 150) q),
  'mutes', (select coalesce(jsonb_agg(jsonb_build_object('user_id', user_id, 'who', adm_nick(user_id), 'until', until, 'by_admin', by_admin) order by until), '[]') from guard_mutes where until > now())); end $$;
create or replace function public.admin_zgl(p_ids bigint[], p_verdict text, p_act text default null) returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare n int; t text; begin perform adm_check(); if p_verdict is null or p_verdict not in ('bad', 'no', 'open') then raise exception 'bad_kind'; end if;
  update guard_reports set done_at = case when p_verdict <> 'open' then now() end, done_by = case when p_verdict <> 'open' then auth.uid() end, verdict = nullif(p_verdict, 'open'), act = case when p_verdict = 'bad' then left(p_act, 20) end where id = any(p_ids); get diagnostics n = row_count;
  select string_agg(distinct adm_nick(target), ', ') into t from guard_reports where id = any(p_ids);
  if n > 0 then perform adm_write(case p_verdict when 'bad' then 'Zgłoszenie: kara' when 'no' then 'Zgłoszenie: bez kary' else 'Zgłoszenie otwarte ponownie' end, coalesce(t, '?')); end if; return n; end $$;
create or replace function public.admin_mute(p_user uuid, p_hours int) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); if p_hours not between 0 and 720 then raise exception 'bad_hours'; end if;
  if p_hours = 0 then delete from guard_mutes where user_id = p_user; else insert into guard_mutes(user_id, until, by_admin) values (p_user, now() + make_interval(hours => p_hours), true) on conflict (user_id) do update set until = excluded.until, by_admin = true; end if;
  perform adm_write(case when p_hours = 0 then 'Czat: koniec ciszy' else 'Czat: cisza na ' || p_hours || ' godz.' end, adm_nick(p_user)); end $$;
create or replace function public.admin_strike_undo(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid; a text; begin perform adm_check(); update guard_chat set undone = true where id = p_id and not undone returning user_id, act into u, a; if u is null then return; end if;
  if a in ('h1', 'd1') then delete from guard_mutes where user_id = u and not by_admin; end if; perform adm_write('Czat: cofnięta kara', adm_nick(u)); end $$;
create or replace function public.admin_snaps(p_user uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); return jsonb_build_object('list', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select id, kind, rule, day, level, money, xp, at from guard_snaps where user_id = p_user order by id desc) q),
  'wait', exists (select 1 from guard_restores where user_id = p_user and applied_at is null), 'mute', (select until from guard_mutes where user_id = p_user and until > now()), 'strikes', (select count(*) from guard_chat where user_id = p_user and not undone and act <> 'same' and at > now() - interval '30 days')); end $$;
create or replace function public.admin_restore(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare s guard_snaps; c jsonb; begin perform adm_check(); select * into s from guard_snaps where id = p_id; if not found then raise exception 'not_found_row'; end if;
  execute format('select to_jsonb(state) from public.%I where user_id::text = $1', guard_solo_table()) into c using s.user_id::text; if c is not null then perform guard_snap(s.user_id, 'undo', null, c); end if;
  delete from guard_restores where user_id = s.user_id and applied_at is null; insert into guard_restores(user_id, day, state, by_user) values (s.user_id, s.day, s.state, auth.uid());
  perform adm_write('Cofnięty zapis gracza', adm_nick(s.user_id) || ': dzień ' || coalesce(s.day::text, '?') || ', kasa ' || coalesce(round(s.money)::text, '?')); end $$;
create or replace function public.admin_restore_cancel(p_user uuid) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); delete from guard_restores where user_id = p_user and applied_at is null; perform adm_write('Odwołane cofnięcie zapisu', adm_nick(p_user)); end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure sig, p.proname n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname in ('guard_word_bad', 'guard_mask', 'guard_t_chat', 'guard_t_shopname', 'guard_shop_sweep', 'guard_ban_back', 'guard_t_device', 'guard_snap', 'guard_t_snap', 'guard_t_restored', 'chat_me', 'my_restore', 'report_player', 'admin_chat', 'admin_zgl', 'admin_mute', 'admin_strike_undo', 'admin_snaps', 'admin_restore', 'admin_restore_cancel')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig); if f.n not like 'guard%' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop; end $$;

notify pgrst, 'reload schema';
select 'Gotowe! Oddane nicki: ' || public.guard_nick_back() || ', zmienione nicki: ' || public.guard_nick_sweep() || ', zmienione nazwy lombardów: ' || public.guard_shop_sweep() as wynik;
