-- Lombix: dodatkowe zabezpieczenia i sprawdzenie bazy. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje. Można wkleić ponownie. Na dole pokaże się tabela z wynikiem: zrób jej screen.

-- 1. Nikt nie nada sobie rangi admina ani nie zdejmie bana, pisząc prosto do tabeli (z pominięciem gry i panelu)
create or replace function public.sec_profiles() returns trigger language plpgsql set search_path = public, pg_temp as
$$ begin
  if current_user in ('anon', 'authenticated') then
    if tg_op = 'INSERT' then
      if coalesce((to_jsonb(new) ->> 'is_admin')::boolean, false) then raise exception 'not_admin'; end if;
    elsif (to_jsonb(new) -> 'is_admin') is distinct from (to_jsonb(old) -> 'is_admin') or (to_jsonb(new) -> 'banned') is distinct from (to_jsonb(old) -> 'banned') or (to_jsonb(new) -> 'id') is distinct from (to_jsonb(old) -> 'id') then raise exception 'not_admin'; end if;
  end if;
  return new; end $$;
revoke all on function public.sec_profiles() from public, anon, authenticated;
drop trigger if exists sec_profiles on public.profiles;
create trigger sec_profiles before insert or update on public.profiles for each row execute function public.sec_profiles();

-- 2. Gra zapisuje wszystko przez funkcje, więc bezpośredni zapis do tabel nie jest potrzebny.
--    Zabieramy go tylko wtedy, gdy żadna funkcja gry na nim nie polega.
do $$ declare t record; begin
  if not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.prosecdef and p.prorettype <> 'trigger'::regtype
      and has_function_privilege('authenticated', p.oid, 'execute') and p.prosrc ~* '\m(insert|update|delete)\M'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')) then
    for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') loop
      execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t.relname);
    end loop;
  end if;
end $$;
notify pgrst, 'reload schema';

-- 3. Sprawdzenie
with tb as (select c.oid, c.relname, c.relrowsecurity rls from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')),
fn as (select p.oid, p.oid::regprocedure::text sig, p.prosecdef def, p.prosrc src, p.proconfig cfg, p.proname nm from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e'))
select * from (
select 1 as nr, 'Tabele bez ochrony RLS, które ktoś może czytać' as co, coalesce(string_agg(relname, ', '), 'OK') as wynik from tb where not rls and (has_any_column_privilege('anon', oid, 'select') or has_any_column_privilege('authenticated', oid, 'select'))
union all select 2, 'Tabele, które można zmieniać z pominięciem gry', coalesce(string_agg(relname, ', '), 'OK') from tb where has_table_privilege('anon', oid, 'insert') or has_table_privilege('authenticated', oid, 'insert') or has_any_column_privilege('authenticated', oid, 'update') or has_table_privilege('authenticated', oid, 'delete')
union all select 3, 'Tabele widoczne bez logowania', coalesce(string_agg(relname, ', '), 'OK') from tb where has_any_column_privilege('anon', oid, 'select')
union all select 4, 'Funkcje panelu bez sprawdzania rangi', coalesce(string_agg(sig, ', '), 'OK') from fn where nm like 'admin%' and has_function_privilege('authenticated', oid, 'execute') and src !~* 'adm_check|is_admin'
union all select 5, 'Funkcje panelu dostępne bez logowania', coalesce(string_agg(sig, ', '), 'OK') from fn where nm like 'admin%' and has_function_privilege('anon', oid, 'execute')
union all select 6, 'Funkcje z pełnymi prawami bez search_path', coalesce(string_agg(sig, ', '), 'OK') from fn where def and not coalesce(array_to_string(cfg, ',') like '%search_path%', false)
union all select 7, 'Do przejrzenia: funkcje dostępne bez logowania', coalesce(string_agg(nm, ', '), 'brak') from fn where has_function_privilege('anon', oid, 'execute')
union all select 8, 'Do przejrzenia: funkcje gracza bez sprawdzania konta', coalesce(string_agg(nm, ', '), 'brak') from fn where def and has_function_privilege('authenticated', oid, 'execute') and src !~* 'adm_check|is_admin|auth\.uid'
union all select 9, 'Do przejrzenia: tabele, które widzi zalogowany gracz', coalesce(string_agg(tb.relname || ' [' || coalesce((select string_agg(pp.qual, ' | ') from pg_policies pp where pp.schemaname = 'public' and pp.tablename = tb.relname and pp.cmd in ('SELECT', 'ALL')), 'brak zasad') || ']', ', '), 'brak') from tb where has_any_column_privilege('authenticated', tb.oid, 'select')
union all select 10, 'Konta z rangą admina (mają być tylko Twoje)', coalesce(string_agg(coalesce(nick, '?'), ', '), 'brak') from profiles where is_admin
) x order by nr;
