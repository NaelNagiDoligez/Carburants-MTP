-- Copie de la migration « stock_et_sauvegarde » appliquée dans Supabase le 1er nov. 2026 (version 20261101235421).
drop function public.friends_reports(int);
drop table public.price_reports;

create table public.stock_reports (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  station_id text not null check (char_length(station_id) between 1 and 40),
  fuel text not null check (fuel in ('sp95', 'e10', 'sp98', 'gazole', 'e85', 'gplc')),
  is_out boolean not null,
  created_at timestamptz not null default now()
);
create index stock_reports_user_idx on public.stock_reports (user_id, created_at desc);
alter table public.stock_reports enable row level security;
create policy stock_select on public.stock_reports for select to authenticated
  using (user_id = (select auth.uid()) or public.are_friends((select auth.uid()), user_id));
create policy stock_insert_own on public.stock_reports for insert to authenticated with check (user_id = (select auth.uid()));
create policy stock_delete_own on public.stock_reports for delete to authenticated using (user_id = (select auth.uid()));

create function public.friends_stock()
returns table (pseudo text, mine boolean, station_id text, fuel text, is_out boolean, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select distinct on (r.user_id, r.station_id, r.fuel)
    p.pseudo, r.user_id = auth.uid(), r.station_id, r.fuel, r.is_out, r.created_at
  from public.stock_reports r
  join public.profiles p on p.id = r.user_id
  where r.created_at > now() - interval '12 hours'
    and (r.user_id = auth.uid() or public.are_friends(auth.uid(), r.user_id))
  order by r.user_id, r.station_id, r.fuel, r.created_at desc;
$$;

create table public.backups (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null check (octet_length(data::text) < 300000),
  updated_at timestamptz not null default now()
);
alter table public.backups enable row level security;
create policy backups_select_own on public.backups for select to authenticated using (user_id = (select auth.uid()));
create policy backups_insert_own on public.backups for insert to authenticated with check (user_id = (select auth.uid()));
create policy backups_update_own on public.backups for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy backups_delete_own on public.backups for delete to authenticated using (user_id = (select auth.uid()));

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
