-- Lombix: VIP i płatności BLIK. Wklej całość w Supabase → SQL Editor → Run.
-- Niczego nie kasuje. Można wkleić ponownie, także na starszą wersję tego pliku.

/* ---------- kto ma VIP-a ---------- */
create table if not exists public.vips (
  user_id uuid primary key references auth.users(id) on delete cascade,
  since timestamptz not null default now(),
  granted_by uuid
);
alter table public.vips add column if not exists until timestamptz;  -- puste = na stałe
alter table public.vips enable row level security;  -- brak polityk: dostęp tylko przez funkcje niżej
revoke all on public.vips from anon, authenticated;

/* ---------- ustawienia sprzedaży (jeden wiersz) ---------- */
create table if not exists public.vip_config (
  id int primary key default 1 check (id = 1),
  is_open boolean not null default true,                 -- czy sprzedaż działa
  price int not null default 20 check (price between 2 and 500),
  phone text not null default '' check (phone = '' or phone ~ '^[0-9]{9}$'),
  holder text not null default '' check (char_length(holder) <= 60),
  auto_blik boolean not null default false,              -- kod BLIK przez operatora (funkcja vip-pay)
  updated_at timestamptz not null default now()
);
insert into public.vip_config(id) values (1) on conflict (id) do nothing;
alter table public.vip_config enable row level security;
revoke all on public.vip_config from anon, authenticated;

/* ---------- zamówienia ---------- */
create table if not exists public.vip_orders (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  code text not null unique,                             -- tytuł przelewu, np. VIP-7K2MQ
  amount int not null check (amount > 0),
  method text not null default 'phone' check (method in ('phone', 'blik')),
  -- new: czeka na wpłatę, paid: gracz zgłosił wpłatę, done: VIP włączony
  status text not null default 'new' check (status in ('new', 'paid', 'done', 'rejected', 'cancelled', 'refunded')),
  note text not null default '',
  provider_ref text unique,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  decided_at timestamptz,
  decided_by uuid
);
create unique index if not exists vip_orders_one_open on public.vip_orders(user_id) where status in ('new', 'paid');
create index if not exists vip_orders_created on public.vip_orders(created_at desc);
alter table public.vip_orders enable row level security;
revoke all on public.vip_orders from anon, authenticated;

/* ---------- gracz ---------- */
create or replace function public.my_vip() returns boolean
language sql stable security definer set search_path = public as
$$ select exists(select 1 from public.vips where user_id = auth.uid() and (until is null or until > now())) $$;

-- do kiedy działa VIP; puste, gdy na stałe albo gdy go nie ma
create or replace function public.my_vip_until() returns timestamptz
language sql stable security definer set search_path = public as
$$ select until from public.vips where user_id = auth.uid() and until > now() $$;

-- cena i dostępne metody; numeru telefonu tu nie ma
create or replace function public.vip_offer() returns json
language sql stable security definer set search_path = public as
$$ select json_build_object('open', is_open, 'price', price, 'phone', phone <> '', 'blik', auto_blik) from public.vip_config where id = 1 $$;

-- to, co widzi gracz; numer dostaje tylko właściciel zamówienia czekającego na wpłatę
create or replace function public.vip_order_view(o public.vip_orders) returns json
language sql stable security definer set search_path = public as
$$ select json_build_object('id', o.id, 'code', o.code, 'amount', o.amount, 'method', o.method, 'status', o.status, 'note', o.note,
     'created_at', o.created_at, 'paid_at', o.paid_at,
     'phone', case when o.status = 'new' and o.method = 'phone' then c.phone end,
     'holder', case when o.status = 'new' and o.method = 'phone' then c.holder end)
   from public.vip_config c where c.id = 1 $$;

create or replace function public.vip_order_mine() returns json
language plpgsql stable security definer set search_path = public as
$$ declare o public.vip_orders; begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select * into o from public.vip_orders where user_id = auth.uid()
    and (status in ('new', 'paid') or decided_at > now() - interval '7 days') and status <> 'cancelled'
    order by id desc limit 1;
  if not found then return null; end if;
  return public.vip_order_view(o);
end $$;

