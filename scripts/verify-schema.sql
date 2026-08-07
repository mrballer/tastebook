-- Positiver Nachweis, dass die Baseline-Migration wirklich angewendet wurde.
--
-- Hintergrund: Ein "kein Fehler beim Push" beweist nichts. Diese Abfrage liefert
-- Zahlen statt Abwesenheit von Fehlern. Bewusst EIN einziges Statement, weil
-- nicht verifiziert ist, ob `supabase db query --file` mehrteilige Skripte
-- verarbeitet (RESEARCH Assumptions Log A4).
--
-- Anwendung:
--   npx supabase db query --local  --file scripts/verify-schema.sql   (Plan 01-03)
--   npx supabase db query --linked --file scripts/verify-schema.sql   (Plan 01-06)
--
-- SOLLWERTE in Spaltenreihenfolge:
--   cuisines                     40
--   styles                        6
--   tags                          5
--   bucket                        1
--   pinned_definers               5
--   unpinned_definers             0
--   rls_tables                    9
--   auth_has_private           true
--   anon_has_private          false
--   restaurants_select_policies   2     (1 hiesse: USING (true) lebt noch -> BROW-08 offen)
--   policies_without_to           0     (FOUND-05)
--   profiles_email_grants         0     (R1: das E-Mail-Leck ist zu)

select
  (select count(*) from public.cuisine_categories) as cuisines,
  (select count(*) from public.style_categories) as styles,
  (select count(*) from public.tags) as tags,
  (select count(*) from storage.buckets where id = 'restaurant-images') as bucket,
  (select count(*)
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and p.prosecdef
      and p.proconfig is not null) as pinned_definers,
  (select count(*)
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.prosecdef
      and p.proconfig is null) as unpinned_definers,
  (select count(*)
     from pg_tables
    where schemaname = 'public'
      and rowsecurity) as rls_tables,
  has_schema_privilege('authenticated', 'private', 'usage') as auth_has_private,
  has_schema_privilege('anon', 'private', 'usage') as anon_has_private,
  (select count(*)
     from pg_policies
    where schemaname = 'public'
      and tablename = 'restaurants'
      and cmd = 'SELECT') as restaurants_select_policies,
  (select count(*)
     from pg_policies
    where schemaname = 'public'
      and roles = '{public}') as policies_without_to,
  (select count(*)
     from information_schema.column_privileges
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'email'
      and grantee in ('anon', 'authenticated')
      and privilege_type = 'SELECT') as profiles_email_grants;
