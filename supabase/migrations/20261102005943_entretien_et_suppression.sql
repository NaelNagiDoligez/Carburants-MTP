-- Copie de la migration « entretien_et_suppression » appliquée dans Supabase le 2 nov. 2026 (version 20261102005943).
-- Appelée chaque semaine par GitHub Actions : garde le projet gratuit actif et fait le ménage.
create function public.keepalive() returns int
language plpgsql security definer set search_path = '' as $$
declare purged int;
begin
  delete from public.stock_reports where created_at < now() - interval '30 days';
  get diagnostics purged = row_count;
  return purged;
end $$;

-- Supprimer mon profil : le compte et tout ce qui en dépend (profil, amitiés, signalements, économies, sauvegarde).
create function public.delete_me() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'non connecté'; end if;
  delete from auth.users where id = auth.uid();
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
grant execute on function public.keepalive() to anon;