create or replace function public.vip_order_start(p_method text) returns json
language plpgsql security definer set search_path = public as
$$ declare u uuid := auth.uid(); c public.vip_config; o public.vip_orders; k text; a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; begin
  if u is null then raise exception 'not_authenticated'; end if;
  perform pg_advisory_xact_lock(hashtextextended('vip:' || u::text, 0));
  if exists(select 1 from public.vips where user_id = u and until is null) then raise exception 'already_vip'; end if;
  select * into c from public.vip_config where id = 1;
  if not c.is_open then raise exception 'vip_closed'; end if;
  if p_method is null or p_method not in ('phone', 'blik') or (p_method = 'phone' and c.phone = '') or (p_method = 'blik' and not c.auto_blik) then raise exception 'vip_method'; end if;
  update public.vip_orders set status = 'cancelled', decided_at = now() where user_id = u and status = 'new' and created_at < now() - interval '7 days';
  select * into o from public.vip_orders where user_id = u and status in ('new', 'paid');
  if found then
    if o.status = 'new' and o.method <> p_method then update public.vip_orders set method = p_method where id = o.id returning * into o; end if;
    return public.vip_order_view(o);
  end if;
  if (select count(*) from public.vip_orders where user_id = u and created_at > now() - interval '1 day') >= 5 then raise exception 'order_limit'; end if;
  loop
    k := 'VIP-'; for i in 1..5 loop k := k || substr(a, 1 + floor(random() * length(a))::int, 1); end loop;
    exit when not exists(select 1 from public.vip_orders where code = k);
  end loop;
  insert into public.vip_orders(user_id, code, amount, method) values (u, k, c.price, p_method) returning * into o;
  return public.vip_order_view(o);
end $$;

-- „Zapłaciłem”: tylko zgłoszenie, VIP-a włącza admin albo operator płatności
create or replace function public.vip_order_claim(p_id bigint) returns json
language plpgsql security definer set search_path = public as
$$ declare o public.vip_orders; begin
  update public.vip_orders set status = 'paid', paid_at = now() where id = p_id and user_id = auth.uid() and status = 'new' and method = 'phone' returning * into o;
  if not found then raise exception 'order_state'; end if;
  return public.vip_order_view(o);
end $$;

create or replace function public.vip_order_cancel(p_id bigint) returns void
language plpgsql security definer set search_path = public as
$$ begin
  update public.vip_orders set status = 'cancelled', decided_at = now() where id = p_id and user_id = auth.uid() and status = 'new';
  if not found then raise exception 'order_state'; end if;
end $$;

/* ---------- operator płatności (funkcja vip-pay, tylko klucz serwera) ---------- */
create or replace function public.vip_order_autopay(p_id bigint, p_ref text, p_grosze bigint) returns text
language plpgsql security definer set search_path = public as
$$ declare o public.vip_orders; begin
  select * into o from public.vip_orders where id = p_id for update;
  if not found then raise exception 'order_missing'; end if;
  if p_grosze is null or p_grosze < o.amount::bigint * 100 then raise exception 'order_amount'; end if;
  if o.provider_ref is not distinct from p_ref then return 'repeat'; end if;   -- operator potrafi wysłać to samo dwa razy
  if o.status in ('done', 'refunded') then
    update public.vip_orders set note = left(note || ' Druga wpłata u operatora: ' || p_ref, 400) where id = p_id and position(p_ref in note) = 0;
    return 'double';
  end if;
  update public.vip_orders set status = 'done', method = 'blik', provider_ref = p_ref, paid_at = coalesce(paid_at, now()), decided_at = now(), note = '' where id = p_id;
  insert into public.vips(user_id) values (o.user_id) on conflict (user_id) do update set until = null;
  return 'done';
end $$;

/* ---------- panel admina ---------- */
create or replace function public.admin_vips() returns setof uuid
language plpgsql security definer set search_path = public as
$$ begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  return query select user_id from public.vips where until is null or until > now();
end $$;

-- p_days: na ile dni; puste = na stałe. Kolejne dni doliczają się do trwającego VIP-a.
drop function if exists public.admin_set_vip(uuid, boolean);
create or replace function public.admin_set_vip(p_user uuid, p_on boolean, p_days int default null) returns void
language plpgsql security definer set search_path = public as
$$ begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  if p_days is not null and p_days not between 1 and 3650 then raise exception 'vip_days'; end if;
  if p_on then
    insert into public.vips as v (user_id, granted_by, until) values (p_user, auth.uid(), now() + p_days * interval '1 day')
      on conflict (user_id) do update set granted_by = auth.uid(), since = case when v.until < now() then now() else v.since end,
        until = case when p_days is null then null else greatest(coalesce(v.until, now()), now()) + p_days * interval '1 day' end;
  else
    delete from public.vips where user_id = p_user;
  end if;
end $$;

