begin;
-- ===========================================================================
-- 050-signup-slug.sql — der Slug-Retry im Registrierungs-Trigger
-- Belegt FOUND-08 (sequenziell)
-- ===========================================================================
--
-- EHRLICHE GRENZE DIESER DATEI: pgTAP laeuft in EINER Transaktion und kann
-- echte Nebenlaeufigkeit prinzipiell nicht abbilden. Erfolgskriterium 1
-- ("zwei GLEICHZEITIGE Registrierungen mit demselben Wunsch-Slug") wird
-- deshalb zusaetzlich von scripts/smoke-concurrent-signup.mts belegt —
-- aufrufbar ueber `npm run smoke`. Diese Datei beweist die sequenzielle
-- Haelfte, das Smoke-Skript die nebenlaeufige.
--
-- Der eigentliche Beweis ist nicht die Slug-Liste, sondern die Anzahl der
-- Zeilen in auth.users: ohne die Subtransaktion im EXCEPTION-Block des
-- Triggers rollt die unique_violation den auth.users-INSERT mit zurueck, und
-- die Registrierung scheitert komplett. Eine gruene Slug-Assertion ohne die
-- Zaehl-Assertion waere wertlos.

set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(9);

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
-- Drei Registrierungen mit demselben Wunsch-Slug
-- --------------------------------------------------------------------------
-- Die drei Kollisionsnutzer bekommen die Domain x.de, alle Sonderfaelle
-- weiter unten die Domain y.de. Damit bleiben die drei Assertions unten
-- unabhaengig von der Reihenfolge und von spaeteren Ergaenzungen.

select pg_temp.make_user('a@x.de', 'anna');
select pg_temp.make_user('b@x.de', 'anna');
select pg_temp.make_user('c@x.de', 'anna');

select results_eq(
  $q$select slug from public.profiles where email like '%@x.de' order by slug$q$,
  array['anna', 'anna-2', 'anna-3'],
  'drei identische Wunsch-Slugs werden zu anna, anna-2 und anna-3'::text);

select results_eq(
  $q$select count(*) from auth.users where email like '%@x.de'$q$,
  array[3::bigint],
  'alle drei Registrierungen sind durchgekommen — keine ist an der Slug-Kollision gescheitert'::text);

select results_eq(
  $q$select count(*) from public.profiles where email like '%@x.de'$q$,
  array[3::bigint],
  'zu jeder Registrierung existiert ein Profil'::text);

-- --------------------------------------------------------------------------
-- Reservierte Slugs: statische Next.js-Routen gewinnen gegen /[slug]
-- --------------------------------------------------------------------------
-- Ohne die Reservierungsliste haette ein Nutzer mit dem Slug "admin" ein von
-- /admin verschattetes, dauerhaft unerreichbares Tastebook.

select pg_temp.make_user('d@y.de', 'ADMIN');

select is(
  (select slug from public.profiles where email = 'd@y.de'),
  'admin-1',
  'der reservierte Wunsch-Slug ADMIN wird zu admin-1, nicht zu admin'::text);

select pg_temp.make_user('g@y.de', 'Login');

select is(
  (select slug from public.profiles where email = 'g@y.de'),
  'login-1',
  'auch Login landet auf login-1 — die Reservierungsliste ist kein Einzelfall'::text);

-- --------------------------------------------------------------------------
-- Umlaut-Transliteration
-- --------------------------------------------------------------------------
-- Die heutige TypeScript-Variante wuerde aus "Müller Straße" ein "mller"
-- machen. public.slugify bildet ae/oe/ue/ss ab; src/lib/slug.ts muss
-- wortgleich dieselbe Regel abbilden.

select pg_temp.make_user('e@y.de', 'Müller Straße');

select is(
  (select slug from public.profiles where email = 'e@y.de'),
  'mueller-strasse',
  'Mueller Strasse wird zu mueller-strasse, nicht zu mller'::text);

-- --------------------------------------------------------------------------
-- Rueckfall ohne Wunsch-Slug
-- --------------------------------------------------------------------------

select pg_temp.make_user('fallback@y.de', null);

select is(
  (select slug from public.profiles where email = 'fallback@y.de'),
  'fallback',
  'ohne Wunsch-Slug wird der lokale Teil der E-Mail verwendet'::text);

-- --------------------------------------------------------------------------
-- Invarianten ueber alle erzeugten Profile
-- --------------------------------------------------------------------------

select results_eq(
  $q$select count(*) from public.profiles where slug <> lower(slug)$q$,
  array[0::bigint],
  'kein gespeicherter Slug enthaelt Grossbuchstaben'::text);

select is_empty(
  $q$select slug from public.profiles
      where slug !~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$'$q$,
  'jeder gespeicherte Slug erfuellt das URL-Format'::text);

select * from finish();
rollback;
