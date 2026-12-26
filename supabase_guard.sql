-- Lombix Guard: pilnuje, czy gracze nie oszukują. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje i nie zmienia zapisów graczy. Można wkleić ponownie.
-- Działa w bazie przy każdym zapisie gry, więc gracz nie może go wyłączyć. Sam nikogo nie blokuje.

do $$ begin
  if to_regprocedure('public.adm_check()') is null or to_regclass('public.adm_inbox_read') is null or to_regclass('public.adm_online') is null then
    raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).';
  end if;
end $$;

/* ---------- tabele ---------- */
create table if not exists public.guard_config (id int primary key default 1 check (id = 1), v jsonb not null default '{}', updated_at timestamptz not null default now());
insert into public.guard_config(id) values (1) on conflict do nothing;
create table if not exists public.guard_last (              -- ostatni znany stan: gracz solo (u:) albo wspólny lombard (s:)
  key text primary key, user_id uuid, shop text, day numeric, level numeric, money numeric, xp numeric, rep numeric, sold numeric, bought numeric, profit numeric,
  ledger numeric, other numeric, rpnl numeric, stock numeric, max_in numeric, checks bigint not null default 0, at timestamptz not null default now());
create index if not exists guard_last_user on public.guard_last(user_id);
create table if not exists public.guard_samples (key text not null, at timestamptz not null default now(), day numeric, level numeric, money numeric, xp numeric, profit numeric);
create index if not exists guard_samples_key on public.guard_samples(key, at desc);
create table if not exists public.guard_flags (
  id bigint generated always as identity primary key, user_id uuid, shop text, rule text not null, sev int not null check (sev between 1 and 3), info jsonb not null default '{}', n int not null default 1,
  status text not null default 'open' check (status in ('open', 'ok', 'bad')), note text not null default '', created_at timestamptz not null default now(), last_at timestamptz not null default now(), decided_by uuid, decided_at timestamptz);
create index if not exists guard_flags_user on public.guard_flags(user_id, last_at desc);
create index if not exists guard_flags_open on public.guard_flags(last_at desc) where status = 'open';
create table if not exists public.guard_people (user_id uuid primary key, trusted boolean not null default false, watch boolean not null default false, note text not null default '', updated_at timestamptz not null default now());
create table if not exists public.guard_devices (visitor text not null, user_id uuid not null, first_at timestamptz not null default now(), last_at timestamptz not null default now(), primary key (visitor, user_id));
create index if not exists guard_devices_user on public.guard_devices(user_id);
do $$ declare t text; begin
  foreach t in array array['guard_config', 'guard_last', 'guard_samples', 'guard_flags', 'guard_people', 'guard_devices'] loop
    execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;

