-- Lombix: blokada wulgarnych nicków. Wklej całość w Supabase → SQL Editor → Run. Można wkleić ponownie.
-- Guard zmienia zły nick na „Bez nicku”, a gracz przy wejściu do gry musi wybrać nowy. Kont i zapisów gry nie rusza.
do $$ begin if to_regprocedure('public.adm_check()') is null or to_regprocedure('public.adm_write(text,text)') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if; end $$;

create table if not exists public.guard_words (w text not null, kind text not null check (kind in ('bad', 'ok', 'tok', 'raw', 'cfg')), own boolean not null default false, at timestamptz not null default now(), primary key (w, kind));
create table if not exists public.guard_nicks (id bigint generated always as identity primary key, user_id uuid not null, old text not null, why text not null default 'auto', at timestamptz not null default now(), fixed text, fixed_at timestamptz);
create index if not exists guard_nicks_user on public.guard_nicks(user_id, id desc);
alter table public.guard_words enable row level security; alter table public.guard_nicks enable row level security;
revoke all on public.guard_words, public.guard_nicks from anon, authenticated;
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
  ('cyc','tok'), ('cyce','tok'), ('cycek','tok'), ('czwl','tok'), ('dick','tok'), ('dik','tok'), ('fag','tok'), ('fagot','tok'), ('fuk','tok'), ('gej','tok'),
  ('geje','tok'), ('heil','tok'), ('hoe','tok'), ('hoj','tok'), ('hoje','tok'), ('horny','tok'), ('huy','tok'), ('krw','tok'), ('kwel','tok'), ('lesbijka','tok'),
  ('penis','tok'), ('pipa','tok'), ('pipka','tok'), ('rape','tok'), ('seks','tok'), ('seksi','tok'), ('sex','tok'), ('sexi','tok'), ('sexy','tok'), ('sman','tok'),
  ('suka','tok'), ('suki','tok'), ('szon','tok'), ('szonek','tok'), ('szony','tok'), ('tit','tok'), ('tits','tok'), ('zyd','tok'),
  ('kkk','raw'), ('1488','raw'), ('hh88','raw'), ('88hh','raw')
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
notify pgrst, 'reload schema';
select 'Gotowe! Oddane nicki: ' || public.guard_nick_back() || ', zmienione nicki: ' || public.guard_nick_sweep() as wynik;
