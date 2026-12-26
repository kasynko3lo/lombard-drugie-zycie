-- Lombix: usuwanie konta gracza z panelu admina. Wklej całość w Supabase → SQL Editor → Run.
-- Samo wklejenie niczego nie kasuje, tylko dodaje przyciskowi w panelu możliwość usuwania. Można wkleić ponownie.

do $$ begin
  if to_regprocedure('public.adm_check()') is null or to_regprocedure('public.adm_write(text,text)') is null then raise exception 'Najpierw musi być wgrany plik supabase_admin.sql (panel admina).'; end if;
end $$;

create or replace function public.admin_delete_user(p_user uuid, p_nick text) returns text language plpgsql security definer set search_path = public, pg_temp as
$$ declare nk text; mail text; mt text; oc text; hasrole boolean; hasjoin boolean; s text; nw uuid; t record; pass int; left_ int; err text; moved int := 0; gone int := 0; begin
  perform adm_check();
  select email into mail from auth.users where id = p_user; if not found then raise exception 'not_found_row'; end if;
  select nick into nk from profiles where id = p_user;
  if p_user = auth.uid() then raise exception 'del_self'; end if;
  if coalesce((select is_admin from profiles where id = p_user), false) then raise exception 'del_admin'; end if;
  -- przepisany nick musi się zgadzać, żeby nie usunąć złej osoby
  if trim(coalesce(p_nick, '')) is distinct from trim(coalesce(nullif(nk, ''), mail, '')) then raise exception 'del_nick'; end if;

  -- wspólne lombardy: jeśli jest ktoś jeszcze, przejmuje lombard; pusty lombard znika
  if to_regclass('public.shops') is not null then
    select c.table_name into mt from information_schema.columns c join information_schema.columns k on k.table_schema = c.table_schema and k.table_name = c.table_name and k.column_name = 'user_id'
      join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
      where c.table_schema = 'public' and c.column_name = 'shop_id' and c.table_name like '%member%' limit 1;
    select column_name into oc from information_schema.columns where table_schema = 'public' and table_name = 'shops' and column_name in ('owner', 'owner_id') order by column_name limit 1;
    if oc is not null then
      hasrole := exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = mt and column_name = 'role');
      hasjoin := exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = mt and column_name = 'joined_at');
      for s in execute format('select id::text from public.shops where %I = $1', oc) using p_user loop
        nw := null;
        if mt is not null then execute format('select user_id from public.%I where shop_id::text = $1 and user_id <> $2 order by %s limit 1', mt, case when hasjoin then 'joined_at' else 'ctid' end) into nw using s, p_user; end if;
        if nw is not null then
          execute format('update public.shops set %I = $1 where id::text = $2', oc) using nw, s;
          if hasrole then execute format('update public.%I set role = ''owner'' where shop_id::text = $1 and user_id = $2', mt) using s, nw; end if;
          moved := moved + 1;
        else execute format('select public.admin_delete_shop(%L)', s); gone := gone + 1; end if;
      end loop;
    end if;
  end if;

  -- wszystko, co należy do gracza; kilka przejść, bo tabele zależą od siebie
  for pass in 1..5 loop
    left_ := 0;
    for t in select c.table_name from information_schema.columns c join information_schema.tables b on b.table_schema = c.table_schema and b.table_name = c.table_name and b.table_type = 'BASE TABLE'
      where c.table_schema = 'public' and c.column_name = 'user_id' and c.data_type = 'uuid' and c.table_name not in ('adm_audit') loop
      begin execute format('delete from public.%I where user_id = $1', t.table_name) using p_user;
      exception when foreign_key_violation then left_ := left_ + 1; end;
    end loop;
    exit when left_ = 0;
  end loop;
  -- wpisy, które tylko wspominają konto (np. „kto dodał”), zostają bez podpisu
  for t in select x.conrelid::regclass::text tb, a.attname col, a.attnotnull nn from pg_constraint x join pg_attribute a on a.attrelid = x.conrelid and a.attnum = x.conkey[1]
    where x.contype = 'f' and array_length(x.conkey, 1) = 1 and x.confdeltype in ('a', 'r') and x.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass) and x.connamespace = 'public'::regnamespace and x.conrelid <> 'public.profiles'::regclass loop
    if t.nn then execute format('delete from %s where %I = $1', t.tb, t.col) using p_user; else execute format('update %s set %I = null where %I = $1', t.tb, t.col, t.col) using p_user; end if;
  end loop;
  delete from profiles where id = p_user;
  delete from auth.users where id = p_user;
  perform adm_write('Usunięte konto', coalesce(nk, mail, '?') || case when moved > 0 then ', przekazane lombardy: ' || moved else '' end || case when gone > 0 then ', usunięte lombardy: ' || gone else '' end);
  return 'ok'; end $$;

revoke all on function public.admin_delete_user(uuid, text) from public, anon, authenticated;
grant execute on function public.admin_delete_user(uuid, text) to authenticated;
notify pgrst, 'reload schema';
select 'Gotowe! Odśwież panel admina.' as wynik;
