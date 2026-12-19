-- Copie de la migration « amis_et_prix_signales » appliquée dans Supabase le 1er nov. 2026 (version 20261101233108).
-- Profils : un pseudo et un code d'invitation par appareil (connexion anonyme Supabase, pas d'e-mail).
create table public.profiles (
  id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  pseudo text not null check (pseudo ~ '^[A-Za-z0-9_-]{3,20}$'),
  code text not null unique default upper(substr(md5(random()::text || clock_timestamp()::text), 1, 8)),
  created_at timestamptz not null default now()
);
create unique index profiles_pseudo_key on public.profiles (lower(pseudo));
alter table public.profiles enable row level security;
create policy profiles_select_own on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_insert_own on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_update_own on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy profiles_delete_own on public.profiles for delete to authenticated using (id = (select auth.uid()));

-- Amitiés : une ligne par paire (user_a < user_b). Tout passe par les fonctions ci-dessous.
create table public.friendships (
  user_a uuid not null references auth.users(id) on delete cascade,
  user_b uuid not null references auth.users(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);
create index friendships_b_idx on public.friendships (user_b);
alter table public.friendships enable row level security;
create policy friendships_select_own on public.friendships for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));

-- Prix signalés sur place.
create table public.price_reports (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  station_id text not null check (char_length(station_id) between 1 and 40),
  fuel text not null check (fuel in ('sp95', 'e10', 'sp98', 'gazole', 'e85', 'gplc')),
  price numeric(4,3) not null check (price between 0.5 and 4),
  kind text not null default 'confirm' check (kind in ('confirm', 'correct')),
  created_at timestamptz not null default now()
);
create index price_reports_user_idx on public.price_reports (user_id, created_at desc);
create index price_reports_station_idx on public.price_reports (station_id, created_at desc);
alter table public.price_reports enable row level security;

create function public.are_friends(x uuid, y uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.friendships f
    where f.user_a = least(x, y) and f.user_b = greatest(x, y) and f.status = 'accepted'
  );
$$;

create policy reports_select on public.price_reports for select to authenticated
  using (user_id = (select auth.uid()) or public.are_friends((select auth.uid()), user_id));
create policy reports_insert_own on public.price_reports for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy reports_delete_own on public.price_reports for delete to authenticated
  using (user_id = (select auth.uid()));

-- Ajouter un ami avec son code ; si l'autre avait déjà demandé, c'est accepté tout de suite.
create function public.add_friend(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  other public.profiles;
  cur public.friendships;
begin
  if me is null then raise exception 'non connecté'; end if;
  select * into other from public.profiles where code = upper(trim(p_code));
  if not found then raise exception 'code inconnu'; end if;
  if other.id = me then raise exception 'c''est ton propre code'; end if;
  select * into cur from public.friendships where user_a = least(me, other.id) and user_b = greatest(me, other.id);
  if not found then
    insert into public.friendships (user_a, user_b, requested_by) values (least(me, other.id), greatest(me, other.id), me);
  elsif cur.status = 'pending' and cur.requested_by <> me then
    update public.friendships set status = 'accepted' where user_a = cur.user_a and user_b = cur.user_b;
  end if;
  return other.pseudo;
end $$;

create function public.respond_friend(p_user uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'non connecté'; end if;
  if p_accept then
    update public.friendships set status = 'accepted'
    where user_a = least(me, p_user) and user_b = greatest(me, p_user) and status = 'pending' and requested_by <> me;
  else
    delete from public.friendships
    where user_a = least(me, p_user) and user_b = greatest(me, p_user) and (status = 'accepted' or requested_by <> me);
  end if;
end $$;

create function public.remove_friend(p_user uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.friendships
  where user_a = least(auth.uid(), p_user) and user_b = greatest(auth.uid(), p_user);
$$;

-- Mes amis, avec les demandes en attente (incoming = ils attendent ma réponse).
create function public.friends_list() returns table (user_id uuid, pseudo text, status text, incoming boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.pseudo, f.status, (f.status = 'pending' and f.requested_by <> auth.uid())
  from public.friendships f
  join public.profiles p on p.id = case when f.user_a = auth.uid() then f.user_b else f.user_a end
  where auth.uid() in (f.user_a, f.user_b)
  order by f.status, p.pseudo;
$$;

-- Les derniers prix signalés par moi et mes amis.
create function public.friends_reports(p_limit int default 30)
returns table (id bigint, pseudo text, mine boolean, station_id text, fuel text, price numeric, kind text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, p.pseudo, r.user_id = auth.uid(), r.station_id, r.fuel, r.price, r.kind, r.created_at
  from public.price_reports r
  join public.profiles p on p.id = r.user_id
  where r.user_id = auth.uid() or public.are_friends(auth.uid(), r.user_id)
  order by r.created_at desc
  limit least(greatest(p_limit, 1), 100);
$$;

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
