# Supabase : amis, classement, sauvegarde

Seule la fonction « Amis » de l'appli dépend de Supabase. Les prix, les cartes, les trajets et le carnet fonctionnent sans lui (ils sont dans le navigateur ou dans les fichiers du site).

## État (19 déc. 2026)

Projet gratuit `plein-sud` (région Paris, `eu-west-3`, identifiant `ognckggltaclmthuazff`). Il ne contenait qu'un compte (celui du propriétaire), un profil, une sauvegarde et aucune amitié. Les mises en pause automatiques de Supabase reviennent malgré le workflow `keepalive.yml` ; le workflow a donc été arrêté (voir plus bas) et le projet peut rester en pause.

## Ce que fait une pause

- Après 7 jours sans activité, Supabase met le projet en pause. **Rien n'est supprimé** : la base, les comptes et la configuration sont conservés.
- Pendant **90 jours**, le bouton « Restore project » du tableau de bord le remet en ligne tel quel.
- Après 90 jours, le projet ne peut plus être restauré (les données restent téléchargeables un temps). Il faut alors le recréer avec les fichiers de ce dossier.
- L'appli continue de fonctionner pendant la pause : seul l'écran « Amis » affiche « Pas de connexion internet » ou une erreur.

## Recréer le projet depuis GitHub

1. Créer un projet Supabase gratuit en région Paris.
2. Appliquer les fichiers de `migrations/` **dans l'ordre des noms** : par l'éditeur SQL du tableau de bord, ou avec `supabase db push`. Le résultat attendu est 5 tables (`profiles`, `friendships`, `savings`, `stock_reports`, `backups`), 10 fonctions et 16 règles RLS, avec RLS activé partout. Ces fichiers ont été rejoués sur un Postgres vide : même liste de tables, de fonctions et de règles que sur le serveur.
3. Reproduire les réglages d'authentification (ils ne sont pas dans les migrations ; **à vérifier dans le tableau de bord de l'ancien projet tant qu'il existe**) :
   - Connexion Google activée : il faut un identifiant client et un secret créés dans la console Google Cloud du propriétaire (ils ne sont pas dans ce dépôt).
   - Inscription par e-mail activée, **sans confirmation d'adresse** : les profils « pseudo » utilisent une adresse technique `pseudo@plein-sud.app`.
   - Adresse du site dans les URL de redirection autorisées : `https://naelnagidoligez.github.io/Carburants-MTP/`, sans joker large.
4. Dans le nouveau projet, relever l'URL et la clé « publishable », puis les remplacer dans `web/friends.js` (`URL_` et `KEY`). Incrémenter `CACHE` (`web/sw.js`) et `BUILD` (`web/app.js`) ensemble.
5. Remettre en route le workflow `keepalive.yml` (voir ci-dessous) avec la nouvelle URL.

## Workflow `keepalive.yml`

Il est lancé à la main uniquement (« Run workflow »). Son déclenchement planifié (lundi, mercredi, vendredi) a été retiré le 19 déc. 2026 : sur un projet en pause, chaque passage échouait et envoyait un e-mail. Pour le réactiver, remettre le bloc `schedule` (`cron: "41 6 * * 1,3,5"`). Il purge aussi les signalements de plus de 30 jours (`public.keepalive()`).

Il utilise un secret optionnel `SUPABASE_DB_URL` (chaîne « Session pooler », mot de passe sans crochets ni caractères spéciaux).

## Migrations

| Fichier | Contenu |
|---|---|
| `20261101233108_amis_et_prix_signales.sql` | profils, amitiés, fonctions d'amis |
| `20261101234008_classement_et_confirmations.sql` | économies du mois, classement |
| `20261101235421_stock_et_sauvegarde.sql` | signalements « épuisé », sauvegarde du carnet |
| `20261102005943_entretien_et_suppression.sql` | `keepalive()`, `delete_me()` |
| `20261111_limite_signalements.sql` | limite de 30 signalements par heure |
