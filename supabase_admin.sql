-- =====================================================================
--  Lombard Drugie Życie: dodatek do bazy dla panelu admina
--  Jak użyć: Supabase > SQL Editor > New query > wklej całość > Run.
--  Można uruchamiać wiele razy. Niczego nie usuwa ani nie zmienia
--  w istniejących tabelach, dodaje tylko nowe tabele adm_* i funkcje.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.is_admin()') is null or to_regclass('public.profiles') is null then
    raise exception 'Najpierw musi być wgrana podstawowa baza gry (brak is_admin albo profiles).';
  end if;
end $$;

-- ---------- tabele ----------
create table if not exists public.adm_online (
  visitor text primary key, user_id uuid, seen timestamptz not null default now(), info jsonb not null default '{}');
create index if not exists adm_online_seen on public.adm_online (seen);
create table if not exists public.adm_hour (h timestamptz primary key, peak int not null default 0);
create table if not exists public.adm_config (key text primary key, value jsonb not null, updated_at timestamptz not null default now());
create table if not exists public.adm_codes (
  code text primary key, money int not null default 0, xp int not null default 0, max_uses int, uses int not null default 0,
  active boolean not null default true, note text not null default '', expires_at timestamptz, created_at timestamptz not null default now());
create table if not exists public.adm_code_use (
  code text not null references public.adm_codes(code) on delete cascade, user_id uuid not null, at timestamptz not null default now(), primary key (code, user_id));
create table if not exists public.adm_inbox (
  id bigint generated always as identity primary key, user_id uuid, title text not null, body text not null default '',
  money int not null default 0, xp int not null default 0, created_at timestamptz not null default now(), expires_at timestamptz not null);
create index if not exists adm_inbox_user on public.adm_inbox (user_id);
create table if not exists public.adm_inbox_read (
  msg_id bigint not null references public.adm_inbox(id) on delete cascade, user_id uuid not null, at timestamptz not null default now(), primary key (msg_id, user_id));
create table if not exists public.adm_reports (
  id bigint generated always as identity primary key, user_id uuid not null, kind text not null, body text not null, info jsonb not null default '{}',
  status text not null default 'new', reply text, created_at timestamptz not null default now());
create index if not exists adm_reports_user on public.adm_reports (user_id, created_at);
-- zgłoszenia jako rozmowa (tickety)
alter table public.adm_reports add column if not exists title text not null default '';
alter table public.adm_reports add column if not exists prio int not null default 1;
alter table public.adm_reports add column if not exists updated_at timestamptz not null default now();
alter table public.adm_reports add column if not exists user_new boolean not null default false;
alter table public.adm_reports add column if not exists admin_new boolean not null default false;
alter table public.adm_reports add column if not exists shot text;
create table if not exists public.adm_report_msgs (
  id bigint generated always as identity primary key, report_id bigint not null references public.adm_reports(id) on delete cascade,
  from_admin boolean not null, author uuid, body text not null, created_at timestamptz not null default now());
create index if not exists adm_report_msgs_r on public.adm_report_msgs (report_id);
insert into public.adm_report_msgs (report_id, from_admin, body, created_at)
  select r.id, true, r.reply, r.created_at from public.adm_reports r where r.reply is not null and not exists (select 1 from public.adm_report_msgs m where m.report_id = r.id);
create table if not exists public.adm_polls (
  id bigint generated always as identity primary key, question text not null, options jsonb not null, active boolean not null default true,
  created_at timestamptz not null default now(), ends_at timestamptz);
create table if not exists public.adm_votes (
  poll_id bigint not null references public.adm_polls(id) on delete cascade, voter text not null, option int not null, at timestamptz not null default now(), primary key (poll_id, voter));
create table if not exists public.adm_bans (user_id uuid primary key, reason text not null default '', until timestamptz, created_at timestamptz not null default now());
create table if not exists public.adm_audit (
  id bigint generated always as identity primary key, admin_id uuid, action text not null, detail text not null default '', at timestamptz not null default now());

