begin;
-- ===========================================================================
-- 020-rls-admin.sql — die RLS-Rekursion ist tot, Admin-Zugriff funktioniert
-- Belegt FOUND-04
-- ===========================================================================
--
-- KRITISCHE TESTSEMANTIK: eine RLS-Ablehnung bei UPDATE oder DELETE wirft
-- KEINEN Fehler. Die nicht erfuellte USING-Klausel laesst die Zeile schlicht
-- nicht matchen: null betroffene Zeilen, keine Exception. Nur WITH CHECK bei
-- INSERT/UPDATE wirft 42501. Jede negative UPDATE-Assertion hier assertiert
-- deshalb die betroffene Zeilenzahl (0::bigint) und NIEMALS throws_ok — ein
-- throws_ok auf ein abgelehntes UPDATE bleibt gruen, obwohl die Policy nichts
-- blockt. Das ist der haeufigste Fehler in RLS-Testsuiten.
--
-- Ebenso: ein reines lives_ok auf ein positives UPDATE ist wertlos, weil es
-- auch bei null betroffenen Zeilen gruen bleibt. Jedes positive UPDATE hier
-- ist zusaetzlich durch eine Wert- oder Zeilenzahl-Assertion belegt.

set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(22);

-- --------------------------------------------------------------------------
-- HELFER-BLOCK ANFANG (wortgleich aus supabase/tests/_helpers.sql kopiert)
-- --------------------------------------------------------------------------

-- Reihenfolge ist load-bearing: erst die Claims setzen, dann die Rolle
-- wechseln. auth.uid() liest genau diesen GUC; nach dem Rollenwechsel duerfte
-- eine unprivilegierte Rolle set_config eventuell nicht mehr ausfuehren.
create or replace function pg_temp.act_as(p_uid uuid) returns void
language plpgsql as $helper$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid::text, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $helper$;

create or replace function pg_temp.act_as_anon() returns void
language plpgsql as $helper$
begin
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
end $helper$;

create or replace function pg_temp.act_as_postgres() returns void
language plpgsql as $helper$
begin
  execute 'reset role';
end $helper$;

-- Legt einen Nutzer mit vorgegebener ID an. Der Trigger on_auth_user_created
-- erzeugt die public.profiles-Zeile mit (inklusive Slug-Retry).
create or replace function pg_temp.make_user(p_id uuid, p_email text, p_slug text)
returns uuid language plpgsql as $helper$
begin
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token
  ) values (
    '00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated',
    p_email, '', now(),
    '{"provider":"email","providers":["email"]}',
    json_build_object('slug', p_slug)::jsonb,
    now(), now(), '', '', '', ''
  );
  return p_id;
end $helper$;

create or replace function pg_temp.make_user(p_email text, p_slug text)
returns uuid language plpgsql as $helper$
begin
  return pg_temp.make_user(gen_random_uuid(), p_email, p_slug);
end $helper$;

-- Zeilenzahl eines schreibenden Statements. Notwendig, weil eine
-- datenveraendernde WITH-Klausel in PostgreSQL nur auf oberster Ebene stehen
-- darf und deshalb nicht in ein is(...) eingebettet werden kann. Die Funktion
-- ist SECURITY INVOKER: das Statement laeuft mit den Rechten und der RLS-Sicht
-- der gerade impersonierten Rolle.
create or replace function pg_temp.affected(p_sql text) returns bigint
language plpgsql as $helper$
declare
  v_rows bigint;
begin
  execute p_sql;
  get diagnostics v_rows = row_count;
  return v_rows;
end $helper$;

-- --------------------------------------------------------------------------
-- HELFER-BLOCK ENDE
-- --------------------------------------------------------------------------

