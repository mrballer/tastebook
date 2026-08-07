begin;
-- ===========================================================================
-- 060-hygiene.sql — statische Policy-, Grant- und Definer-Beweise
-- Belegt FOUND-05 und friert die Grant-Matrix aus Abschnitt 7b/8 ein
-- ===========================================================================
--
-- Reine Introspektion, kein Setup, keine Impersonation. Der Wert dieser Datei
-- liegt darin, dass sie eine ganze FEHLERKLASSE untestbar-reintroduzierbar
-- macht: ungepinnte SECURITY DEFINER, nackte auth.uid(), fehlende TO-Klauseln,
-- ein anon-Zugriff auf private, ein zurueckkehrendes USING (true) auf
-- restaurants und ein wieder geoeffnetes E-Mail-Leck schlagen hier alle rot
-- aus, ohne dass jemand den Fehler erst ausloesen muss.
--
-- AUFGELOESTE ANNAHME A2 (RESEARCH Assumptions Log):
-- Die Renderform von `(select auth.uid())` in pg_policies.qual wurde NICHT
-- geraten, sondern gegen die lokale Datenbank gelesen
-- (`select policyname, qual from pg_policies where schemaname='public'`).
-- PostgreSQL normalisiert den Ausdruck zu — exakt, mit fuehrendem Leerzeichen
-- nach der Klammer und dem angehaengten Spaltenalias:
--
--     (( SELECT auth.uid() AS uid) = id)
--
-- und analog `( SELECT private.is_admin() AS is_admin)`.
--
-- Der Detektor unten arbeitet deshalb subtraktiv statt mit einer
-- Negativ-Lookahead-Konstruktion: er streicht ZUERST jede gewickelte Form aus
-- dem Ausdruck und sucht DANACH nach einem verbliebenen auth.uid(). Damit
-- faellt auch eine Policy auf, die beides mischt — eine gewickelte und eine
-- nackte Verwendung im selben Ausdruck. Die naive Variante
-- ("enthaelt auth.uid() UND enthaelt nicht SELECT auth.uid()") wuerde genau
-- diesen Fall durchlassen.
--
-- Ein Regex, der nichts trifft, ist ein still gruener Test und damit schlimmer
-- als kein Test. Drei Gegenproben (Assertions 4 bis 6) belegen deshalb, dass
-- der Detektor ueberhaupt greift und nicht bei allem anschlaegt.

set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(21);

-- --------------------------------------------------------------------------
-- SECURITY DEFINER: search_path gepinnt
-- --------------------------------------------------------------------------
-- Ohne gepinnten search_path kann ein Angreifer mit CREATE-Recht in einem
-- frueheren Schema die im Body referenzierten Objekte umlenken.

select results_eq(
  $q$select count(*)
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where p.prosecdef
        and p.proconfig is null
        and n.nspname in ('public', 'private')$q$,
  array[0::bigint],
  'jede SECURITY DEFINER Funktion in public und private pinnt ihren search_path'::text);

-- Der Test oben ist nur dann aussagekraeftig, wenn es ueberhaupt Definer gibt.
select results_eq(
  $q$select count(*)
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where p.prosecdef
        and p.proconfig is not null
        and n.nspname = 'private'$q$,
  array[5::bigint],
  'die fuenf private-Helfer existieren und sind gepinnt (sonst prueft die Assertion oben eine leere Menge)'::text);

-- --------------------------------------------------------------------------
-- Kein nacktes auth.uid() in einer Policy
-- --------------------------------------------------------------------------
-- Ein nacktes auth.uid() wird pro ZEILE ausgewertet; die gewickelte Form
-- (select auth.uid()) wird vom Planer zu einem InitPlan und genau einmal pro
-- Abfrage ausgewertet. Bei 400+ Restaurants ist das der Unterschied zwischen
-- Millisekunden und Sekunden.

select is_empty(
  $q$select schemaname || '.' || policyname
       from pg_policies
      where (schemaname = 'public'
          or (schemaname = 'storage' and policyname like 'restaurant_images%'))
        and regexp_replace(
              coalesce(qual, '') || ' ' || coalesce(with_check, ''),
              '\( SELECT auth\.uid\(\) AS uid\)', '', 'g') ~ 'auth\.uid\(\)'$q$,
  'kein nacktes auth.uid() in einer Policy'::text);

-- Gegenprobe 1: die verifizierte Renderform kommt tatsaechlich vor. Waere sie
-- anders geschrieben, wuerde der Detektor oben nichts streichen und trotzdem
-- gruen bleiben — der klassische still gruene Test.
select isnt_empty(
  $q$select policyname from pg_policies
      where schemaname = 'public'
        and coalesce(qual, '') || ' ' || coalesce(with_check, '')
            like '%( SELECT auth.uid() AS uid)%'$q$,
  'Gegenprobe: die verifizierte Renderform ( SELECT auth.uid() AS uid) kommt wirklich im Katalog vor'::text);

-- Gegenprobe 2: der Detektor erkennt eine nackte Verwendung.
select is(
  (select count(*)
     from (values ('(auth.uid() = id)')) as t(expr)
    where regexp_replace(t.expr, '\( SELECT auth\.uid\(\) AS uid\)', '', 'g')
          ~ 'auth\.uid\(\)'),
  1::bigint,
  'Gegenprobe: der Detektor schlaegt bei einem nackten auth.uid() an'::text);

-- Gegenprobe 3: und er schlaegt bei der korrekten Form NICHT an.
select is(
  (select count(*)
     from (values ('(( SELECT auth.uid() AS uid) = id)')) as t(expr)
    where regexp_replace(t.expr, '\( SELECT auth\.uid\(\) AS uid\)', '', 'g')
          ~ 'auth\.uid\(\)'),
  0::bigint,
  'Gegenprobe: der Detektor schlaegt bei der gewickelten Form nicht an'::text);