-- Nikt nie czyta tych tabel bezpośrednio. Dostęp jest tylko przez funkcje niżej.
do $$ declare t text; begin
  foreach t in array array['adm_online','adm_hour','adm_config','adm_codes','adm_code_use','adm_inbox','adm_inbox_read','adm_reports','adm_report_msgs','adm_polls','adm_votes','adm_bans','adm_audit'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- ---------- pomocnicze ----------
create or replace function public.adm_check() returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
begin if auth.uid() is null or public.is_admin() is not true then raise exception 'not_admin'; end if; end $$;

create or replace function public.adm_write(p_action text, p_detail text) returns void language sql security definer set search_path = public, pg_temp as $$
  insert into adm_audit (admin_id, action, detail) values (auth.uid(), left(p_action, 60), left(coalesce(p_detail, ''), 300)) $$;

create or replace function public.adm_nick(p_user uuid) returns text language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select nick from profiles where id = p_user), '?') $$;

create or replace function public.adm_poll_json(p_id bigint, p_voter text) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('id', p.id, 'question', p.question, 'options', p.options, 'active', p.active, 'created_at', p.created_at, 'ends_at', p.ends_at,
    'mine', (select v.option from adm_votes v where v.poll_id = p.id and v.voter = p_voter),
    'votes', (select jsonb_agg((select count(*) from adm_votes v where v.poll_id = p.id and v.option = o.i - 1) order by o.i)
              from jsonb_array_elements(p.options) with ordinality as o(x, i)))
  from adm_polls p where p.id = p_id $$;

-- ---------- gra: funkcje dla graczy ----------
-- Jedno wywołanie co 2 minuty: liczy graczy online i zwraca wiadomości, ankietę, przerwę techniczną i blokadę.
create or replace function public.game_ping(p_visitor text, p_info jsonb default '{}') returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); n int; b adm_bans; pid bigint; r jsonb := '{}'; isb boolean;
begin
  if p_visitor is null or p_visitor !~ '^[a-z0-9]{6,40}$' then return r; end if;
  if p_info is null or jsonb_typeof(p_info) <> 'object' or length(p_info::text) > 400 then p_info := '{}'; end if;
  insert into adm_online (visitor, user_id, seen, info) values (p_visitor, u, now(), p_info)
    on conflict (visitor) do update set user_id = excluded.user_id, seen = now(), info = excluded.info;
  select count(*) into n from adm_online where seen > now() - interval '3 minutes';
  insert into adm_hour (h, peak) values (date_trunc('hour', now()), n)
    on conflict (h) do update set peak = excluded.peak where adm_hour.peak < excluded.peak;
  if random() < .005 then delete from adm_online where seen < now() - interval '30 days'; delete from adm_hour where h < now() - interval '90 days';
    update adm_reports set shot = null where shot is not null and status = 'done' and updated_at < now() - interval '30 days'; end if;

  r := jsonb_build_object('maint', (select value from adm_config where key = 'maint'));
  select id into pid from adm_polls where active and (ends_at is null or ends_at > now()) order by id desc limit 1;
  if pid is not null then r := r || jsonb_build_object('poll', adm_poll_json(pid, coalesce(u::text, p_visitor))); end if;

  if u is not null then
    select * into b from adm_bans where user_id = u;
    if found then
      select banned into isb from profiles where id = u;
      if b.until is not null and b.until < now() then
        begin update profiles set banned = false where id = u; delete from adm_bans where user_id = u; r := r || '{"unbanned":true}'; exception when others then null; end;
      elsif isb is true then r := r || jsonb_build_object('ban', jsonb_build_object('reason', b.reason, 'until', b.until));
      end if;
    end if;
    r := r || jsonb_build_object('tickets', (select count(*) from adm_reports where user_id = u and user_new));
    r := r || jsonb_build_object('inbox', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'title', m.title, 'body', m.body, 'money', m.money, 'xp', m.xp, 'at', m.created_at) order by m.id)
      from adm_inbox m where (m.user_id = u or m.user_id is null) and m.expires_at > now()
        and not exists (select 1 from adm_inbox_read x where x.msg_id = m.id and x.user_id = u)), '[]'));
  end if;
  return r;