/* ---------- pomocnicze ---------- */
create or replace function public.guard_num(j jsonb) returns numeric language sql immutable set search_path = public, pg_temp as
$$ select case when jsonb_typeof(j) = 'number' then (j #>> '{}')::numeric end $$;
create or replace function public.guard_level(x numeric) returns int language sql immutable set search_path = public, pg_temp as
$$ select count(*)::int from unnest(array[0, 600, 1800, 4000, 8000, 15000, 26000, 42000, 65000, 100000, 150000, 220000, 300000, 400000, 530000, 700000, 920000, 1200000, 1550000, 2000000, 2600000, 3400000, 4400000, 5700000, 7500000]::numeric[]) t where t <= x $$;
create or replace function public.guard_on(p_rule text) returns boolean language sql stable security definer set search_path = public, pg_temp as
$$ select coalesce((v->>'on')::boolean, true) and not coalesce(v->'off' ? p_rule, false) from guard_config where id = 1 $$;
-- czułość: 1 = zwykła, 2 = łagodna (mniej alarmów), 0.5 = ostra
create or replace function public.guard_k() returns numeric language sql stable security definer set search_path = public, pg_temp as
$$ select case v->>'sens' when 'low' then 2.5 when 'high' then .5 else 1 end from guard_config where id = 1 $$;
create or replace function public.guard_score_table() returns text language sql stable security definer set search_path = public, pg_temp as
$$ select case when count(*) = 1 then min(t) end from (select c.table_name t from information_schema.columns c join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
     where c.table_schema = 'public' and c.column_name in ('user_id', 'kind', 'score') and c.table_name not like 'guard%' group by 1 having count(distinct c.column_name) = 3) q $$;
create or replace function public.guard_solo_table() returns text language sql stable security definer set search_path = public, pg_temp as
$$ select c.table_name from information_schema.columns c join information_schema.columns k on k.table_schema = c.table_schema and k.table_name = c.table_name and k.column_name = 'user_id'
     join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
     where c.table_schema = 'public' and c.column_name = 'state' and c.data_type in ('jsonb', 'json') and c.table_name <> 'shops' order by (c.table_name like '%solo%') desc limit 1 $$;

create or replace function public.guard_add(p_user uuid, p_shop text, p_rule text, p_sev int, p_info jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare i bigint; t text; begin
  if not guard_on(p_rule) then return; end if;
  update guard_flags set n = n + 1, sev = greatest(sev, p_sev), info = p_info, last_at = now()
    where id = (select id from guard_flags where user_id is not distinct from p_user and shop is not distinct from p_shop and rule = p_rule and status = 'open' and last_at > now() - interval '12 hours' order by id desc limit 1) returning id into i;
  if i is null then insert into guard_flags(user_id, shop, rule, sev, info) values (p_user, p_shop, p_rule, p_sev, p_info); end if;
  if p_sev = 3 and p_shop is null and p_user is not null and (select (v->>'auto_rank')::boolean from guard_config where id = 1) then
    t := guard_score_table(); if t is not null then execute format('delete from public.%I where user_id::text = $1', t) using p_user::text; end if;
  end if;
end $$;

/* ---------- serce: porównanie nowego zapisu z poprzednim ---------- */
create or replace function public.guard_check(p_key text, p_user uuid, p_shop text, s jsonb, p_quiet boolean default false) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare l guard_last; k numeric := guard_k(); d numeric := guard_num(s->'day'); lv numeric := guard_num(s->'level'); m numeric := guard_num(s->'money'); x numeric := guard_num(s->'xp'); r numeric := guard_num(s->'rep');
  so numeric := coalesce(guard_num(s#>'{stats,sold}'), 0); bo numeric := coalesce(guard_num(s#>'{stats,bought}'), 0); pr numeric := coalesce(guard_num(s#>'{stats,profit}'), 0); rp numeric := coalesce(guard_num(s#>'{trade,rpnl}'), 0);
  has boolean := jsonb_typeof(s#>'{fin,d}') = 'object'; led numeric; oth numeric; dled numeric; doth numeric; mx numeric; st numeric; gm numeric := 0; gx numeric := 0; dm numeric; gap numeric; sl numeric; dd numeric; sec numeric; lc numeric := 0; hit boolean := false; watch boolean;
begin
  if jsonb_typeof(s) <> 'object' or d is null and s->'day' is null then return; end if;
  select * into l from guard_last where key = p_key;
  if found and l.at > now() - interval '2 seconds' and l.money is not distinct from m and l.day is not distinct from d then return; end if;
  st := case when jsonb_typeof(s->'shelf') = 'array' then (select coalesce(sum(coalesce(guard_num(i->'paid'), 0)), 0) from jsonb_array_elements(s->'shelf') i) else 0 end;
  if has then
    -- suma dziennika od bieżącego dnia; przy porównaniu liczymy też dni od poprzedniego zapisu
    select coalesce(sum(case when e.key ~ '^\d+$' and e.key::numeric >= d then t end), 0), coalesce(sum(case when e.key ~ '^\d+$' and e.key::numeric >= d then o end), 0), max(inn) into led, oth, mx
      from (select key, (select coalesce(sum(guard_num(value)), 0) from jsonb_each(case when jsonb_typeof(value->'i') = 'object' then value->'i' else '{}' end)) inn,
        (select coalesce(sum(guard_num(value)), 0) from jsonb_each(case when jsonb_typeof(value->'i') = 'object' then value->'i' else '{}' end)) - (select coalesce(sum(guard_num(value)), 0) from jsonb_each(case when jsonb_typeof(value->'o') = 'object' then value->'o' else '{}' end)) + coalesce(guard_num(value->'l'), 0) t,
        coalesce(guard_num(value#>'{i,other}'), 0) - coalesce(guard_num(value#>'{o,other}'), 0) o from jsonb_each(s#>'{fin,d}') where jsonb_typeof(value) = 'object') e;
    if l.key is not null then
      select coalesce(sum(t), 0), coalesce(sum(o), 0) into dled, doth from (select
        (select coalesce(sum(guard_num(value)), 0) from jsonb_each(case when jsonb_typeof(value->'i') = 'object' then value->'i' else '{}' end)) - (select coalesce(sum(guard_num(value)), 0) from jsonb_each(case when jsonb_typeof(value->'o') = 'object' then value->'o' else '{}' end)) + coalesce(guard_num(value->'l'), 0) t,
        coalesce(guard_num(value#>'{i,other}'), 0) - coalesce(guard_num(value#>'{o,other}'), 0) o from jsonb_each(s#>'{fin,d}') where key ~ '^\d+$' and key::numeric >= l.day and jsonb_typeof(value) = 'object') q;
      dled := dled - coalesce(l.ledger, 0); doth := doth - coalesce(l.other, 0);
    end if;
  end if;

  if not p_quiet and not exists (select 1 from guard_people where user_id = p_user and trusted) and not coalesce((select is_admin from profiles where id = p_user), false) then
    /* wartości, których gra nigdy sama nie ustawi */
    if m is null or m > 1e12 or m < -1e8 or lv is null or lv not between 1 and 25 or x is null or x < 0 or r not between 0 and 100 or d < 1 or d <> floor(d) then
      perform guard_add(p_user, p_shop, 'range', 3, jsonb_build_object('money', s->'money', 'level', s->'level', 'xp', s->'xp', 'rep', s->'rep', 'day', s->'day')); hit := true; end if;
    if lv > guard_level(coalesce(x, 0)) then
      perform guard_add(p_user, p_shop, 'xp_level', 3, jsonb_build_object('level', lv, 'should', guard_level(coalesce(x, 0)), 'xp', x)); hit := true; end if;
    if l.key is not null and m is not null and l.money is not null and d >= l.day then
      dd := d - l.day; sec := greatest(1, extract(epoch from now() - l.at)); dm := m - l.money;
      if p_shop is null then
        select coalesce(sum(i.money), 0), coalesce(sum(i.xp), 0) into gm, gx from adm_inbox_read q join adm_inbox i on i.id = q.msg_id where q.user_id = p_user and q.at > l.at - interval '1 hour';
        select gm + coalesce(sum(c.money), 0), gx + coalesce(sum(c.xp), 0) into gm, gx from adm_code_use q join adm_codes c on c.code = q.code where q.user_id = p_user and q.at > l.at - interval '1 hour';
      end if;
      select coalesce(sum(25000 * (g - 11)), 0) into lc from generate_series(greatest(l.level, 12)::int + 1, least(lv, 25)::int) g where g >= 13;
      if has and p_shop is null and l.ledger is not null then
        /* kasa urosła bardziej, niż mówi księga gry: ktoś podmienił zapis */
        gap := dm - dled; sl := k * (20000 + .05 * greatest(l.money, 0));
        if gap > sl then perform guard_add(p_user, p_shop, 'money_book', case when gap > sl * 5 then 3 else 2 end, jsonb_build_object('gap', round(gap), 'from', round(l.money), 'to', round(m), 'day', d)); hit := true; end if;
        /* duże wpływy bez źródła: nie sprzedaż, nie giełda, nie prezent i nie premia za poziom */
        gap := doth - greatest(rp - coalesce(l.rpnl, 0), 0) - gm - lc; sl := k * (60000 + 12000 * coalesce(lv, 1) * (dd + 1) + .25 * greatest(l.money, 0));
        if gap > sl then perform guard_add(p_user, p_shop, 'money_source', case when gap > sl * 5 then 3 else 2 end, jsonb_build_object('gap', round(gap), 'from', round(l.money), 'to', round(m), 'day', d)); hit := true; end if;
      else
        gap := dm - greatest(pr - coalesce(l.profit, 0), 0) - coalesce(l.stock, 0) - greatest(rp - coalesce(l.rpnl, 0), 0) - gm - lc; sl := k * (150000 + 25000 * coalesce(lv, 1) * (dd + 1) + .6 * greatest(l.money, 0));
        if gap > sl then perform guard_add(p_user, p_shop, 'money_source', case when gap > sl * 6 then 3 else 2 end, jsonb_build_object('gap', round(gap), 'from', round(l.money), 'to', round(m), 'day', d)); hit := true; end if;
      end if;
      /* doświadczenie bez handlu: gra daje je za zysk i zadania */
      gap := x - l.xp - gx - 1.6 * greatest(pr - coalesce(l.profit, 0), 0) - 2500 * greatest(so - l.sold + bo - l.bought, 0); sl := k * (40000 + 8000 * dd);
      if gap > sl then perform guard_add(p_user, p_shop, 'xp_jump', case when gap > sl * 6 then 3 else 2 end, jsonb_build_object('gap', round(gap), 'from', l.xp, 'to', x, 'sold', so - l.sold, 'day', d)); hit := true; end if;
      /* przyspieszony czas */
      if dd >= 3 and sec / dd < 5 / k then perform guard_add(p_user, p_shop, 'fast_days', 2, jsonb_build_object('days', dd, 'sec', round(sec), 'day', d)); hit := true; end if;
      if so - l.sold >= 60 and sec / (so - l.sold) < .5 / k then perform guard_add(p_user, p_shop, 'fast_sales', 2, jsonb_build_object('sold', so - l.sold, 'sec', round(sec), 'day', d)); hit := true; end if;
    elsif l.key is not null and d < l.day and d > 1 and p_shop is null then
      /* cofnięcie do starszego zapisu; samo w sobie bywa niewinne (drugie urządzenie) */
      perform guard_add(p_user, p_shop, 'rollback', 1, jsonb_build_object('from', l.day, 'to', d, 'lost', round(coalesce(l.money, 0) - coalesce(m, 0)))); hit := true;
    end if;
  end if;

  insert into guard_last as g (key, user_id, shop, day, level, money, xp, rep, sold, bought, profit, ledger, other, rpnl, stock, max_in, checks, at) values (p_key, p_user, p_shop, d, lv, m, x, r, so, bo, pr, led, oth, rp, st, mx, 1, now())
    on conflict (key) do update set user_id = excluded.user_id, day = excluded.day, level = excluded.level, money = excluded.money, xp = excluded.xp, rep = excluded.rep, sold = excluded.sold, bought = excluded.bought, profit = excluded.profit,
      ledger = excluded.ledger, other = excluded.other, rpnl = excluded.rpnl, stock = excluded.stock, max_in = excluded.max_in, checks = g.checks + 1, at = now();
  select g.watch into watch from guard_people g where g.user_id = p_user;
  if hit or not exists (select 1 from guard_samples where key = p_key and at > now() - case when watch then interval '1 minute' else interval '15 minutes' end) then
    insert into guard_samples(key, day, level, money, xp, profit) values (p_key, d, lv, m, x, pr); end if;
  if random() < .002 then delete from guard_samples where at < now() - interval '45 days'; delete from guard_flags where status = 'ok' and last_at < now() - interval '90 days'; end if;
end $$;

/* ---------- wyzwalacze; błąd Guarda nigdy nie może zepsuć zapisu gracza ---------- */
create or replace function public.guard_t_solo() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); begin
  begin if guard_on('') then perform guard_check('u:' || (j->>'user_id'), (j->>'user_id')::uuid, null, j->'state'); end if; exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;
create or replace function public.guard_t_shop() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); a boolean := false; begin
  begin select is_admin into a from profiles where id = auth.uid(); if guard_on('') then perform guard_check('s:' || (j->>'id'), auth.uid(), j->>'id', j->'state', auth.uid() is null or coalesce(a, false)); end if; exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;
create or replace function public.guard_t_score() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); u uuid; sc numeric; l guard_last; begin
  begin u := (j->>'user_id')::uuid; sc := guard_num(j->'score'); select * into l from guard_last where key = 'u:' || u;
    if j->>'kind' = 'week' and l.max_in is not null and sc > 50000 * guard_k() and sc > l.max_in * 1.3 and not exists (select 1 from guard_people where user_id = u and trusted) then
      perform guard_add(u, null, 'score', case when sc > l.max_in * 5 then 3 else 2 end, jsonb_build_object('score', sc, 'best', round(l.max_in))); end if;
  exception when others then raise warning 'guard: %', sqlerrm; end; return null; end $$;
create or replace function public.guard_t_online() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ begin
  begin if new.user_id is not null then insert into guard_devices(visitor, user_id) values (new.visitor, new.user_id) on conflict (visitor, user_id) do update set last_at = now() where guard_devices.last_at < now() - interval '1 hour'; end if; exception when others then null; end; return null; end $$;
do $$ declare t text; begin
  t := public.guard_solo_table();
  if t is null then raise exception 'Nie znalazłem tabeli z zapisami solo.'; end if;
  execute format('drop trigger if exists guard_solo on public.%I', t); execute format('create trigger guard_solo after insert or update on public.%I for each row execute function public.guard_t_solo()', t);
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'shops' and column_name = 'state') then
    drop trigger if exists guard_shop on public.shops; create trigger guard_shop after update on public.shops for each row when (old.state is distinct from new.state) execute function public.guard_t_shop(); end if;
  t := public.guard_score_table();
  if t is not null then execute format('drop trigger if exists guard_score on public.%I', t); execute format('create trigger guard_score after insert or update on public.%I for each row execute function public.guard_t_score()', t); end if;
  drop trigger if exists guard_online on public.adm_online; create trigger guard_online after insert or update on public.adm_online for each row execute function public.guard_t_online();
end $$;

/* ---------- panel ---------- */
create or replace function public.guard_risk(p_user uuid) returns int language sql stable security definer set search_path = public, pg_temp as
$$ select least(100, coalesce(sum(case status when 'bad' then 40 when 'open' then case sev when 3 then 50 when 2 then 22 else 5 end * case when last_at < now() - interval '14 days' then .4 else 1 end else 0 end), 0))::int from guard_flags where user_id = p_user and last_at > now() - interval '90 days' $$;

create or replace function public.admin_guard() returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); return jsonb_build_object(
  'config', (select v from guard_config where id = 1),
  'checks', (select coalesce(sum(checks), 0) from guard_last), 'fresh', (select count(*) from guard_last where at > now() - interval '1 day'),
  'flags', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select f.*, adm_nick(f.user_id) nick from guard_flags f order by (f.status = 'open') desc, f.sev desc, f.last_at desc limit 400) q),
  'players', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select l.user_id id, coalesce(p.nick, '?') nick, l.day, l.level, l.money, l.xp, l.rep, l.sold, l.profit, l.at, coalesce(p.banned, false) banned, guard_risk(l.user_id) risk, coalesce(g.trusted, false) trusted, coalesce(g.watch, false) watch, coalesce(g.note, '') note
     from guard_last l left join profiles p on p.id = l.user_id left join guard_people g on g.user_id = l.user_id where l.shop is null order by l.at desc limit 3000) q),
  'people', (select coalesce(jsonb_agg(to_jsonb(g)), '[]') from guard_people g),
  'links', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select visitor, max(last_at) last_at, jsonb_agg(jsonb_build_object('id', user_id, 'nick', adm_nick(user_id), 'banned', coalesce((select banned from profiles where id = user_id), false), 'at', last_at) order by last_at desc) users from guard_devices group by visitor having count(*) > 1 order by 2 desc limit 100) q),
  'days', (select jsonb_agg(jsonb_build_object('day', d::date, 'n', (select count(*) from guard_flags where (created_at at time zone 'Europe/Warsaw')::date = d::date)) order by d) from generate_series((now() at time zone 'Europe/Warsaw')::date - 13, (now() at time zone 'Europe/Warsaw')::date, interval '1 day') d)); end $$;