-- --------------------------------------------------------------------------
-- Statischer Beweis — erschlaegt die ganze Fehlerklasse, unabhaengig vom Setup
-- --------------------------------------------------------------------------
-- Die Endlos-Rekursion entsteht genau dann, wenn eine Policy auf profiles
-- wieder profiles liest (EXISTS (SELECT 1 FROM public.profiles ...)). Dieser
-- Test ist der Warnsignal-Check aus PITFALLS ("Grep for FROM public.profiles
-- inside any CREATE POLICY") als Test statt als Checkliste — er wird rot,
-- BEVOR jemand die Rekursion ueberhaupt ausloest.

select is_empty(
  $q$select policyname from pg_policies
      where schemaname = 'public'
        and (coalesce(qual, '') ilike '%profiles%'
          or coalesce(with_check, '') ilike '%profiles%')$q$,
  'keine Policy in public liest profiles direkt (Rekursions-Wurzel)'::text);

-- Setup ---------------------------------------------------------------------

select pg_temp.make_user('a0000000-0000-0000-0000-0000000000ad'::uuid,
                         'admin@test.local', 'admin-user');
select pg_temp.make_user('a0000000-0000-0000-0000-00000000000a'::uuid,
                         'usera@test.local', 'user-a');
select pg_temp.make_user('a0000000-0000-0000-0000-00000000000b'::uuid,
                         'userb@test.local', 'user-b');

-- Als postgres (RLS-frei), damit das Setup selbst nichts beweist oder blockt.
update public.profiles
   set role = 'admin', is_approved = true
 where id = 'a0000000-0000-0000-0000-0000000000ad'::uuid;

update public.profiles
   set is_approved = true
 where id = 'a0000000-0000-0000-0000-00000000000a'::uuid;

insert into public.tastebooks (id, owner_id, title)
values ('b0000000-0000-0000-0000-00000000000a'::uuid,
        'a0000000-0000-0000-0000-00000000000a'::uuid,
        'Buch von A');

insert into public.restaurants (id, tastebook_id, name)
values ('c0000000-0000-0000-0000-00000000000a'::uuid,
        'b0000000-0000-0000-0000-00000000000a'::uuid,
        'Restaurant von A');

-- --------------------------------------------------------------------------
-- Dynamischer Beweis: der Admin kommt durch, ohne 42P17
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-0000000000ad'::uuid);

-- DAS ist die Kernassertion. Vor dem Fix scheitert exakt diese Abfrage mit
-- "42P17 infinite recursion detected in policy for relation profiles".
select lives_ok(
  $q$select count(*) from public.profiles$q$,
  'Admin kann public.profiles lesen — keine Endlos-Rekursion (FOUND-04)'::text);

select lives_ok(
  $q$select count(*) from public.tastebooks$q$,
  'Admin kann public.tastebooks lesen'::text);

select lives_ok(
  $q$select count(*) from public.restaurants$q$,
  'Admin kann public.restaurants lesen'::text);

select lives_ok(
  $q$update public.profiles set is_approved = true
      where id = 'a0000000-0000-0000-0000-00000000000b'$q$,
  'Admin kann ein fremdes Profil freigeben'::text);

select is(
  (select is_approved from public.profiles
    where id = 'a0000000-0000-0000-0000-00000000000b'::uuid),
  true,
  'die Freigabe ist wirklich angekommen (nicht null betroffene Zeilen)'::text);

select lives_ok(
  $q$update public.tastebooks set title = 'Admin hat editiert'
      where id = 'b0000000-0000-0000-0000-00000000000a'$q$,
  'Admin kann ein fremdes Tastebook bearbeiten'::text);

select is(
  (select title from public.tastebooks
    where id = 'b0000000-0000-0000-0000-00000000000a'::uuid),
  'Admin hat editiert',
  'die Tastebook-Aenderung ist wirklich angekommen'::text);

select lives_ok(
  $q$update public.restaurants set name = 'Admin hat editiert'
      where id = 'c0000000-0000-0000-0000-00000000000a'$q$,
  'Admin kann ein fremdes Restaurant bearbeiten'::text);

select is(
  (select name from public.restaurants
    where id = 'c0000000-0000-0000-0000-00000000000a'::uuid),
  'Admin hat editiert',
  'die Restaurant-Aenderung ist wirklich angekommen'::text);

-- Der Admin-RPC ist der einzige Weg an profiles.email (R1).
select lives_ok(
  $q$select * from public.admin_list_profiles()$q$,
  'Admin kann admin_list_profiles() aufrufen'::text);

select is(
  (select count(*) from public.admin_list_profiles()),
  3::bigint,
  'admin_list_profiles() liefert alle drei Profile inklusive E-Mail'::text);

-- --------------------------------------------------------------------------
-- Positiv fuer den Besitzer
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a'::uuid);

select is(
  pg_temp.affected(
    $q$update public.restaurants set name = 'Besitzer hat editiert'
        where id = 'c0000000-0000-0000-0000-00000000000a'$q$),
  1::bigint,
  'Der Besitzer kann sein eigenes Restaurant bearbeiten — genau eine Zeile'::text);

-- --------------------------------------------------------------------------
-- Negativ: kein Admin, keine Rechte — 0 Zeilen, KEINE Exception
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000b'::uuid);

select is(
  pg_temp.affected(
    $q$update public.profiles set role = 'admin'
        where id = 'a0000000-0000-0000-0000-00000000000a'$q$),
  0::bigint,
  'Nicht-Admin trifft beim UPDATE auf ein fremdes Profil null Zeilen'::text);

select throws_ok(
  $q$insert into public.tastebooks (owner_id, title)
     values ('a0000000-0000-0000-0000-0000000000ad', 'Untergeschobenes Buch')$q$,
  '42501'::char(5), null::text,
  'Nicht-Admin kann kein Tastebook mit fremder owner_id anlegen (WITH CHECK wirft 42501)'::text);

select throws_ok(
  $q$select * from public.admin_list_profiles()$q$,
  '42501'::char(5), null::text,
  'Nicht-Admin bekommt von admin_list_profiles() 42501 statt fremder E-Mail-Adressen'::text);

select pg_temp.act_as_postgres();

select is(
  (select role::text from public.profiles
    where id = 'a0000000-0000-0000-0000-00000000000a'::uuid),
  'viewer',
  'die Rolle von A ist unveraendert — der Eskalationsversuch lief ins Leere'::text);

-- --------------------------------------------------------------------------
-- Rechteausweitung auf der EIGENEN Zeile (D-1)
--
-- Die Policy "profiles_update_self" erlaubt einem Nutzer, seine eigene Zeile zu
-- aendern. RLS arbeitet zeilen-, nicht spaltenweise — ohne den Trigger
-- guard_profile_privileges koennte jeder Registrierte per einzelnem PATCH
-- role = 'admin' setzen und waere Admin. Der Fall oben trifft das NICHT: dort
-- greift A auf eine FREMDE Zeile zu, was schon die Policy blockt.
--
-- Hier bewusst throws_ok statt affected(): der Trigger wirft eine echte
-- Exception, im Gegensatz zu einer RLS-Ablehnung bei UPDATE.
-- --------------------------------------------------------------------------

-- B wurde weiter oben vom Admin freigegeben. Fuer den Selbst-Freischaltversuch
-- muss der Ausgangszustand zurueck auf false — sonst aendert das UPDATE nichts,
-- der Trigger schweigt zu Recht und der Test waere gruen, ohne etwas zu
-- beweisen.
--
-- Die Claims muessen dabei ausdruecklich geleert werden: act_as_postgres()
-- setzt nur die Rolle zurueck, nicht request.jwt.claims. auth.uid() liefert
-- sonst weiterhin den zuletzt impersonierten Nutzer, und guard_profile_privileges
-- blockt dieses Setup-UPDATE — zu Recht, denn aus Sicht der Datenbank waere es
-- dann ein Endnutzer ohne Adminrechte.
select set_config('request.jwt.claims', '', true);

update public.profiles
   set is_approved = false
 where id = 'a0000000-0000-0000-0000-00000000000b'::uuid;

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000b'::uuid);

select throws_ok(
  $q$update public.profiles set role = 'admin'
      where id = 'a0000000-0000-0000-0000-00000000000b'$q$,
  '42501'::char(5), null::text,
  'Nutzer kann sich auf der eigenen Zeile NICHT zum Admin machen (Trigger wirft 42501)'::text);

select throws_ok(
  $q$update public.profiles set is_approved = true
      where id = 'a0000000-0000-0000-0000-00000000000b'$q$,
  '42501'::char(5), null::text,
  'Nutzer kann sich auf der eigenen Zeile NICHT selbst freischalten (Trigger wirft 42501)'::text);

select is(
  pg_temp.affected(
    $q$update public.profiles set display_name = 'B hat sich umbenannt'
        where id = 'a0000000-0000-0000-0000-00000000000b'$q$),
  1::bigint,
  'harmlose Felder der eigenen Zeile bleiben aenderbar — die Sperre gilt nur fuer role und is_approved'::text);

select pg_temp.act_as_postgres();

select is(
  (select role::text from public.profiles
    where id = 'a0000000-0000-0000-0000-00000000000b'::uuid),
  'viewer',
  'die Rolle von B ist unveraendert — die Selbst-Eskalation lief ins Leere'::text);

-- --------------------------------------------------------------------------
-- Admin darf auch loeschen (restaurants_admin_all deckt DELETE mit ab)
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-0000000000ad'::uuid);

select is(
  pg_temp.affected(
    $q$delete from public.restaurants
        where id = 'c0000000-0000-0000-0000-00000000000a'$q$),
  1::bigint,
  'Admin kann ein fremdes Restaurant loeschen — genau eine Zeile'::text);

select pg_temp.act_as_postgres();

select * from finish();
rollback;
