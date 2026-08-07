begin;
-- ===========================================================================
-- 010-schema.sql — Struktur, Typen, Wertebereiche, Indizes, Seeds
-- Belegt FOUND-01, FOUND-02, FOUND-03, FOUND-07, FOUND-09
-- ===========================================================================
--
-- Alle Assertions dieser Datei laufen als `postgres` (BYPASSRLS). Das ist
-- Absicht: hier werden CHECK-Constraints und Katalogeintraege geprueft, nicht
-- Policies. Die Zugriffsregeln stehen in 020/030/040.
--
-- BEKANNTES, GEWOLLTES VERHALTEN — numeric(2,1) rundet VOR der CHECK-Pruefung:
--   3.7  -> abgelehnt                         (Erfolgskriterium 2)
--   3.74 -> gerundet auf 3.7 -> abgelehnt
--   2.49 -> gerundet auf 2.5 -> AKZEPTIERT
-- Das ist bei kontrollierten Eingaben (Radiobuttons/Halbstern-Widget)
-- harmlos und wird hier bewusst als Verhalten festgeschrieben, nicht
-- "repariert" — ein eigener Domain-Typ waere die Alternative, und
-- `supabase gen types` bildet Custom-Domains auf `unknown` ab (bricht DEPL-05).

set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(40);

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

select pg_temp.make_user('a0000000-0000-0000-0000-000000000001'::uuid,
                         'schema@test.local', 'schema-user');

insert into public.tastebooks (id, owner_id, title)
values ('b0000000-0000-0000-0000-000000000001'::uuid,
        'a0000000-0000-0000-0000-000000000001'::uuid,
        'Schema-Testbuch');

-- FOUND-02: halbe Sterne als numeric(2,1) ------------------------------------

select col_type_is('public'::name, 'restaurants'::name, 'rating_overall'::name,
  'numeric(2,1)'::text, 'rating_overall ist numeric(2,1) — halbe Sterne'::text);
select col_type_is('public'::name, 'restaurants'::name, 'rating_cuisine'::name,
  'numeric(2,1)'::text, 'rating_cuisine ist numeric(2,1)'::text);
select col_type_is('public'::name, 'restaurants'::name, 'rating_service'::name,
  'numeric(2,1)'::text, 'rating_service ist numeric(2,1)'::text);
select col_type_is('public'::name, 'restaurants'::name, 'rating_ambiance'::name,
  'numeric(2,1)'::text, 'rating_ambiance ist numeric(2,1)'::text);
select col_type_is('public'::name, 'restaurants'::name, 'rating_price'::name,
  'numeric(2,1)'::text, 'rating_price ist numeric(2,1)'::text);

-- FOUND-03: Bewertungen duerfen fehlen ---------------------------------------

select col_is_null('public'::name, 'restaurants'::name, 'rating_overall'::name,
  'rating_overall ist nullable — keine erfundenen Werte beim Import'::text);
select col_is_null('public'::name, 'restaurants'::name, 'rating_cuisine'::name,
  'rating_cuisine ist nullable'::text);
select col_is_null('public'::name, 'restaurants'::name, 'rating_service'::name,
  'rating_service ist nullable'::text);
select col_is_null('public'::name, 'restaurants'::name, 'rating_ambiance'::name,
  'rating_ambiance ist nullable'::text);
select col_is_null('public'::name, 'restaurants'::name, 'rating_price'::name,
  'rating_price ist nullable'::text);

-- FOUND-02, Erfolgskriterium 2 woertlich: 3,7 raus, 3,5 rein -----------------

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, rating_overall)
     values ('b0000000-0000-0000-0000-000000000001', 'Drei-Komma-Sieben', 3.7)$q$,
  '23514'::char(5), null::text,
  'Bewertung 3,7 wird von der Datenbank abgelehnt (CHECK 23514)'::text);

select lives_ok(
  $q$insert into public.restaurants (tastebook_id, name, rating_overall)
     values ('b0000000-0000-0000-0000-000000000001', 'Drei-Komma-Fuenf', 3.5)$q$,
  'Bewertung 3,5 wird angenommen'::text);

select lives_ok(
  $q$insert into public.restaurants (tastebook_id, name, rating_overall)
     values ('b0000000-0000-0000-0000-000000000001', 'Ohne Bewertung', null)$q$,
  'Bewertung NULL wird angenommen'::text);

-- Dokumentiertes Rundungsverhalten von numeric(2,1)
select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, rating_overall)
     values ('b0000000-0000-0000-0000-000000000001', 'Drei-Komma-Vieruzwanzig', 3.74)$q$,
  '23514'::char(5), null::text,
  '3,74 rundet auf 3,7 und wird ebenfalls abgelehnt'::text);

select lives_ok(
  $q$insert into public.restaurants (tastebook_id, name, rating_overall)
     values ('b0000000-0000-0000-0000-000000000001', 'Zwei-Komma-Neunundvierzig', 2.49)$q$,
  '2,49 rundet auf 2,5 und wird angenommen (bekanntes, akzeptiertes Verhalten)'::text);