create or replace function public.admin_guard_player(p_user uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); return jsonb_build_object('last', (select to_jsonb(l) from guard_last l where key = 'u:' || p_user), 'risk', guard_risk(p_user),
  'person', (select to_jsonb(g) from guard_people g where user_id = p_user),
  'samples', (select coalesce(jsonb_agg(to_jsonb(q) order by q.at), '[]') from (select at, day, level, money, xp, profit from guard_samples where key = 'u:' || p_user order by at desc limit 400) q),
  'flags', (select coalesce(jsonb_agg(to_jsonb(f) order by f.last_at desc), '[]') from guard_flags f where user_id = p_user),
  'gifts', (select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]') from (select r.at, i.title t, i.money, i.xp from adm_inbox_read r join adm_inbox i on i.id = r.msg_id where r.user_id = p_user and (i.money > 0 or i.xp > 0) union all select u.at, 'Kod ' || c.code, c.money, c.xp from adm_code_use u join adm_codes c on c.code = u.code where u.user_id = p_user) q),
  'devices', (select coalesce(jsonb_agg(jsonb_build_object('at', d.last_at, 'first', d.first_at, 'info', (select info from adm_online o where o.visitor = d.visitor), 'others', (select coalesce(jsonb_agg(jsonb_build_object('id', x.user_id, 'nick', adm_nick(x.user_id))), '[]') from guard_devices x where x.visitor = d.visitor and x.user_id <> p_user)) order by d.last_at desc), '[]') from guard_devices d where d.user_id = p_user)); end $$;

