begin;
-- ===========================================================================
-- 040-storage.sql — pfadgebundene Bildrechte inklusive DELETE
-- Belegt FOUND-06
-- ===========================================================================
--
-- Pfadkonvention: <tastebook_id>/<restaurant_id>.<ext>. storage.foldername(name)
-- liefert alle Segmente ausser dem letzten, (…)[1] ist damit die tastebook_id.
-- Die App laedt bereits so hoch — hier wird die Konvention erzwungen, nicht
-- geaendert.
--
-- Hier wird NICHT `alter table storage.objects …` ausgeloest: RLS ist dort
-- bereits aktiv und postgres besitzt die Tabelle nicht
-- (supabase_storage_admin tut es).
--
-- Wie in 020 gilt: UPDATE-/DELETE-Ablehnungen durch RLS werfen keine
-- Exception, sie treffen null Zeilen. Deshalb Zeilenzahlen statt throws_ok.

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
                         'ownera@test.local', 'owner-a');
select pg_temp.make_user('a0000000-0000-0000-0000-00000000000b'::uuid,
                         'ownerb@test.local', 'owner-b');
-- Der viewer bleibt bewusst auf den Trigger-Defaults: is_approved = false,
-- role = 'viewer'. Genau so sieht ein frisch registrierter, noch nicht
-- freigegebener Nutzer aus.
select pg_temp.make_user('a0000000-0000-0000-0000-00000000000c'::uuid,
                         'viewer@test.local', 'viewer-user');

update public.profiles set is_approved = true
 where id in ('a0000000-0000-0000-0000-00000000000a'::uuid,
              'a0000000-0000-0000-0000-00000000000b'::uuid);

insert into public.tastebooks (id, owner_id, title) values
  ('b0000000-0000-0000-0000-00000000000a'::uuid,
   'a0000000-0000-0000-0000-00000000000a'::uuid, 'Buch A'),
  ('b0000000-0000-0000-0000-00000000000b'::uuid,
   'a0000000-0000-0000-0000-00000000000b'::uuid, 'Buch B');

insert into public.restaurants (id, tastebook_id, name) values
  ('c0000000-0000-0000-0000-000000000001'::uuid,
   'b0000000-0000-0000-0000-00000000000a'::uuid, 'Restaurant A1');

-- Bestehendes Bild im fremden Ordner, als postgres eingefuegt (RLS-frei).
insert into storage.objects (bucket_id, name, owner, owner_id) values
  ('restaurant-images',
   'b0000000-0000-0000-0000-00000000000b/vorhanden.jpg',
   'a0000000-0000-0000-0000-00000000000b'::uuid,
   'a0000000-0000-0000-0000-00000000000b');

-- storage.objects traegt einen BEFORE-DELETE-STATEMENT-Trigger
-- (storage.protect_delete), der JEDES direkte DELETE mit 42501 abweist —
-- auch eines, das null Zeilen treffen wuerde. Ohne diesen Schalter wuerden
-- die beiden DELETE-Assertions unten den Storage-API-Schutz messen statt RLS.
-- Der Schalter ist transaktionslokal und ueberlebt den Rollenwechsel.
select set_config('storage.allow_delete_query', 'true', true);

-- --------------------------------------------------------------------------
-- Besitzer A — eigener Ordner offen, fremder dicht
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000a'::uuid);

select lives_ok(
  $q$insert into storage.objects (bucket_id, name, owner, owner_id)
     values ('restaurant-images',
             'b0000000-0000-0000-0000-00000000000a/c0000000-0000-0000-0000-000000000001.jpg',
             'a0000000-0000-0000-0000-00000000000a',
             'a0000000-0000-0000-0000-00000000000a')$q$,
  'Besitzer A kann in seinen eigenen Ordner hochladen'::text);

-- Die Kernaussage von FOUND-06.
select throws_ok(
  $q$insert into storage.objects (bucket_id, name, owner, owner_id)
     values ('restaurant-images',
             'b0000000-0000-0000-0000-00000000000b/hack.jpg',
             'a0000000-0000-0000-0000-00000000000a',
             'a0000000-0000-0000-0000-00000000000a')$q$,
  '42501'::char(5), null::text,
  'Besitzer A kann NICHT in den Ordner von B hochladen'::text);