end $$;

create or replace function public.inbox_take(p_id bigint) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); m adm_inbox;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  select * into m from adm_inbox where id = p_id and (user_id = u or user_id is null) and expires_at > now();
  if not found then return null; end if;
  insert into adm_inbox_read (msg_id, user_id) values (p_id, u) on conflict do nothing;
  if not found then return null; end if;
  return jsonb_build_object('money', m.money, 'xp', m.xp);
end $$;

create or replace function public.redeem_code(p_code text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); c adm_codes;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  select * into c from adm_codes where code = upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g')) for update;
  if not found or not c.active then raise exception 'code_bad'; end if;
  if c.expires_at is not null and c.expires_at < now() then raise exception 'code_expired'; end if;
  if exists (select 1 from adm_code_use where code = c.code and user_id = u) then raise exception 'code_used'; end if;
  if c.max_uses is not null and c.uses >= c.max_uses then raise exception 'code_empty'; end if;
  insert into adm_code_use (code, user_id) values (c.code, u);
  update adm_codes set uses = uses + 1 where code = c.code;
  return jsonb_build_object('money', c.money, 'xp', c.xp);
end $$;

create or replace function public.send_report(p_kind text, p_text text, p_info jsonb default '{}') returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if length(trim(coalesce(p_text, ''))) < 5 then raise exception 'report_short'; end if;
  if (select count(*) from adm_reports where user_id = u and created_at > now() - interval '1 day') >= 5 then raise exception 'report_limit'; end if;
  insert into adm_reports (user_id, kind, body, info) values (u, case when p_kind in ('bug', 'idea', 'player', 'other') then p_kind else 'other' end, left(trim(p_text), 1000),
    case when length(coalesce(p_info, '{}')::text) > 400 then '{}'::jsonb else coalesce(p_info, '{}') end);
end $$;

-- ---------- zgłoszenia (tickety) ----------
create or replace function public.adm_ticket_json(r public.adm_reports) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('id', r.id, 'user_id', r.user_id, 'kind', r.kind, 'title', r.title, 'body', r.body, 'status', r.status, 'prio', r.prio, 'created_at', r.created_at, 'updated_at', r.updated_at,
    'user_new', r.user_new, 'admin_new', r.admin_new, 'shot', r.shot is not null,
    'msgs', coalesce((select jsonb_agg(jsonb_build_object('a', m.from_admin, 'body', m.body, 'at', m.created_at) order by m.id) from adm_report_msgs m where m.report_id = r.id), '[]')) $$;

create or replace function public.ticket_new(p_kind text, p_title text, p_text text, p_info jsonb default '{}', p_shot text default null) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid(); i bigint;
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if length(trim(coalesce(p_title, ''))) < 3 or length(trim(coalesce(p_text, ''))) < 5 then raise exception 'report_short'; end if;
  if (select count(*) from adm_reports where user_id = u and created_at > now() - interval '1 day') >= 5 then raise exception 'report_limit'; end if;
  if p_shot is not null and (length(p_shot) > 400000 or p_shot !~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$') then p_shot := null; end if;
  insert into adm_reports (user_id, kind, title, body, info, shot) values (u, case when p_kind in ('bug', 'help', 'account', 'idea', 'player', 'other') then p_kind else 'other' end, left(trim(p_title), 80), left(trim(p_text), 1500),
    case when p_info is null or jsonb_typeof(p_info) <> 'object' or length(p_info::text) > 2000 then '{}'::jsonb else p_info end, p_shot) returning id into i;
  return i;
end $$;

create or replace function public.my_tickets() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select jsonb_agg(adm_ticket_json(q) - 'prio' - 'admin_new' order by q.updated_at desc) from (select * from adm_reports where user_id = auth.uid() order by updated_at desc limit 30) q), '[]') $$;

create or replace function public.ticket_read(p_id bigint) returns void language sql security definer set search_path = public, pg_temp as $$
  update adm_reports set user_new = false where id = p_id and user_id = auth.uid() $$;

