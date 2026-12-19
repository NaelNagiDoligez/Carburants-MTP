-- Copie de la migration « classement_et_confirmations » appliquée dans Supabase le 1er nov. 2026 (version 20261101234008).
-- Économies du mois, partagées avec les amis (seulement le total et le nombre de pleins).
create table public.savings (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  month text not null check (month ~ '^[0-9]{4}-[0-9]{2}$'),
  euros numeric(8,2) not null check (euros between -9999 and 9999),
  fills int not null check (fills between 0 and 200),
  updated_at timestamptz not null default now(),
  primary key (user_id, month)
);
alter table public.savings enable row level security;
create policy savings_select_own on public.savings for select to authenticated using (user_id = (select auth.uid()));
create policy savings_insert_own on public.savings for insert to authenticated with check (user_id = (select auth.uid()));
create policy savings_update_own on public.savings for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy savings_delete_own on public.savings for delete to authenticated using (user_id = (select auth.uid()));

create function public.friends_savings(p_month text)
returns table (pseudo text, mine boolean, euros numeric, fills int)
language sql stable security definer set search_path = '' as $$
  select p.pseudo, s.user_id = auth.uid(), s.euros, s.fills
  from public.savings s
  join public.profiles p on p.id = s.user_id
  where s.month = p_month and (s.user_id = auth.uid() or public.are_friends(auth.uid(), s.user_id))
  order by s.euros desc, p.pseudo;
$$;

-- Prix signalés : on ajoute le nombre de personnes (toi + amis) qui ont signalé le même prix à 48 h près.
drop function public.friends_reports(int);
create function public.friends_reports(p_limit int default 30)
returns table (id bigint, pseudo text, mine boolean, station_id text, fuel text, price numeric, kind text, created_at timestamptz, confirmations int)
language sql stable security definer set search_path = '' as $$
  with visible as (
    select r.id, r.user_id, p.pseudo, r.station_id, r.fuel, r.price, r.kind, r.created_at
    from public.price_reports r
    join public.profiles p on p.id = r.user_id
    where r.created_at > now() - interval '14 days'
      and (r.user_id = auth.uid() or public.are_friends(auth.uid(), r.user_id))
  )
  select v.id, v.pseudo, v.user_id = auth.uid(), v.station_id, v.fuel, v.price, v.kind, v.created_at,
    (select count(distinct w.user_id)::int from visible w
      where w.station_id = v.station_id and w.fuel = v.fuel and w.price = v.price
        and w.created_at between v.created_at - interval '48 hours' and v.created_at + interval '48 hours')
  from visible v
  order by v.created_at desc
  limit least(greatest(p_limit, 1), 100);
$$;

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