-- Erwartet wird ausdruecklich 42501 — eine saubere Rechte-Ablehnung. Ein
-- Datenbank-Typfehler (invalid input syntax for uuid) waere das Signal, dass
-- private.owns_tastebook_folder doch einen ::uuid-Cast macht. storage.foldername
-- liefert fuer einen pfadlosen Namen ein leeres Array, (…)[1] ist damit NULL.
select throws_ok(
  $q$insert into storage.objects (bucket_id, name, owner, owner_id)
     values ('restaurant-images', 'ohne-ordner.jpg',
             'a0000000-0000-0000-0000-00000000000a',
             'a0000000-0000-0000-0000-00000000000a')$q$,
  '42501'::char(5), null::text,
  'ein Upload ohne Ordnersegment wird sauber mit 42501 abgelehnt, nicht mit einem Typfehler'::text);

-- BEWUSST BREITE SELECT-POLICY — NICHT "HAERTEN".
-- Der Bucket ist oeffentlich, fuer den Lesepfad ist die Policy ohnehin
-- dekorativ. Wichtiger: die App laedt mit { upsert: true } hoch, und Supabase
-- verlangt dafuer zusaetzlich SELECT und UPDATE. Eine enge SELECT-Policy
-- wuerde den Bildersatz still brechen. Diese Assertion haelt das fest.
select isnt_empty(
  $q$select 1 from storage.objects
      where name = 'b0000000-0000-0000-0000-00000000000b/vorhanden.jpg'$q$,
  'Besitzer A darf fremde Objekte LESEN — die SELECT-Policy ist absichtlich breit (Upsert-Pfad)'::text);

select is(
  pg_temp.affected(
    $q$update storage.objects set metadata = '{"gehackt": true}'::jsonb
        where name = 'b0000000-0000-0000-0000-00000000000b/vorhanden.jpg'$q$),
  0::bigint,
  'Besitzer A trifft beim UPDATE auf ein fremdes Objekt null Zeilen'::text);

select is(
  pg_temp.affected(
    $q$update storage.objects set metadata = '{"eigenes": true}'::jsonb
        where name = 'b0000000-0000-0000-0000-00000000000a/c0000000-0000-0000-0000-000000000001.jpg'$q$),
  1::bigint,
  'Besitzer A kann sein eigenes Objekt ersetzen — genau eine Zeile'::text);

select is(
  pg_temp.affected(
    $q$delete from storage.objects
        where name = 'b0000000-0000-0000-0000-00000000000b/vorhanden.jpg'$q$),
  0::bigint,
  'Besitzer A trifft beim DELETE auf ein fremdes Objekt null Zeilen'::text);

select is(
  pg_temp.affected(
    $q$delete from storage.objects
        where name = 'b0000000-0000-0000-0000-00000000000a/c0000000-0000-0000-0000-000000000001.jpg'$q$),
  1::bigint,
  'Besitzer A kann sein eigenes Objekt loeschen — genau eine Zeile (die Policy fehlte bisher komplett)'::text);

-- --------------------------------------------------------------------------
-- Unfreigegebener viewer und anonymer Besucher
-- --------------------------------------------------------------------------

select pg_temp.act_as('a0000000-0000-0000-0000-00000000000c'::uuid);

select throws_ok(
  $q$insert into storage.objects (bucket_id, name, owner, owner_id)
     values ('restaurant-images',
             'b0000000-0000-0000-0000-00000000000a/x.jpg',
             'a0000000-0000-0000-0000-00000000000c',
             'a0000000-0000-0000-0000-00000000000c')$q$,
  '42501'::char(5), null::text,
  'ein unfreigegebener viewer kann in keinen fremden Ordner hochladen'::text);

select pg_temp.act_as_anon();

select throws_ok(
  $q$insert into storage.objects (bucket_id, name)
     values ('restaurant-images', 'b0000000-0000-0000-0000-00000000000a/anon.jpg')$q$,
  '42501'::char(5), null::text,
  'ein anonymer Besucher kann ueberhaupt nichts hochladen'::text);

select pg_temp.act_as_postgres();

-- --------------------------------------------------------------------------
-- Statische Waechter
-- --------------------------------------------------------------------------

select ok(
  (select relrowsecurity from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'storage' and c.relname = 'objects'),
  'RLS ist auf storage.objects aktiv'::text);

select results_eq(
  $q$select count(*) from pg_policies
      where schemaname = 'storage' and tablename = 'objects'
        and cmd in ('INSERT', 'UPDATE', 'DELETE')
        and policyname like 'restaurant_images%'$q$,
  array[3::bigint],
  'insert, update und delete sind je einmal pfadgebunden geregelt'::text);

select * from finish();
rollback;