create or replace function public.ticket_reply(p_id bigint, p_text text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'not_authenticated'; end if;
  if length(trim(coalesce(p_text, ''))) < 1 then raise exception 'report_short'; end if;
  if not exists (select 1 from adm_reports where id = p_id and user_id = u) then raise exception 'not_found_row'; end if;
  if (select count(*) from adm_report_msgs where author = u and not from_admin and created_at > now() - interval '1 day') >= 30 then raise exception 'reply_limit'; end if;
  insert into adm_report_msgs (report_id, from_admin, author, body) values (p_id, false, u, left(trim(p_text), 1000));
  update adm_reports set admin_new = true, user_new = false, updated_at = now(), status = case when status = 'done' then 'work' else status end where id = p_id;
end $$;

create or replace function public.ticket_close(p_id bigint) returns void language sql security definer set search_path = public, pg_temp as $$
  update adm_reports set status = 'done', user_new = false, updated_at = now() where id = p_id and user_id = auth.uid() $$;

create or replace function public.admin_tickets() returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(adm_ticket_json(q) || jsonb_build_object('nick', adm_nick(q.user_id), 'info', q.info)) from
  (select * from adm_reports order by (status = 'done'), (status = 'new' or admin_new) desc, prio desc, updated_at desc limit 300) q), '[]'); end $$;

create or replace function public.admin_ticket_shot(p_id bigint) returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return (select shot from adm_reports where id = p_id); end $$;

create or replace function public.admin_ticket_reply(p_id bigint, p_text text, p_status text, p_money int default 0) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r adm_reports; m int := least(greatest(coalesce(p_money, 0), 0), 10000000);
begin
  perform adm_check();
  if length(trim(coalesce(p_text, ''))) < 1 then raise exception 'reply_empty'; end if;
  if p_status not in ('new', 'work', 'done') then raise exception 'bad_status'; end if;
  update adm_reports set status = p_status, admin_new = false, user_new = true, updated_at = now() where id = p_id returning * into r;
  if not found then raise exception 'not_found_row'; end if;
  insert into adm_report_msgs (report_id, from_admin, author, body) values (p_id, true, auth.uid(), left(trim(p_text), 1000));
  if m > 0 then insert into adm_inbox (user_id, title, body, money, expires_at) values (r.user_id, 'Nagroda za zgłoszenie', 'Dzięki za pomoc przy grze!', m, now() + interval '60 days'); end if;
  perform adm_write('Odpowiedź na zgłoszenie', '#' || p_id || ', ' || adm_nick(r.user_id) || case when m > 0 then ', nagroda ' || m || ' zł' else '' end);
end $$;

create or replace function public.admin_ticket_set(p_id bigint, p_status text, p_prio int) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); if p_status not in ('new', 'work', 'done') then raise exception 'bad_status'; end if;
  update adm_reports set status = p_status, prio = least(greatest(coalesce(p_prio, 1), 0), 2), admin_new = false where id = p_id; end $$;

create or replace function public.admin_ticket_delete(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); delete from adm_reports where id = p_id; perform adm_write('Usunięte zgłoszenie', '#' || p_id); end $$;

