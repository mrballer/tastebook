begin;
-- ===========================================================================
-- supabase/tests/_helpers.sql — Quelle der Wahrheit fuer die Impersonation
-- ===========================================================================
--
-- DIESE DATEI WIRD NICHT EINGEBUNDEN. pg_prove teilt keinen Zustand zwischen
-- Dateien, und pg_temp.*-Funktionen leben nur in der Transaktion, die sie
-- angelegt hat. Der Block zwischen den beiden Markierungszeilen weiter unten
-- wird deshalb WORTGLEICH in jede Testdatei kopiert. Wer hier etwas aendert,
-- aendert es in allen fuenf Kopien. Dass die Kopien uebereinstimmen, laesst
-- sich pruefen, indem man den markierten Bereich aus 010 bis 050 herausschneidet
-- und die Pruefsummen vergleicht — sie muessen identisch sein.
-- (060-hygiene.sql ist reine Introspektion und braucht die Helfer nicht.)
--
-- Die Datei ist zugleich der Selbsttest der Helfer: sie laeuft als regulaere
-- pgTAP-Datei mit und schlaegt rot aus, wenn die Impersonation nicht mehr
-- funktioniert. (Sie MUSS TAP ausgeben — pg_prove laeuft mit --ext .sql -r
-- ueber das ganze Verzeichnis und wertet eine stumme Datei als Fehler.)
--
-- Aufgeloeste Annahme A1 (RESEARCH Assumptions Log):
--   Die NOT-NULL-Spaltenmenge von auth.users ist GoTrue-versionsabhaengig.
--   Gemessen gegen GoTrue v2.194.0 / postgres 17.6.1.156 (supabase CLI 2.111.0):
--     select column_name from information_schema.columns
--      where table_schema='auth' and table_name='users' and is_nullable='NO';
--   -> id, is_sso_user (default false), is_anonymous (default false)
--   Die vier Token-Spalten (confirmation_token, email_change,
--   email_change_token_new, recovery_token) sind in dieser Version NULLABLE.
--   Sie werden trotzdem mit '' belegt, weil aeltere GoTrue-Versionen sie
--   NOT NULL fuehren und die leeren Strings dem entsprechen, was GoTrue selbst
--   schreibt. Die unten stehende Spaltenliste ist damit gegen die lokale
--   Datenbank verifiziert und nicht geraten.
--
-- Feste UUIDs statt Rueckgabewerten: pgTAP-Dateien sind reines SQL ohne
-- Variablen. Wer die IDs vorgibt, kann sie in jeder Assertion literal
-- hinschreiben, statt sie ueber Hilfstabellen nachzuschlagen (was unter
-- "set local role anon" an fehlenden Rechten auf die Temp-Tabelle scheitern
-- wuerde). Konvention:
--     a0000000-…  Nutzer      b0000000-…  Tastebooks   c0000000-…  Restaurants

-- pgTAP steht bewusst NICHT in der Migration. `supabase test db` legt die
-- Extension um den Lauf herum an und droppt sie wieder; das `if not exists`
-- hier existiert nur, damit die Datei auch ueber den Docker-freien Rueckfall
-- `supabase db query --file` laeuft (RESEARCH §6.1 Option B).
set local client_min_messages = warning;
create extension if not exists pgtap with schema extensions;

select plan(10);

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

-- Selbsttest ------------------------------------------------------------

select pg_temp.make_user('a0000000-0000-0000-0000-000000000001'::uuid,
                         'helper@test.local', 'helper-user');

select is(
  (select count(*) from public.profiles where id = 'a0000000-0000-0000-0000-000000000001'::uuid),
  1::bigint,
  'make_user legt ueber on_auth_user_created genau ein Profil an');

select is(
  (select slug from public.profiles where id = 'a0000000-0000-0000-0000-000000000001'::uuid),
  'helper-user',
  'make_user reicht den Wunsch-Slug aus raw_user_meta_data durch');

select pg_temp.act_as('a0000000-0000-0000-0000-000000000001'::uuid);

select is(current_user::text, 'authenticated',
  'act_as wechselt die Datenbankrolle auf authenticated');

select is(auth.uid(), 'a0000000-0000-0000-0000-000000000001'::uuid,
  'act_as setzt request.jwt.claims so, dass auth.uid() den Nutzer liefert');

select pg_temp.act_as_anon();

select is(current_user::text, 'anon',
  'act_as_anon wechselt die Datenbankrolle auf anon');

select ok(auth.uid() is null,
  'act_as_anon leert die Claims, auth.uid() ist NULL');

select pg_temp.act_as_postgres();

select is(current_user::text, 'postgres',
  'act_as_postgres stellt die Setup-Rolle wieder her');

select is(
  pg_temp.affected(
    $q$update public.profiles set display_name = 'geaendert'
        where id = 'a0000000-0000-0000-0000-000000000001'$q$),
  1::bigint,
  'affected() liefert die Zeilenzahl eines treffenden UPDATE');

select is(
  pg_temp.affected(
    $q$update public.profiles set display_name = 'egal'
        where id = '00000000-0000-0000-0000-0000000000ff'$q$),
  0::bigint,
  'affected() liefert 0 bei einem UPDATE ohne Treffer — die Form, in der jede RLS-Ablehnung sichtbar wird');

-- Der einzige Grund, warum diese Datei ohne Aufraeumen auskommt.
select ok(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relname = 'profiles') = 1,
  'die Tests laufen gegen public.profiles, nicht gegen eine Kopie');

select * from finish();
rollback;
