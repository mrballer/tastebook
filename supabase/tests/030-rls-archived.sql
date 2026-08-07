begin;
-- ===========================================================================
-- 030-rls-archived.sql — die BROW-08-Wahrheitstabelle
-- Belegt BROW-08 (archiviert = unsichtbar fuer Fremde) und bewacht §2.3
-- ===========================================================================
--
-- Wahrheitstabelle aus der Policy-Konstruktion (zwei permissive SELECT-
-- Policies, ODER-verknuepft):
--
--   Betrachter          | nicht archiviert | eigenes archiviert | fremdes archiviert
--   --------------------+------------------+--------------------+-------------------
--   anonym              | sichtbar         | —                  | unsichtbar
--   eingeloggt, fremd   | sichtbar         | —                  | unsichtbar
--   Besitzer            | sichtbar         | sichtbar           | unsichtbar
--   Admin               | sichtbar         | sichtbar           | sichtbar
--
-- App-seitige notFound()-Guards sind umgehbar; nur die Policy schliesst das
-- wirklich. Deshalb steht dieser Nachweis hier und nicht im UI-Test.

set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(12);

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

-- Setup ---------------------------------------------------------------------

select pg_temp.make_user('a0000000-0000-0000-0000-00000000000a'::uuid,
                         'owner@test.local', 'owner-user');
select pg_temp.make_user('a0000000-0000-0000-0000-00000000000b'::uuid,
                         'stranger@test.local', 'stranger-user');
select pg_temp.make_user('a0000000-0000-0000-0000-0000000000ad'::uuid,
                         'admin@test.local', 'admin-user');

update public.profiles
   set role = 'admin', is_approved = true
 where id = 'a0000000-0000-0000-0000-0000000000ad'::uuid;

update public.profiles
   set is_approved = true
 where id = 'a0000000-0000-0000-0000-00000000000a'::uuid;

insert into public.tastebooks (id, owner_id, title)
values ('b0000000-0000-0000-0000-00000000000a'::uuid,
        'a0000000-0000-0000-0000-00000000000a'::uuid,
        'Buch des Besitzers');

insert into public.restaurants (id, tastebook_id, name, archived_at)
values ('c0000000-0000-0000-0000-000000000001'::uuid,
        'b0000000-0000-0000-0000-00000000000a'::uuid,
        'Aktives Restaurant', null),
       ('c0000000-0000-0000-0000-000000000002'::uuid,
        'b0000000-0000-0000-0000-00000000000a'::uuid,
        'Archiviertes Restaurant', now());

-- --------------------------------------------------------------------------
-- Anonymer Besucher
-- --------------------------------------------------------------------------

select pg_temp.act_as_anon();

-- WICHTIG — DIESE ASSERTION HAT ZWEI ZWECKE UND IST KEIN DUPLIKAT.
-- Neben "anon darf ueberhaupt lesen" beweist sie, dass KEINE der TO-anon-
-- Policies eine Funktion im Schema private aufruft. Taete sie es, kaeme
-- "42501: permission denied for schema private" — und das saehe aus wie ein
-- RLS-Bug, waere aber ein Grant-Bug. Sie ist der dynamische Gegenpart zu
-- anon_has_private = false aus scripts/verify-schema.sql. Nicht entfernen.
select lives_ok(
  $q$select count(*) from public.restaurants$q$,
  'anon kann public.restaurants lesen, ohne das Schema private zu beruehren'::text);

select results_eq(
  $q$select count(*) from public.restaurants$q$,
  array[1::bigint],
  'anon sieht genau das eine nicht archivierte Restaurant'::text);

select is_empty(
  $q$select 1 from public.restaurants
      where id = 'c0000000-0000-0000-0000-000000000002'$q$,
  'anon sieht das archivierte Restaurant nicht — auch nicht per Direktlink'::text);

select isnt_empty(
  $q$select 1 from public.restaurants
      where id = 'c0000000-0000-0000-0000-000000000001'$q$,
  'anon sieht das aktive Restaurant'::text);

-- --------------------------------------------------------------------------
-- Eingeloggt, aber fremd
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000b'::uuid);

select is_empty(
  $q$select 1 from public.restaurants
      where id = 'c0000000-0000-0000-0000-000000000002'$q$,
  'ein fremder eingeloggter Nutzer sieht das archivierte Restaurant nicht'::text);

select results_eq(
  $q$select count(*) from public.restaurants$q$,
  array[1::bigint],
  'ein fremder eingeloggter Nutzer sieht genau ein Restaurant'::text);

-- --------------------------------------------------------------------------
-- Besitzer
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a'::uuid);

select isnt_empty(
  $q$select 1 from public.restaurants
      where id = 'c0000000-0000-0000-0000-000000000002'$q$,
  'der Besitzer sieht sein archiviertes Restaurant'::text);

select results_eq(
  $q$select count(*) from public.restaurants$q$,
  array[2::bigint],
  'der Besitzer sieht beide Restaurants'::text);

-- --------------------------------------------------------------------------
-- Admin (fremdes Tastebook)
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-0000000000ad'::uuid);

select isnt_empty(
  $q$select 1 from public.restaurants
      where id = 'c0000000-0000-0000-0000-000000000002'$q$,
  'der Admin sieht auch ein fremdes archiviertes Restaurant'::text);

select results_eq(
  $q$select count(*) from public.restaurants$q$,
  array[2::bigint],
  'der Admin sieht beide Restaurants'::text);

select pg_temp.act_as_postgres();

-- --------------------------------------------------------------------------
-- Statische Waechter
-- --------------------------------------------------------------------------
-- Genau ZWEI permissive SELECT-Policies. Eine einzige hiesse: USING (true) ist
-- zurueck. Eine "zusaetzliche strengere Policy" wuerde dann nichts bewirken,
-- weil permissive Policies ODER-verknuepft werden.
select results_eq(
  $q$select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'restaurants'
        and cmd = 'SELECT'$q$,
  array[2::bigint],
  'genau zwei permissive SELECT-Policies auf restaurants (1 hiesse: USING (true) lebt wieder)'::text);

-- Statischer Gegenpart zum lives_ok oben: greift eine TO-anon-Policy je ins
-- Schema private, faellt das hier auf, bevor es jemand dynamisch ausloest.
select is_empty(
  $q$select policyname from pg_policies
      where schemaname = 'public'
        and 'anon' = any(roles)
        and (coalesce(qual, '') like '%private.%'
          or coalesce(with_check, '') like '%private.%')$q$,
  'keine TO-anon-Policy ruft eine Funktion aus dem Schema private auf'::text);

select * from finish();
rollback;