create or replace function public.vote_poll(p_poll bigint, p_option int, p_visitor text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v text := coalesce(auth.uid()::text, p_visitor); p adm_polls;
begin
  if v is null or length(v) not between 6 and 40 then raise exception 'bad_visitor'; end if;
  select * into p from adm_polls where id = p_poll and active and (ends_at is null or ends_at > now());
  if not found or p_option is null or p_option < 0 or p_option >= jsonb_array_length(p.options) then raise exception 'poll_closed'; end if;
  insert into adm_votes (poll_id, voter, option) values (p_poll, v, p_option) on conflict do nothing;
  return adm_poll_json(p_poll, v);
end $$;

-- ---------- panel admina ----------
create or replace function public.admin_extra() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare x uuid;
begin
  perform adm_check();
  for x in select user_id from adm_bans where until < now() loop
    begin perform public.admin_set_ban(p_user => x, p_ban => false); delete from adm_bans where user_id = x; exception when others then null; end;
  end loop;
  delete from adm_bans b using profiles p where p.id = b.user_id and p.banned is not true;
  return jsonb_build_object(
    'online', (select count(*) from adm_online where seen > now() - interval '3 minutes'),
    'online_users', coalesce((select jsonb_agg(jsonb_build_object('id', o.user_id, 'nick', adm_nick(o.user_id), 'info', o.info)) from
        (select distinct on (user_id) user_id, info from adm_online where user_id is not null and seen > now() - interval '3 minutes' order by user_id, seen desc limit 40) o), '[]'),
    'hours', coalesce((select jsonb_agg(jsonb_build_object('h', h, 'peak', peak) order by h) from adm_hour where h > now() - interval '24 hours'), '[]'),
    'peak_all', (select jsonb_build_object('h', h, 'peak', peak) from adm_hour order by peak desc, h desc limit 1),
    'seen_24h', (select count(*) from adm_online where seen > now() - interval '1 day'),
    'builds', coalesce((select jsonb_agg(jsonb_build_object('build', b, 'n', n) order by n desc) from (select left(info->>'build', 12) b, count(*) n from adm_online where seen > now() - interval '1 day' group by 1 order by 2 desc limit 6) q), '[]'),
    'phones', (select count(*) from adm_online where seen > now() - interval '1 day' and info->>'dev' = 'phone'),
    'installed', (select count(*) from adm_online where seen > now() - interval '1 day' and info->>'app' = '1'),
    'reports_new', (select count(*) from adm_reports where status = 'new' or admin_new),
    'config', coalesce((select jsonb_object_agg(key, value) from adm_config), '{}'),
    'bans', coalesce((select jsonb_agg(jsonb_build_object('user_id', user_id, 'reason', reason, 'until', until)) from adm_bans), '[]'));
end $$;

create or replace function public.admin_reports() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(to_jsonb(q)) from (select r.*, adm_nick(r.user_id) as nick from adm_reports r order by (r.status = 'new') desc, r.id desc limit 200) q), '[]'); end $$;

create or replace function public.admin_report_done(p_id bigint, p_done boolean, p_reply text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r adm_reports; t text := nullif(trim(coalesce(p_reply, '')), '');
begin
  perform adm_check();
  update adm_reports set status = case when p_done then 'done' else 'new' end, reply = coalesce(left(t, 600), reply) where id = p_id returning * into r;
  if not found then raise exception 'not_found_row'; end if;
  if t is not null then
    insert into adm_inbox (user_id, title, body, expires_at) values (r.user_id, 'Odpowiedź na Twoje zgłoszenie', left(t, 600), now() + interval '60 days');
    perform adm_write('Odpowiedź na zgłoszenie', adm_nick(r.user_id));
  end if;
end $$;

create or replace function public.admin_message(p_user uuid, p_title text, p_body text, p_money int default 0, p_xp int default 0, p_days int default 14) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform adm_check();
  if length(trim(coalesce(p_title, ''))) < 2 then raise exception 'title_short'; end if;
  insert into adm_inbox (user_id, title, body, money, xp, expires_at) values (p_user, left(trim(p_title), 80), left(trim(coalesce(p_body, '')), 600),
    least(greatest(coalesce(p_money, 0), 0), 10000000), least(greatest(coalesce(p_xp, 0), 0), 100000), now() + make_interval(days => least(greatest(coalesce(p_days, 14), 1), 90)));
  perform adm_write('Wiadomość', case when p_user is null then 'Do wszystkich' else 'Do: ' || adm_nick(p_user) end || ', ' || left(trim(p_title), 80) || case when coalesce(p_money, 0) > 0 then ', ' || p_money || ' zł' else '' end);
end $$;

create or replace function public.admin_messages() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(to_jsonb(q)) from (select m.*, case when m.user_id is null then null else adm_nick(m.user_id) end as nick,
  (select count(*) from adm_inbox_read x where x.msg_id = m.id) as reads from adm_inbox m order by m.id desc limit 100) q), '[]'); end $$;

create or replace function public.admin_message_delete(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); delete from adm_inbox where id = p_id; perform adm_write('Cofnięta wiadomość', '#' || p_id); end $$;