-- FOUND-07: neue Spalten -----------------------------------------------------

select has_column('public'::name, 'restaurants'::name, 'city'::name,
  'restaurants.city existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'latitude'::name,
  'restaurants.latitude existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'longitude'::name,
  'restaurants.longitude existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'would_return'::name,
  'restaurants.would_return existiert (dreiwertig: ja/nein/unbekannt)'::text);
select has_column('public'::name, 'restaurants'::name, 'osm_type'::name,
  'restaurants.osm_type existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'osm_id'::name,
  'restaurants.osm_id existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'last_visited_at'::name,
  'restaurants.last_visited_at existiert'::text);
select has_column('public'::name, 'restaurants'::name, 'import_ref'::name,
  'restaurants.import_ref existiert (Idempotenz-Schluessel Phase 4)'::text);
select has_column('public'::name, 'restaurants'::name, 'phone'::name,
  'restaurants.phone existiert'::text);

-- FOUND-07: Wertebereiche ----------------------------------------------------

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, latitude)
     values ('b0000000-0000-0000-0000-000000000001', 'Nordpol plus eins', 91)$q$,
  '23514'::char(5), null::text,
  'latitude = 91 wird abgelehnt'::text);

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, longitude)
     values ('b0000000-0000-0000-0000-000000000001', 'Ostwaerts', 181)$q$,
  '23514'::char(5), null::text,
  'longitude = 181 wird abgelehnt'::text);

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, osm_type, osm_id)
     values ('b0000000-0000-0000-0000-000000000001', 'Planet', 'planet', 1)$q$,
  '23514'::char(5), null::text,
  'osm_type = planet wird abgelehnt (nur node/way/relation)'::text);

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, osm_type)
     values ('b0000000-0000-0000-0000-000000000001', 'Halbe OSM-Referenz', 'node')$q$,
  '23514'::char(5), null::text,
  'osm_type ohne osm_id wird abgelehnt — nie halb befuellt'::text);

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, website)
     values ('b0000000-0000-0000-0000-000000000001', 'XSS-Versuch', 'javascript:alert(1)')$q$,
  '23514'::char(5), null::text,
  'website = javascript:alert(1) wird abgelehnt (R7)'::text);

select throws_ok(
  $q$insert into public.restaurants (tastebook_id, name, google_maps_url)
     values ('b0000000-0000-0000-0000-000000000001', 'XSS-Versuch 2', 'javascript:alert(1)')$q$,
  '23514'::char(5), null::text,
  'google_maps_url = javascript:alert(1) wird abgelehnt'::text);

select lives_ok(
  $q$insert into public.restaurants (tastebook_id, name, website)
     values ('b0000000-0000-0000-0000-000000000001', 'Echte Website', 'https://example.com')$q$,
  'https://-URL wird angenommen'::text);

-- Genau ein Tastebook pro Besitzer (die drei .single()-Abfragen der App) ------

select col_is_unique('public'::name, 'tastebooks'::name, array['owner_id']::name[],
  'tastebooks.owner_id ist unique — genau ein Tastebook pro Besitzer'::text);

-- FOUND-09: Rueckwaertsindizes der Join-Tabellen -----------------------------

select has_index('public'::name, 'restaurant_cuisines'::name,
  'restaurant_cuisines_cuisine_id_idx'::name,
  'Index auf restaurant_cuisines.cuisine_id existiert (FOUND-09)'::text);
select has_index('public'::name, 'restaurant_styles'::name,
  'restaurant_styles_style_id_idx'::name,
  'Index auf restaurant_styles.style_id existiert (FOUND-09)'::text);
select has_index('public'::name, 'restaurant_tags'::name,
  'restaurant_tags_tag_id_idx'::name,
  'Index auf restaurant_tags.tag_id existiert (FOUND-09)'::text);

-- FOUND-01: die Migration ist wirklich angewendet — Zahlen statt Schweigen ----

select results_eq(
  $q$select count(*) from public.cuisine_categories$q$,
  array[40::bigint],
  '40 Kuechen sind eingespielt'::text);

select results_eq(
  $q$select count(*) from public.style_categories$q$,
  array[6::bigint],
  '6 Stile sind eingespielt'::text);

select results_eq(
  $q$select count(*) from public.tags$q$,
  array[5::bigint],
  '5 Tags sind eingespielt'::text);

select results_eq(
  $q$select count(*) from storage.buckets where id = 'restaurant-images'$q$,
  array[1::bigint],
  'der Bucket restaurant-images existiert'::text);

select results_eq(
  $q$select public, file_size_limit from storage.buckets where id = 'restaurant-images'$q$,
  $q$values (true, 5242880::bigint)$q$,
  'der Bucket ist oeffentlich und auf 5 MB begrenzt'::text);

select * from finish();
rollback;
