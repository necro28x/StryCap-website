-- STRYCAP backend v1 (Supabase / Postgres)
-- Run once in the Supabase SQL editor. Model + dataset live on the server;
-- the website only gets results. Locked calls are sealed and immutable.

create extension if not exists pgcrypto with schema extensions;

-- ---------- roles ----------
create table public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  role text not null default 'member' check (role in ('admin','member'))
);
alter table public.profiles enable row level security;
create policy "read own profile" on public.profiles for select to authenticated using (user_id = auth.uid());

create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.profiles where user_id = auth.uid() and role = 'admin') $$;
create function public.is_member() returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.profiles where user_id = auth.uid() and role in ('admin','member')) $$;

-- ---------- deals (the proprietary dataset: admin-only to read or write) ----------
create table public.deals (
  id bigint generated always as identity primary key,
  sport text not null check (sport in ('football','motorsport','tennis')),
  league text not null,                      -- e.g. EPL, LALIGA, F1, ATP, WTA
  team text not null,
  deal_type text not null check (deal_type in ('SALE','STAKE','MEDIA','SPONSOR')),
  announced date not null,
  stake_pct numeric not null check (stake_pct > 0 and stake_pct <= 100),
  price_m numeric not null check (price_m > 0),      -- source 1, $M
  price_m_2 numeric check (price_m_2 > 0),           -- source 2, $M
  revenue_m numeric check (revenue_m > 0),
  source_1 text, source_2 text, notes text,
  created_at timestamptz not null default now(),
  verified boolean generated always as (price_m_2 is not null and abs(price_m - price_m_2) / price_m <= 0.02) stored,
  implied_value_m numeric generated always as (price_m / (stake_pct / 100)) stored,
  value_rev numeric generated always as (case when revenue_m > 0 then price_m / (stake_pct / 100) / revenue_m end) stored
);
alter table public.deals enable row level security;
create policy "admin all" on public.deals for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- calls (public ledger, sealed by trigger) ----------
create table public.calls (
  id bigint generated always as identity primary key,
  seq int not null unique,
  prev_hash text not null,
  logged_at timestamptz not null,
  subject text not null,
  league text not null,
  predicted_m numeric not null,
  low_m numeric not null,
  high_m numeric not null,
  baseline_m numeric,
  method text not null default 'comps',
  canon text not null,
  hash text not null unique,
  actual_m numeric, resolved_at timestamptz,
  err_pct numeric, base_err_pct numeric, in_range boolean
);
alter table public.calls enable row level security;
create policy "public read" on public.calls for select to anon, authenticated using (true);