create or replace function public.admin_codes() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(to_jsonb(c) order by c.created_at desc) from adm_codes c), '[]'); end $$;

create or replace function public.admin_code_add(p_code text, p_money int, p_xp int, p_max int, p_days int, p_note text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
begin
  perform adm_check();
  if c !~ '^[A-Z0-9]{3,20}$' then raise exception 'code_format'; end if;
  if coalesce(p_money, 0) <= 0 and coalesce(p_xp, 0) <= 0 then raise exception 'code_no_prize'; end if;
  insert into adm_codes (code, money, xp, max_uses, note, expires_at) values (c, least(greatest(coalesce(p_money, 0), 0), 10000000), least(greatest(coalesce(p_xp, 0), 0), 100000),
    case when p_max > 0 then p_max end, left(coalesce(p_note, ''), 100), case when p_days > 0 then now() + make_interval(days => least(p_days, 3650)) end);
  perform adm_write('Nowy kod', c);
exception when unique_violation then raise exception 'code_exists';
end $$;

create or replace function public.admin_code_set(p_code text, p_active boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); update adm_codes set active = p_active where code = p_code; perform adm_write(case when p_active then 'Włączony kod' else 'Wyłączony kod' end, p_code); end $$;

create or replace function public.admin_code_delete(p_code text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); delete from adm_codes where code = p_code; perform adm_write('Usunięty kod', p_code); end $$;

create or replace function public.admin_polls() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(adm_poll_json(q.id, null) order by q.id desc) from (select id from adm_polls order by id desc limit 50) q), '[]'); end $$;

create or replace function public.admin_poll_add(p_question text, p_options jsonb, p_days int) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o jsonb;
begin
  perform adm_check();
  if length(trim(coalesce(p_question, ''))) < 5 or p_options is null or jsonb_typeof(p_options) <> 'array' then raise exception 'poll_format'; end if;
  select jsonb_agg(left(trim(x), 80) order by i) into o from jsonb_array_elements_text(p_options) with ordinality as e(x, i) where trim(x) <> '';
  if coalesce(jsonb_array_length(o), 0) not between 2 and 6 then raise exception 'poll_format'; end if;
  update adm_polls set active = false where active;
  insert into adm_polls (question, options, ends_at) values (left(trim(p_question), 160), o, case when p_days > 0 then now() + make_interval(days => least(p_days, 365)) end);
  perform adm_write('Nowa ankieta', left(trim(p_question), 160));
end $$;

create or replace function public.admin_poll_set(p_id bigint, p_active boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); if p_active then update adm_polls set active = false where active; end if;
  update adm_polls set active = p_active, ends_at = case when p_active and ends_at < now() then null else ends_at end where id = p_id; perform adm_write(case when p_active then 'Wznowiona ankieta' else 'Zakończona ankieta' end, '#' || p_id); end $$;

create or replace function public.admin_poll_delete(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); delete from adm_polls where id = p_id; perform adm_write('Usunięta ankieta', '#' || p_id); end $$;