create or replace function public.admin_guard_set(p_ids bigint[], p_status text, p_note text default '') returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare n int; begin perform adm_check(); if p_status not in ('open', 'ok', 'bad') then raise exception 'bad_status'; end if;
  update guard_flags set status = p_status, note = left(coalesce(p_note, ''), 300), decided_by = auth.uid(), decided_at = now() where id = any(p_ids); get diagnostics n = row_count;
  perform adm_write('Guard: ' || case p_status when 'ok' then 'fałszywy alarm' when 'bad' then 'potwierdzone oszustwo' else 'otwarte ponownie' end, coalesce((select string_agg(distinct adm_nick(user_id), ', ') from guard_flags where id = any(p_ids)), '') || ', alarmy: ' || n); return n; end $$;

create or replace function public.admin_guard_person(p_user uuid, p_trusted boolean default null, p_watch boolean default null, p_note text default null) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); insert into guard_people(user_id) values (p_user) on conflict do nothing;
  update guard_people set trusted = coalesce(p_trusted, trusted), watch = coalesce(p_watch, watch), note = left(coalesce(p_note, note), 1000), updated_at = now() where user_id = p_user;
  if p_trusted is not null then perform adm_write(case when p_trusted then 'Guard: zaufany gracz' else 'Guard: koniec zaufania' end, adm_nick(p_user)); end if;
  if p_watch is not null then perform adm_write(case when p_watch then 'Guard: obserwacja' else 'Guard: koniec obserwacji' end, adm_nick(p_user)); end if; end $$;

