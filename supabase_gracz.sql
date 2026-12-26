-- Lombix: ustawianie salda, poziomu, reputacji i długu gracza z panelu. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje. Można wkleić ponownie.
-- Zmiana czeka w kolejce, a gra gracza sama ją odbiera. Dzięki temu telefon gracza nie nadpisze jej starym zapisem.

do $$ begin
  if to_regprocedure('public.adm_check()') is null or to_regprocedure('public.adm_write(text,text)') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if;
end $$;

create table if not exists public.player_edits (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  chg jsonb not null,                       -- np. {"money":{"op":"add","v":5000},"xp":{"op":"set","v":4000}}
  note text not null default '',            -- widzi ją gracz
  created_at timestamptz not null default now(),
  created_by uuid,
  applied_at timestamptz,
  cancelled_at timestamptz
);
create index if not exists player_edits_wait on public.player_edits(user_id, id) where applied_at is null and cancelled_at is null;
alter table public.player_edits enable row level security;  -- brak polityk: dostęp tylko przez funkcje niżej
revoke all on public.player_edits from anon, authenticated;

create or replace function public.pe_solo_table() returns text language sql stable security definer set search_path = public, pg_temp as
$$ select c.table_name from information_schema.columns c join information_schema.columns k on k.table_schema = c.table_schema and k.table_name = c.table_name and k.column_name = 'user_id'
     join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
     where c.table_schema = 'public' and c.column_name = 'state' and c.data_type in ('jsonb', 'json') and c.table_name <> 'shops' order by (c.table_name like '%solo%') desc limit 1 $$;

/* ---------- gracz: co na mnie czeka ---------- */
create or replace function public.my_player_edits() returns jsonb language sql stable security definer set search_path = public, pg_temp as
$$ select coalesce(jsonb_agg(jsonb_build_object('id', id, 'chg', chg, 'note', note) order by id), '[]') from player_edits where user_id = auth.uid() and applied_at is null and cancelled_at is null $$;

/* Gra dopisuje do zapisu numer ostatniej wykonanej zmiany (adm). Po zapisie zmiana jest odhaczana,
   a Guard dostaje nowy punkt odniesienia, żeby nie uznał jej za oszustwo. Nazwa wyzwalacza jest ważna: musi zadziałać przed guard_solo. */
create or replace function public.pe_applied() returns trigger language plpgsql security definer set search_path = public, pg_temp as
$$ declare j jsonb := to_jsonb(new); a text := j#>>'{state,adm}'; u uuid; n int; begin
  begin
    if a is null or a !~ '^\d{1,15}$' then return null; end if; u := (j->>'user_id')::uuid;
    update player_edits set applied_at = now() where user_id = u and id <= a::bigint and applied_at is null and cancelled_at is null; get diagnostics n = row_count;
    if n > 0 and to_regclass('public.guard_last') is not null then execute 'delete from public.guard_last where key = $1' using 'u:' || u; end if;
  exception when others then raise warning 'player_edits: %', sqlerrm; end;
  return null; end $$;
do $$ declare t text := public.pe_solo_table(); begin
  if t is null then raise exception 'Nie znalazłem tabeli z zapisami solo.'; end if;
  execute format('drop trigger if exists admin_edit on public.%I', t); execute format('create trigger admin_edit after insert or update on public.%I for each row execute function public.pe_applied()', t);
end $$;

/* ---------- panel ---------- */
create or replace function public.admin_player_state(p_user uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as
$$ declare s jsonb; begin perform adm_check();
  execute format('select to_jsonb(state) from public.%I where user_id::text = $1', pe_solo_table()) into s using p_user::text;
  return jsonb_build_object('save', case when s is null then null else jsonb_build_object('money', s->'money', 'xp', s->'xp', 'level', s->'level', 'rep', s->'rep', 'debt', s->'debt', 'day', s->'day') end,
    'edits', (select coalesce(jsonb_agg(to_jsonb(q)), '[]') from (select id, chg, note, created_at, applied_at, cancelled_at from player_edits where user_id = p_user order by id desc limit 15) q)); end $$;

create or replace function public.admin_player_edit(p_user uuid, p_chg jsonb, p_note text default '') returns bigint language plpgsql security definer set search_path = public, pg_temp as
$$ declare k text; e jsonb; v numeric; i bigint; begin perform adm_check();
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'not_found_row'; end if;
  if p_chg is null or jsonb_typeof(p_chg) <> 'object' or p_chg = '{}' then raise exception 'edit_empty'; end if;
  for k, e in select * from jsonb_each(p_chg) loop
    if k not in ('money', 'xp', 'rep', 'debt') or jsonb_typeof(e) <> 'object' or coalesce(e->>'op', '') not in ('set', 'add') or jsonb_typeof(e->'v') is distinct from 'number' then raise exception 'edit_bad'; end if;
    v := (e->>'v')::numeric;
    if v <> floor(v) or abs(v) > (case k when 'money' then 1000000000 when 'xp' then 20000000 when 'debt' then 1000000000 else 100 end) or (e->>'op' = 'set' and v < 0) then raise exception 'edit_range'; end if;
  end loop;
  if (select count(*) from player_edits where user_id = p_user and applied_at is null and cancelled_at is null) >= 20 then raise exception 'edit_many'; end if;
  insert into player_edits(user_id, chg, note, created_by) values (p_user, p_chg, left(trim(coalesce(p_note, '')), 200), auth.uid()) returning id into i;
  perform adm_write('Zmiana u gracza', adm_nick(p_user) || ': ' || (select string_agg(case key when 'money' then 'saldo' when 'xp' then 'doświadczenie' when 'rep' then 'reputacja' else 'dług' end || case value->>'op' when 'set' then ' = ' else ' ' || case when (value->>'v')::numeric < 0 then '' else '+' end end || (value->>'v'), ', ') from jsonb_each(p_chg)));
  return i; end $$;

create or replace function public.admin_player_edit_cancel(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as
$$ declare u uuid; begin perform adm_check();
  update player_edits set cancelled_at = now() where id = p_id and applied_at is null and cancelled_at is null returning user_id into u;
  if u is null then raise exception 'edit_done'; end if; perform adm_write('Cofnięta zmiana u gracza', adm_nick(u)); end $$;

revoke all on function public.pe_solo_table(), public.pe_applied(), public.my_player_edits(), public.admin_player_state(uuid), public.admin_player_edit(uuid, jsonb, text), public.admin_player_edit_cancel(bigint) from public, anon, authenticated;
grant execute on function public.my_player_edits(), public.admin_player_state(uuid), public.admin_player_edit(uuid, jsonb, text), public.admin_player_edit_cancel(bigint) to authenticated;
notify pgrst, 'reload schema';
select 'Gotowe! Odśwież panel admina.' as wynik;