create or replace function public.admin_ban_for(p_user uuid, p_days int, p_reason text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform adm_check(); if p_user = auth.uid() then raise exception 'cannot_self'; end if;
  perform public.admin_set_ban(p_user => p_user, p_ban => true);
  insert into adm_bans (user_id, reason, until) values (p_user, left(trim(coalesce(p_reason, '')), 200), case when p_days > 0 then now() + make_interval(days => least(p_days, 3650)) end)
    on conflict (user_id) do update set reason = excluded.reason, until = excluded.until, created_at = now();
  perform adm_write('Blokada', adm_nick(p_user) || case when p_days > 0 then ', dni: ' || p_days else ', na stałe' end || coalesce(', ' || nullif(trim(p_reason), ''), ''));
end $$;

create or replace function public.admin_set_config(p_key text, p_value jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform adm_check(); if p_key <> 'maint' or p_value is null or length(p_value::text) > 1000 then raise exception 'bad_config'; end if;
  insert into adm_config (key, value) values (p_key, p_value) on conflict (key) do update set value = excluded.value, updated_at = now();
  perform adm_write('Przerwa techniczna', case when (p_value->>'on')::boolean then 'Włączona' else 'Wyłączona' end);
end $$;

-- Podgląd zapisu solo. Sam znajduje tabelę z zapisami (kolumny user_id i state).
create or replace function public.admin_solo(p_user uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text; s jsonb;
begin
  perform adm_check();
  select c.table_name into t from information_schema.columns c join information_schema.columns k on k.table_schema = c.table_schema and k.table_name = c.table_name and k.column_name = 'user_id'
    where c.table_schema = 'public' and c.column_name = 'state' and c.data_type in ('jsonb', 'json') and c.table_name <> 'shops' order by (c.table_name like '%solo%') desc limit 1;
  if t is null then raise exception 'no_solo_table'; end if;
  execute format('select to_jsonb(state) from public.%I where user_id::text = $1 limit 1', t) into s using p_user::text;
  if s is null then return null; end if;
  return jsonb_build_object('day', s->'day', 'money', s->'money', 'level', s->'level', 'xp', s->'xp', 'rep', s->'rep', 'diff', s->'diff', 'debt', s->'debt', 'stats', s->'stats',
    'shelf', case when jsonb_typeof(s->'shelf') = 'array' then jsonb_array_length(s->'shelf') else 0 end, 'pawns', case when jsonb_typeof(s->'pawns') = 'array' then jsonb_array_length(s->'pawns') else 0 end);
end $$;

-- Usuwa wyniki gracza z rankingu. Sam znajduje tabelę wyników (kolumny user_id, kind i score).
create or replace function public.admin_delete_score(p_user uuid, p_kind text) returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare t text; n int; k int;
begin
  perform adm_check(); if p_kind not in ('week', 'daily') then raise exception 'bad_kind'; end if;
  select min(q.table_name), count(*) into t, k from (select c.table_name from information_schema.columns c join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
    where c.table_schema = 'public' and c.column_name in ('user_id', 'kind', 'score') group by 1 having count(distinct c.column_name) = 3) q;
  if k <> 1 then raise exception 'no_score_table'; end if;
  execute format('delete from public.%I where user_id::text = $1 and kind::text = $2', t) using p_user::text, p_kind; get diagnostics n = row_count;
  perform adm_write('Usunięty wynik', adm_nick(p_user) || case p_kind when 'week' then ', ranking tygodnia' else ', wyzwanie dnia' end); return n;
end $$;

create or replace function public.admin_log_action(p_action text, p_detail text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); perform adm_write(p_action, p_detail); end $$;

create or replace function public.admin_audit() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin perform adm_check(); return coalesce((select jsonb_agg(to_jsonb(q)) from (select a.id, a.action, a.detail, a.at, adm_nick(a.admin_id) as nick from adm_audit a order by a.id desc limit 100) q), '[]'); end $$;

-- ---------- uprawnienia ----------
do $$ declare f record; begin
  for f in select p.oid::regprocedure as sig, p.proname as n from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in (
    'adm_check','adm_write','adm_nick','adm_poll_json','game_ping','inbox_take','redeem_code','send_report','vote_poll','admin_extra','admin_reports','admin_report_done','admin_message','admin_messages',
    'admin_message_delete','admin_codes','admin_code_add','admin_code_set','admin_code_delete','admin_polls','admin_poll_add','admin_poll_set','admin_poll_delete','admin_ban_for','admin_set_config',
    'adm_ticket_json','ticket_new','my_tickets','ticket_read','ticket_reply','ticket_close','admin_tickets','admin_ticket_shot','admin_ticket_reply','admin_ticket_set','admin_ticket_delete','admin_solo','admin_delete_score','admin_log_action','admin_audit') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.n not like 'adm\_%' then execute format('grant execute on function %s to authenticated', f.sig); end if;
    if f.n in ('game_ping', 'vote_poll') then execute format('grant execute on function %s to anon', f.sig); end if;
  end loop;
end $$;

notify pgrst, 'reload schema';
select 'Gotowe! Odśwież panel admina.' as wynik;