create or replace function public.admin_guard_config(p jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ begin perform adm_check(); if jsonb_typeof(p) <> 'object' or length(p::text) > 1000 or coalesce(p->>'sens', 'mid') not in ('low', 'mid', 'high') or jsonb_typeof(coalesce(p->'off', '[]')) <> 'array' then raise exception 'bad_config'; end if;
  update guard_config set v = jsonb_build_object('on', coalesce((p->>'on')::boolean, true), 'sens', coalesce(p->>'sens', 'mid'), 'auto_rank', coalesce((p->>'auto_rank')::boolean, false), 'off', coalesce(p->'off', '[]')), updated_at = now() where id = 1; perform adm_write('Guard: ustawienia', p::text); end $$;

-- sprawdza wszystkie obecne zapisy naraz (wartości niemożliwe) i zapamiętuje stan wyjściowy
create or replace function public.admin_guard_scan() returns int language plpgsql security definer set search_path = public, pg_temp as
$$ declare r record; n int := 0; b bigint; begin perform adm_check(); select count(*) into b from guard_flags where status = 'open';
  for r in execute format('select user_id::text u, to_jsonb(state) s from public.%I', guard_solo_table()) loop begin perform guard_check('u:' || r.u, r.u::uuid, null, r.s); n := n + 1; exception when others then null; end; end loop;
  perform adm_write('Guard: sprawdzenie wszystkich', 'zapisy: ' || n || ', nowe alarmy: ' || (select count(*) from guard_flags where status = 'open') - b); return n; end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure sig, p.proname n from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'guard\_%' or p.proname like 'admin\_guard%') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig); if f.n like 'admin%' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop; end $$;
notify pgrst, 'reload schema';
select 'Gotowe! Odśwież panel admina.' as wynik;