-- --------------------------------------------------------------------------
-- Jede Policy hat eine TO-Klausel
-- --------------------------------------------------------------------------
-- Ohne TO gilt eine Policy fuer PUBLIC — also auch fuer interne Rollen und
-- fuer jede Rolle, die spaeter dazukommt. pg_policies.roles rendert das als
-- '{public}'.

select is_empty(
  $q$select policyname from pg_policies
      where schemaname = 'public' and roles = '{public}'$q$,
  'jede Policy in public nennt ihre Rollen explizit (TO-Klausel vorhanden)'::text);

select is_empty(
  $q$select policyname from pg_policies
      where schemaname = 'storage' and policyname like 'restaurant_images%'
        and roles = '{public}'$q$,
  'auch jede Storage-Policy nennt ihre Rollen explizit'::text);

-- --------------------------------------------------------------------------
-- Das Schema private ist fuer anon dicht
-- --------------------------------------------------------------------------
-- Das ist nur moeglich, weil keine TO-anon-Policy eine private.*-Funktion
-- anfasst (dynamisch belegt in 030-rls-archived.sql).

select schema_privs_are(
  'private'::name, 'anon'::name, array[]::name[],
  'anon hat keinerlei Recht auf dem Schema private'::text);

select ok(
  has_schema_privilege('authenticated', 'private', 'usage'),
  'authenticated hat USAGE auf private — sonst waere jede Policy tot'::text);

select function_privs_are(
  'private'::name, 'is_admin'::name, array[]::name[],
  'anon'::name, array[]::name[],
  'anon darf private.is_admin() nicht ausfuehren'::text);

select ok(
  not has_function_privilege('anon', 'public.admin_list_profiles()', 'execute'),
  'anon darf admin_list_profiles() nicht ausfuehren'::text);

-- --------------------------------------------------------------------------
-- R1: das E-Mail-Leck bleibt zu
-- --------------------------------------------------------------------------
-- RLS ist zeilen-, nicht spaltenbasiert. Der Schutz laeuft ueber Spalten-
-- GRANTs, die PostgREST respektiert.

select is_empty(
  $q$select 1 from information_schema.column_privileges
      where table_schema = 'public' and table_name = 'profiles'
        and column_name = 'email'
        and grantee in ('anon', 'authenticated')
        and privilege_type = 'SELECT'$q$,
  'weder anon noch authenticated haben SELECT auf profiles.email'::text);

-- Gegenprobe: dieselbe Abfrageform findet sehr wohl etwas, wenn es etwas zu
-- finden gibt. Ohne sie koennte die Assertion oben gruen sein, weil die
-- Abfrage generell nichts liefert (z. B. nach einer Umbenennung der Spalte).
select isnt_empty(
  $q$select 1 from information_schema.column_privileges
      where table_schema = 'public' and table_name = 'profiles'
        and column_name = 'slug'
        and grantee in ('anon', 'authenticated')
        and privilege_type = 'SELECT'$q$,
  'Gegenprobe: dieselbe Abfrage findet das erlaubte SELECT auf profiles.slug'::text);

-- --------------------------------------------------------------------------
-- RLS ist ueberall scharf
-- --------------------------------------------------------------------------

select results_eq(
  $q$select count(*) from pg_tables
      where schemaname = 'public' and rowsecurity$q$,
  array[9::bigint],
  'alle neun Tabellen in public haben RLS aktiv'::text);

select is_empty(
  $q$select tablename from pg_tables
      where schemaname = 'public' and not rowsecurity$q$,
  'keine Tabelle in public ist ohne RLS'::text);

-- --------------------------------------------------------------------------
-- Die Grant-Matrix aus Abschnitt 7b
-- --------------------------------------------------------------------------
-- GRANTs sind die Tuer, RLS ist der Tuersteher. Fehlt der GRANT, kommt
-- "42501 permission denied for table x", bevor RLS ueberhaupt ausgewertet
-- wird — die App ist dann komplett tot, obwohl alle Policies stimmen.
-- Diese Assertions frieren die Matrix ein, damit sie nicht still verschwindet.

select results_eq(
  $q$select count(*) from information_schema.role_table_grants
      where table_schema = 'public' and grantee = 'anon'
        and privilege_type = 'SELECT'$q$,
  array[8::bigint],
  'anon darf genau acht Tabellen lesen — alle ausser profiles (dort spaltenweise)'::text);

select ok(
  has_table_privilege('authenticated', 'public.restaurants', 'insert')
  and has_table_privilege('authenticated', 'public.restaurants', 'update')
  and has_table_privilege('authenticated', 'public.restaurants', 'delete'),
  'authenticated darf restaurants schreiben — RLS entscheidet ueber die Zeilen'::text);

select ok(
  has_table_privilege('authenticated', 'public.profiles', 'update'),
  'authenticated darf profiles aktualisieren — sonst waere profiles_update_self tot'::text);

select ok(
  not has_table_privilege('anon', 'public.restaurants', 'insert'),
  'anon darf nichts in restaurants schreiben'::text);

-- --------------------------------------------------------------------------
-- BROW-08-Waechter
-- --------------------------------------------------------------------------

select results_eq(
  $q$select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'restaurants'
        and cmd = 'SELECT'$q$,
  array[2::bigint],
  'genau zwei permissive SELECT-Policies auf restaurants — 1 hiesse, USING (true) ist zurueck'::text);

select * from finish();
rollback;
