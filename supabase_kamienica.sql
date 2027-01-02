-- LOMBIX: na Ulicy lombardów widać, które pokoje kamienicy ma każdy gracz.
-- Wklej całość w Supabase → SQL Editor → Run. Można uruchamiać wiele razy, nic nie kasuje.
-- Wymaga wcześniej wgranych plików: supabase_sasiedzi.sql, supabase_postac.sql.

do $$ begin
  if to_regprocedure('public.vis_card(uuid,jsonb)') is null then raise exception 'Najpierw wgraj plik supabase_sasiedzi.sql.'; end if;
  if to_regprocedure('public.skin_txt(jsonb)') is null then raise exception 'Najpierw wgraj plik supabase_postac.sql.'; end if;
end $$;

-- wizytówka lombardu: wystrój, napis, poziom, postać i (nowe) poziomy pokoi w kamienicy
create or replace function public.vis_card(p_user uuid, s jsonb) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v boolean := false; o jsonb := '{}'; rm jsonb := '{}'; k text;
begin
  if to_regclass('public.vips') is not null then
    begin execute 'select exists(select 1 from public.vips where user_id = $1 and (until is null or until > now()))' into v using p_user;
    exception when undefined_column then execute 'select exists(select 1 from public.vips where user_id = $1)' into v using p_user; end;
  end if;
  foreach k in array array['neon', 'wall', 'light', 'ctr', 'prop', 'cat', 'shape', 'sign'] loop
    if s#>>array['deco', 'on', k] ~ '^[a-z][0-9v]$' then o := o || jsonb_build_object(k, s#>>array['deco', 'on', k]); end if;
  end loop;
  foreach k in array array['top', 'ska', 'sal', 'pra', 'dach'] loop
    rm := rm || jsonb_build_object(k, case when s#>>array['up', 'k_' || k] ~ '^[0-3]$' then (s#>>array['up', 'k_' || k])::int else 0 end);
  end loop;
  return jsonb_build_object('on', o, 'txt', vis_text(s#>>'{deco,txt}'), 'lv', vis_level(s), 'vip', v, 'fit', skin_txt(s), 'rm', rm,
    'day', case when s->>'day' ~ '^\d{1,6}$' then (s->>'day')::int else 1 end);
end $$;
revoke all on function public.vis_card(uuid, jsonb) from public, anon, authenticated;

-- odświeżenie wizytówek, które już są na ulicy (polubienia, wizyty i „zamknięte” zostają bez zmian)
do $$ declare r record; s jsonb; begin
  for r in select user_id from public.vis_shops loop
    begin s := public.vis_save(r.user_id); if s is not null then update public.vis_shops set card = public.vis_card(r.user_id, s) where user_id = r.user_id; end if;
    exception when others then null; end;
  end loop;
end $$;
notify pgrst, 'reload schema';
select 'Gotowe! Na ulicy widać pokoje w kamienicach.' as wynik;