create function public.calls_seal() returns trigger language plpgsql set search_path = public, extensions as $$
declare lc record;
begin
  perform pg_advisory_xact_lock(7001);
  select seq, hash into lc from public.calls order by seq desc limit 1;
  new.seq := coalesce(lc.seq, 0) + 1;
  new.prev_hash := coalesce(lc.hash, 'GENESIS');
  new.logged_at := now();                                   -- server clock only
  new.canon := concat_ws('|', new.prev_hash,
    to_char(new.logged_at at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    new.subject, new.league, new.predicted_m::text, new.low_m::text, new.high_m::text, coalesce(new.baseline_m::text, ''));
  new.hash := encode(digest(new.canon, 'sha256'), 'hex');
  return new;
end $$;
create trigger calls_seal before insert on public.calls for each row execute function public.calls_seal();

create function public.calls_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'DELETE' then raise exception 'locked calls cannot be deleted'; end if;
  if (new.seq, new.prev_hash, new.hash, new.canon, new.logged_at, new.subject, new.league,
      new.predicted_m, new.low_m, new.high_m, new.baseline_m, new.method)
     is distinct from
     (old.seq, old.prev_hash, old.hash, old.canon, old.logged_at, old.subject, old.league,
      old.predicted_m, old.low_m, old.high_m, old.baseline_m, old.method)
  then raise exception 'locked fields cannot change'; end if;
  if old.actual_m is not null then raise exception 'call already resolved'; end if;
  return new;
end $$;
create trigger calls_guard before update or delete on public.calls for each row execute function public.calls_guard();
create function public.calls_no_truncate() returns trigger language plpgsql as $$ begin raise exception 'truncate not allowed'; end $$;
create trigger calls_no_truncate before truncate on public.calls for each statement execute function public.calls_no_truncate();

-- ---------- the model (server-side only) ----------
create function public.evaluate(p_league text, p_revenue numeric, p_stake numeric default 100, p_adj numeric default 0)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare n int; m numeric; lo numeric; hi numeric; scope text := p_league; fb boolean := false;
        k numeric := p_stake / 100; f numeric := 1 + p_adj / 100;
begin
  if not public.is_member() then raise exception 'members only'; end if;
  if p_revenue is null or p_revenue <= 0 or p_stake <= 0 or p_stake > 100 then raise exception 'bad input'; end if;
  select count(*), percentile_cont(0.5) within group (order by value_rev),
         percentile_cont(0.25) within group (order by value_rev), percentile_cont(0.75) within group (order by value_rev)
    into n, m, lo, hi from public.deals where verified and value_rev is not null and lower(league) = lower(p_league);
  if n < 3 then
    fb := true; scope := 'all leagues';
    select count(*), percentile_cont(0.5) within group (order by value_rev),
           percentile_cont(0.25) within group (order by value_rev), percentile_cont(0.75) within group (order by value_rev)
      into n, m, lo, hi from public.deals where verified and value_rev is not null;
  end if;
  if n < 3 then return jsonb_build_object('error', 'Need at least 3 verified deals with revenue', 'n', n); end if;
  return jsonb_build_object('n', n, 'scope', scope, 'fallback', fb,
    'confidence', case when fb then 'Low (borrowed from all leagues)' when n >= 8 then 'High' when n >= 4 then 'Medium' else 'Low' end,
    'mult_med', round(m * f, 2), 'mult_lo', round(lo * f, 2), 'mult_hi', round(hi * f, 2),
    'value', round(m * f * p_revenue * k, 2), 'low', round(lo * f * p_revenue * k, 2),
    'high', round(hi * f * p_revenue * k, 2), 'base', round(m * p_revenue * k, 2));
end $$;

create function public.lock_call(p_subject text, p_league text, p_revenue numeric, p_stake numeric default 100, p_adj numeric default 0)
returns public.calls language plpgsql security definer set search_path = public as $$
declare e jsonb; r public.calls;
begin
  if not public.is_admin() then raise exception 'admin only'; end if;
  e := public.evaluate(p_league, p_revenue, p_stake, p_adj);
  if e ? 'error' then raise exception '%', e->>'error'; end if;
  insert into public.calls (subject, league, predicted_m, low_m, high_m, baseline_m)
  values (p_subject, p_league, (e->>'value')::numeric, (e->>'low')::numeric, (e->>'high')::numeric, (e->>'base')::numeric)
  returning * into r;
  return r;
end $$;

create function public.resolve_call(p_id bigint, p_actual numeric)
returns public.calls language plpgsql security definer set search_path = public as $$
declare r public.calls;
begin
  if not public.is_admin() then raise exception 'admin only'; end if;
  if p_actual is null or p_actual <= 0 then raise exception 'bad actual'; end if;
  update public.calls set actual_m = p_actual, resolved_at = now(),
    err_pct = (predicted_m - p_actual) / p_actual * 100,
    base_err_pct = case when baseline_m is not null then (baseline_m - p_actual) / p_actual * 100 end,
    in_range = (p_actual between low_m and high_m)
  where id = p_id returning * into r;
  if r.id is null then raise exception 'call not found'; end if;
  return r;
end $$;

-- ---------- privileges (explicit, least access) ----------
revoke all on all tables in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;
grant select on public.calls to anon, authenticated;
grant select, insert, update, delete on public.deals to authenticated;
grant select on public.profiles to authenticated;
grant execute on function public.is_admin(), public.is_member() to authenticated;
grant execute on function public.evaluate(text, numeric, numeric, numeric) to authenticated;
grant execute on function public.lock_call(text, text, numeric, numeric, numeric) to authenticated;
grant execute on function public.resolve_call(bigint, numeric) to authenticated;