create or replace function public.admin_vip_panel() returns json
language plpgsql security definer set search_path = public as
$$ begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  return json_build_object('ver', 2,
    'config', (select json_build_object('open', is_open, 'price', price, 'phone', phone, 'holder', holder, 'blik', auto_blik) from public.vip_config where id = 1),
    'orders', (select coalesce(json_agg(x), '[]') from (select o.id, o.user_id, coalesce(p.nick, 'Gracz') nick, o.code, o.amount, o.method, o.status, o.note, o.created_at, o.paid_at, o.decided_at
      from public.vip_orders o left join public.profiles p on p.id = o.user_id order by (o.status = 'paid') desc, o.id desc limit 300) x),
    'vips', (select coalesce(json_agg(x), '[]') from (select v.user_id, coalesce(p.nick, 'Gracz') nick, v.since, v.until, v.granted_by is not null by_admin,
      (select o.amount from public.vip_orders o where o.user_id = v.user_id and o.status = 'done' order by o.id desc limit 1) paid
      from public.vips v left join public.profiles p on p.id = v.user_id where v.until is null or v.until > now() order by v.since desc limit 1000) x),
    'sums', (select json_build_object('total', coalesce(sum(amount), 0), 'count', count(*),
      'month', coalesce(sum(amount) filter (where decided_at > now() - interval '30 days'), 0), 'month_count', count(*) filter (where decided_at > now() - interval '30 days'))
      from public.vip_orders where status = 'done'),
    'days', (select json_agg(json_build_object('day', d::date, 'sum', (select coalesce(sum(amount), 0) from public.vip_orders where status = 'done' and (decided_at at time zone 'Europe/Warsaw')::date = d::date)) order by d)
      from generate_series((now() at time zone 'Europe/Warsaw')::date - 29, (now() at time zone 'Europe/Warsaw')::date, interval '1 day') d));
end $$;

create or replace function public.admin_vip_config(p_open boolean, p_price int, p_phone text, p_holder text, p_blik boolean) returns void
language plpgsql security definer set search_path = public as
$$ declare t text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'); begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  if length(t) = 11 and t like '48%' then t := substr(t, 3); end if;
  if t <> '' and length(t) <> 9 then raise exception 'vip_phone'; end if;
  if p_price is null or p_price not between 2 and 500 then raise exception 'vip_price'; end if;
  update public.vip_config set is_open = coalesce(p_open, false), price = p_price, phone = t, holder = left(trim(coalesce(p_holder, '')), 60), auto_blik = coalesce(p_blik, false), updated_at = now() where id = 1;
end $$;

-- accept: wpłata jest, włącz VIP. reject: brak wpłaty. refund: zwrócono pieniądze, zabierz VIP.
create or replace function public.admin_vip_decide(p_id bigint, p_action text, p_note text default '') returns void
language plpgsql security definer set search_path = public as
$$ declare o public.vip_orders; begin
  if not coalesce(public.is_admin(), false) then raise exception 'not_admin'; end if;
  select * into o from public.vip_orders where id = p_id for update;
  if not found then raise exception 'order_missing'; end if;
  if p_action = 'accept' and o.status in ('new', 'paid', 'rejected', 'cancelled') then
    update public.vip_orders set status = 'done', note = '', paid_at = coalesce(paid_at, now()), decided_at = now(), decided_by = auth.uid() where id = p_id;
    insert into public.vips(user_id, granted_by) values (o.user_id, auth.uid()) on conflict (user_id) do update set until = null;
  elsif p_action = 'reject' and o.status in ('new', 'paid') then
    update public.vip_orders set status = 'rejected', note = left(coalesce(p_note, ''), 300), decided_at = now(), decided_by = auth.uid() where id = p_id;
  elsif p_action = 'refund' and o.status = 'done' then
    update public.vip_orders set status = 'refunded', note = left(coalesce(p_note, ''), 300), decided_at = now(), decided_by = auth.uid() where id = p_id;
    if not exists(select 1 from public.vip_orders where user_id = o.user_id and status = 'done') then delete from public.vips where user_id = o.user_id; end if;
  else raise exception 'order_state';
  end if;
end $$;

/* ---------- uprawnienia ---------- */
revoke all on function public.my_vip(), public.my_vip_until(), public.vip_offer(), public.vip_order_view(public.vip_orders), public.vip_order_mine(), public.vip_order_start(text), public.vip_order_claim(bigint), public.vip_order_cancel(bigint),
  public.vip_order_autopay(bigint, text, bigint), public.admin_vips(), public.admin_set_vip(uuid, boolean, int), public.admin_vip_panel(), public.admin_vip_config(boolean, int, text, text, boolean), public.admin_vip_decide(bigint, text, text) from public, anon, authenticated;
grant execute on function public.vip_offer() to anon, authenticated;
grant execute on function public.my_vip(), public.my_vip_until(), public.vip_order_mine(), public.vip_order_start(text), public.vip_order_claim(bigint), public.vip_order_cancel(bigint),
  public.admin_vips(), public.admin_set_vip(uuid, boolean, int), public.admin_vip_panel(), public.admin_vip_config(boolean, int, text, text, boolean), public.admin_vip_decide(bigint, text, text) to authenticated;
grant execute on function public.vip_order_autopay(bigint, text, bigint) to service_role;
notify pgrst, 'reload schema';
select 'Gotowe!' as wynik;
