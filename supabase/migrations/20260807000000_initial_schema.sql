-- Tastebook — Baseline-Migration
--
-- Ersetzt die alte Datei 001_initial_schema.sql vollstaendig (Squash).
-- Die App war nie deployed, es existieren nirgends Daten — dies ist die
-- einzige Migration, die das vollstaendige Schema aufbaut. Ab dem ersten
-- Push in Plan 01-06 gilt: nur noch additive Migrationen.
--
-- Stil: alle Schluesselwoerter klein, Indizes in Postgres-Suffixform
-- (<tabelle>_<spalten>_idx/_key), Policies als <tabelle>_<befehl>_<geltungsbereich>,
-- alle Constraints benannt (der Slug-Retry-Loop liest constraint_name),
-- (select auth.uid()) statt nacktem Aufruf, TO-Klausel auf jeder Policy,
-- WITH CHECK auf jedem UPDATE.
-- Kommentare deutsch, Bezeichner englisch.
--
-- Abschnitte:
--   1  Schemas
--   2  Enums
--   3  Utility-Funktionen
--   4  Tabellen
--   5  Constraints und Indizes
--   6  private-Helfer (security definer)
--   7  Grants fuer das Schema private
--   7b Tabellen-Grants fuer die API-Rollen
--   8  E-Mail-Schutz und Admin-RPC
--   9  Trigger-Funktionen und Trigger
--  10  Seed-Daten
--  11  RLS scharfschalten
--  12  Policies auf public.*
--  13  Storage-Bucket und Policies


-- ============================================================================
-- Abschnitt 1 — Schemas
-- ============================================================================

-- Helfer fuer die Policy-Auswertung liegen bewusst NICHT in public: public ist
-- ein exposed Schema, dort waere is_admin() als POST /rest/v1/rpc/is_admin fuer
-- jeden aufrufbar und owns_tastebook(uuid) ein Besitz-Orakel. PostgREST muss von
-- diesen Funktionen nichts wissen, solange die Policies das Schema explizit nennen.
create schema if not exists private;


-- ============================================================================
-- Abschnitt 2 — Enums
-- ============================================================================

create type public.user_role as enum ('viewer', 'owner', 'admin');


-- ============================================================================
-- Abschnitt 3 — Utility-Funktionen
-- ============================================================================

-- Normalisierer fuer Slugs. immutable, damit auch in Indizes/generierten Spalten
-- nutzbar. Kein unaccent(): das ist nur stable, und deutsche Umlaute sollen
-- ae/oe/ue/ss werden, nicht a/o/u/s — "Mueller", nicht "muller".
-- Die TypeScript-Kopie in src/lib/slug.ts muss wortgleich dieselbe Regel abbilden.
create or replace function public.slugify(p_input text)
returns text
language sql
immutable
set search_path = ''
as $$
  select left(
    trim(both '-' from
      regexp_replace(
        regexp_replace(
          replace(replace(replace(replace(
            lower(coalesce(p_input, '')),
            'ä','ae'), 'ö','oe'), 'ü','ue'), 'ß','ss'),
          '[^a-z0-9]+', '-', 'g'),
        '-{2,}', '-', 'g')),
    48);
$$;


-- ============================================================================
-- Abschnitt 4 — Tabellen
-- ============================================================================
-- Reihenfolge ohne Vorwaertsreferenzen: profiles, tastebooks, restaurants,
-- Taxonomien, Join-Tabellen.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  display_name text not null,
  -- Eindeutigkeit ist case-insensitiv, weil die CHECK-Constraint garantiert,
  -- dass gespeicherte Slugs immer klein sind. Die App kann damit ohne lower()
  -- in der Query arbeiten (das wuerde den Index umgehen).
  slug text not null
    constraint profiles_slug_lowercase check (slug = lower(slug))
    constraint profiles_slug_format check (slug ~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$'),
  avatar_url text,
  is_approved boolean not null default false,
  role public.user_role not null default 'viewer',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Der Name ist load-bearing: handle_new_user() liest ihn ueber
  -- GET STACKED DIAGNOSTICS und unterscheidet damit eine Slug-Kollision
  -- (wiederholbar) von einer PK-Kollision (muss durchschlagen).
  constraint profiles_slug_key unique (slug)
);

create table public.tastebooks (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Genau ein Tastebook pro Besitzer. Ohne das liefern die drei .single()-
  -- Abfragen in der App einen Fehler, sobald ein zweites entsteht.
  constraint tastebooks_owner_id_key unique (owner_id)
);

create table public.restaurants (
  id uuid primary key default gen_random_uuid(),
  tastebook_id uuid not null references public.tastebooks (id) on delete cascade,
  name text not null,
  image_url text,
  address text,
  -- Neu (FOUND-07): Stadt, Koordinaten, OSM-Referenz, Telefon, Import-Schluessel.
  -- Alle nullable — der Import aus der PowerPoint hat Luecken, und Werte
  -- werden niemals erfunden.
  city text,
  latitude numeric(9,6),
  longitude numeric(9,6),
  -- Zwei Spalten statt eines Textfelds "node/240109189": die kanonische
  -- Quellen-URL https://www.openstreetmap.org/{osm_type}/{osm_id} ist damit
  -- ohne Parsen zusammensetzbar, und (tastebook_id, osm_type, osm_id) ist die
  -- beste verfuegbare Dubletten-Bremse. osm_id ist der stabile OSM-Schluessel,
  -- nicht Nominatims instanzabhaengige place_id.
  osm_type text,
  osm_id bigint,
  phone text,
  -- Name bleibt wie er ist: die Spalte wird an vier Stellen gelesen/geschrieben,
  -- Umbenennen ist Churn in der riskantesten Phase. Phase 2 schreibt das
  -- Formular ohnehin um.
  google_maps_url text,
  website text,
  notes text,
  -- Deutsche Volltextsuche, unveraendert aus der alten Migration uebernommen,
  -- nur inline statt als nachgelagertes ALTER TABLE. Das explizite
  -- 'german'-Literal macht den Ausdruck immutable; die Typaenderung bei den
  -- Bewertungen beruehrt ihn nicht (fts speist sich nur aus name und notes).
  fts tsvector generated always as (
    setweight(to_tsvector('german', coalesce(name, '')), 'A') ||
    setweight(to_tsvector('german', coalesce(notes, '')), 'B')
  ) stored,
  visit_count integer not null default 0,
  last_visited_at date,
  -- Dreiwertig: ja / nein / unbekannt. NOT NULL wuerde beim Import
  -- erfundene Werte erzwingen.
  would_return boolean,
  is_favorite boolean not null default false,
  is_closed boolean not null default false,
  -- FOUND-02/FOUND-03: halbe Sterne, nullable.
  -- Bewusst kein eigener Domain-Typ: supabase gen types bildet Custom-Domains
  -- auf "unknown" ab und wuerde DEPL-05 brechen.
  -- Die IN-Liste ist gewollt: NULL IN (…) ergibt NULL, der CHECK gilt damit
  -- als erfuellt — genau richtig fuer nullable Spalten.
  rating_overall numeric(2,1)
    constraint restaurants_rating_overall_check
    check (rating_overall in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_cuisine numeric(2,1)
    constraint restaurants_rating_cuisine_check
    check (rating_cuisine in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_service numeric(2,1)
    constraint restaurants_rating_service_check
    check (rating_service in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_ambiance numeric(2,1)
    constraint restaurants_rating_ambiance_check
    check (rating_ambiance in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_price numeric(2,1)
    constraint restaurants_rating_price_check
    check (rating_price in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  -- Idempotenz-Schluessel fuer den Import in Phase 4.
  import_ref text,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint restaurants_latitude_range
    check (latitude is null or latitude between -90 and 90),
  constraint restaurants_longitude_range
    check (longitude is null or longitude between -180 and 180),
  -- Nie halb befuellt.
  constraint restaurants_osm_ref_complete
    check ((osm_type is null) = (osm_id is null)),
  constraint restaurants_osm_type_valid
    check (osm_type is null or osm_type in ('node','way','relation')),
  -- Verhindert javascript:-URIs im gerenderten href. Datenbankseitig, damit
  -- die Regel fuer alle drei Schreibpfade gilt: Browser, Server Actions
  -- (Phase 2) und Import-Skript (Phase 4).
  constraint restaurants_website_url_check
    check (website is null or website ~* '^https?://'),
  constraint restaurants_google_maps_url_check
    check (google_maps_url is null or google_maps_url ~* '^https?://')
);

create table public.cuisine_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid references public.profiles (id),
  constraint cuisine_categories_name_key unique (name)
);

create table public.style_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  constraint style_categories_name_key unique (name)
);

create table public.tags (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  constraint tags_name_key unique (name)
);

create table public.restaurant_cuisines (
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  cuisine_id uuid not null references public.cuisine_categories (id) on delete cascade,
  primary key (restaurant_id, cuisine_id)
);

create table public.restaurant_styles (
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  style_id uuid not null references public.style_categories (id) on delete cascade,
  primary key (restaurant_id, style_id)
);

create table public.restaurant_tags (
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  tag_id uuid not null references public.tags (id) on delete cascade,
  primary key (restaurant_id, tag_id)
);


-- ============================================================================
-- Abschnitt 5 — Indizes
-- ============================================================================

-- FOUND-09 (Pflicht): Rueckwaertsrichtung der Join-Tabellen. Der PK
-- (restaurant_id, x_id) kann eine Suche ueber die ZWEITE Spalte nicht bedienen —
-- "alle Restaurants mit Kueche X" laeuft heute als Seq Scan.
create index restaurant_cuisines_cuisine_id_idx on public.restaurant_cuisines (cuisine_id);
create index restaurant_styles_style_id_idx on public.restaurant_styles (style_id);
create index restaurant_tags_tag_id_idx on public.restaurant_tags (tag_id);

-- Bestand
create index restaurants_tastebook_id_idx on public.restaurants (tastebook_id);
create index restaurants_fts_idx on public.restaurants using gin (fts);

-- Billig, Phase 3 (serverseitiges Filtern/Sortieren) braucht sie ohnehin
create index restaurants_tastebook_active_idx on public.restaurants (tastebook_id)
  where archived_at is null;
create index restaurants_tastebook_rating_idx
  on public.restaurants (tastebook_id, rating_overall desc nulls last);
create index restaurants_city_idx on public.restaurants (city)
  where city is not null;

-- Ausdruecklich NICHT unique: Ketten-Filialen mit gleichem Namen sind legitim.
-- Dient dem Dubletten-Report im Import-Trockenlauf (Phase 4).
create index restaurants_tastebook_name_norm_idx
  on public.restaurants (tastebook_id, lower(btrim(name)));

-- Dubletten-Bremsen, alle partiell.
-- Dasselbe OSM-Objekt zweimal im selben Tastebook ist definitiv eine Dublette;
-- verschiedene Filialen haben verschiedene OSM-IDs. Zeilen ohne osm_id fallen
-- nicht in den Index und blockieren den Import daher nicht.
create unique index restaurants_tastebook_osm_key
  on public.restaurants (tastebook_id, osm_type, osm_id)
  where osm_id is not null;

-- Wenn eine Adresse vorhanden ist, ist Name+Adresse doppelt ein Tippfehler.
-- Bewusst OHNE coalesce auf die Adresse: das machte aus allen adresslosen
-- Zeilen denselben Wert und liesse zwei adresslose Filialen derselben Kette
-- sich gegenseitig blockieren — der 400-Zeilen-Import wuerde platzen.
create unique index restaurants_tastebook_name_address_key
  on public.restaurants (tastebook_id, lower(btrim(name)), lower(btrim(address)))
  where address is not null and btrim(address) <> '';

-- Idempotenz des Imports (Phase 4): ein zweiter Lauf aendert weder Anzahl
-- noch Inhalt.
create unique index restaurants_tastebook_import_ref_key
  on public.restaurants (tastebook_id, import_ref)
  where import_ref is not null;

-- Taxonomie-Normalisierung: verhindert "Italienisch" / "italienisch" /
-- "Italienisch " nebeneinander. Die UNIQUE(name)-Constraints bleiben
-- zusaetzlich bestehen — sie kosten nichts und ON CONFLICT (name) braucht sie.
create unique index cuisine_categories_name_norm_key
  on public.cuisine_categories (lower(btrim(name)));
create unique index style_categories_name_norm_key
  on public.style_categories (lower(btrim(name)));
create unique index tags_name_norm_key
  on public.tags (lower(btrim(name)));


-- ============================================================================
-- Abschnitt 6 — private-Helfer (security definer)
-- ============================================================================
-- Loesen die RLS-Rekursion: keine einzige Policy auf profiles liest profiles.
-- Alle fuenf: stable, security definer, gepinnter search_path, alle Bezeichner
-- im Body vollqualifiziert.
-- language sql ist hier sicher — inline_function() bricht bei gesetztem
-- prosecdef UND bei non-null proconfig ab; beides trifft zu.

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

create or replace function private.is_approved_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and is_approved = true
  );
$$;

create or replace function private.owns_tastebook(p_tastebook_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tastebooks
    where id = p_tastebook_id and owner_id = (select auth.uid())
  );
$$;

-- Textvariante fuer storage.objects: (storage.foldername(name))[1] ist text.
-- Bewusst KEIN ::uuid-Cast — ein Upload nach "foo/bar.jpg" wuerde sonst 22P02
-- (invalid input syntax for uuid) werfen statt sauber 42501 zu liefern.
create or replace function private.owns_tastebook_folder(p_folder text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tastebooks
    where id::text = p_folder and owner_id = (select auth.uid())
  );
$$;

create or replace function private.owns_restaurant(p_restaurant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.restaurants r
    join public.tastebooks t on t.id = r.tastebook_id
    where r.id = p_restaurant_id and t.owner_id = (select auth.uid())
  );
$$;


-- ============================================================================
-- Abschnitt 7 — Grants fuer das Schema private
-- ============================================================================
-- Policy-Ausdruecke laufen mit den Rechten des ABFRAGENDEN Nutzers
-- (PostgreSQL-Doku, CREATE POLICY, Notes). Ein frisch erzeugtes Schema vergibt
-- USAGE an niemanden ausser dem Eigentuemer — ohne den Grant kommt
-- "42501: permission denied for schema private", was wie ein RLS-Bug aussieht.
--
-- EXECUTE wird auf neue Funktionen per Default an PUBLIC vergeben; das
-- explizite REVOKE vor dem gezielten GRANT ist also kein Ritual, sondern noetig.
--
-- anon bekommt bewusst nichts. Das ist nur moeglich, weil die Policy-Matrix in
-- Abschnitt 12 so gebaut ist, dass keine einzige TO-anon-Policy eine
-- private.*-Funktion anfasst. Bei jeder Policy-Aenderung erneut pruefen.
-- service_role braucht nichts (BYPASSRLS).
revoke all on schema private from public;
revoke all on all functions in schema private from public, anon;

grant usage on schema private to authenticated;
grant execute on all functions in schema private to authenticated;


-- ============================================================================
-- Abschnitt 7b — Tabellen-Grants fuer die API-Rollen
-- ============================================================================
-- RLS entscheidet ueber ZEILEN, GRANTs entscheiden darueber, ob eine Rolle die
-- Tabelle ueberhaupt anfassen darf. Ohne DML-Grant ist jede Policy wirkungslos:
-- PostgreSQL lehnt mit "42501: permission denied for table x" ab, BEVOR RLS
-- ueberhaupt ausgewertet wird.
--
-- Diese Grants stehen bewusst EXPLIZIT hier und verlassen sich NICHT auf
-- ALTER DEFAULT PRIVILEGES. Verifiziert gegen die lokale Supabase-Datenbank
-- (postgres 17.6.1.156, CLI 2.111.0): die Default-ACL fuer Objekte, die die
-- Rolle postgres in public anlegt, lautet dort
--   anon=Dxtm  authenticated=Dxtm  service_role=Dxtm
-- also nur TRUNCATE/REFERENCES/TRIGGER/MAINTAIN — KEIN SELECT/INSERT/UPDATE/
-- DELETE. Ein "supabase gibt das schon automatisch" ist also falsch; ohne
-- diesen Abschnitt ist die App nach dem Deploy komplett tot (anonyme Besucher
-- sehen kein einziges Restaurant, Besitzer koennen nichts speichern).
--
-- Bewusst nach Bedarf statt "grant all": jede Zeile spiegelt genau eine Policy
-- aus Abschnitt 12. Was keine Policy hat, bekommt auch kein Grant.
-- supabase/tests/060-hygiene.sql friert diese Matrix ein.

-- Lesen: alles oeffentlich ausser profiles (dort spaltenweise, Abschnitt 8).
grant select on
  public.tastebooks,
  public.restaurants,
  public.cuisine_categories,
  public.style_categories,
  public.tags,
  public.restaurant_cuisines,
  public.restaurant_styles,
  public.restaurant_tags
  to anon, authenticated;

-- profiles: kein Tabellen-SELECT (Abschnitt 8), aber UPDATE fuer
-- profiles_update_self und profiles_admin_all. Kein INSERT (Zeilen entstehen
-- nur ueber handle_new_user), kein DELETE (ON DELETE CASCADE von auth.users).
grant update on public.profiles to authenticated;

-- tastebooks: insert/update fuer den Besitzer, delete nur ueber
-- tastebooks_admin_all (RLS filtert, das Grant allein oeffnet nichts).
grant insert, update, delete on public.tastebooks to authenticated;

-- restaurants: insert/update fuer den Besitzer, delete ueber
-- restaurants_admin_all.
grant insert, update, delete on public.restaurants to authenticated;

-- Taxonomien: nur cuisine_categories hat eine INSERT-Policy
-- (cuisines_insert_approved_owner). style_categories und tags bleiben
-- lesend — sie werden ausschliesslich ueber Migrationen gepflegt.
grant insert on public.cuisine_categories to authenticated;

-- Join-Tabellen: der Formularpfad macht delete-then-insert, kein update.
grant insert, delete on
  public.restaurant_cuisines,
  public.restaurant_styles,
  public.restaurant_tags
  to authenticated;

-- service_role umgeht RLS (BYPASSRLS), braucht aber trotzdem Tabellen-Grants.
-- Die Rolle haengt am Secret Key und wird nie im Browser verwendet.
grant all on all tables in schema public to service_role;


-- ============================================================================
-- Abschnitt 8 — E-Mail-Schutz und Admin-RPC
-- ============================================================================
-- RLS ist zeilen-, nicht spaltenbasiert. Der Schutz laeuft deshalb ueber
-- Spalten-GRANTs, die PostgREST respektiert. Ohne das liefert
-- GET /rest/v1/profiles?select=email jedem anonymen Besucher alle Adressen.

revoke select on public.profiles from anon, authenticated;
grant select (id, display_name, slug, avatar_url, is_approved, role, created_at, updated_at)
  on public.profiles to anon, authenticated;

-- Diese Funktion liegt bewusst in public (sie MUSS ueber PostgREST erreichbar
-- sein), waehrend die Pruefung in private bleibt. Spaltensatz und Reihenfolge
-- bilden das UserProfile-Interface aus src/components/admin-user-list.tsx ab.
create or replace function public.admin_list_profiles()
returns table (
  id uuid,
  email text,
  display_name text,
  slug text,
  is_approved boolean,
  role public.user_role,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
    select p.id, p.email, p.display_name, p.slug, p.is_approved, p.role, p.created_at
    from public.profiles p
    order by p.created_at desc;
end;
$$;

revoke execute on function public.admin_list_profiles() from public, anon;
grant execute on function public.admin_list_profiles() to authenticated;


-- ============================================================================
-- Abschnitt 9 — Trigger-Funktionen und Trigger
-- ============================================================================

create or replace function public.handle_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger set_updated_at_profiles before update on public.profiles
  for each row execute function public.handle_updated_at();
create trigger set_updated_at_tastebooks before update on public.tastebooks
  for each row execute function public.handle_updated_at();
create trigger set_updated_at_restaurants before update on public.restaurants
  for each row execute function public.handle_updated_at();

-- Schuetzt die Rechte-Spalten gegen Selbstbedienung.
--
-- Warum ein Trigger und keine Policy: RLS arbeitet zeilen-, nicht spaltenweise.
-- "profiles_update_self" erlaubt einem Nutzer, seine eigene Zeile zu aendern —
-- ohne diese Sperre koennte er dabei role = 'admin' und is_approved = true
-- mitschicken und sich per einzelnem PATCH selbst zum Admin machen.
--
-- Spalten-GRANTs waeren die Alternative, wuerden aber auch dem Admin-Panel den
-- Schreibzugriff nehmen. Der Trigger unterscheidet stattdessen nach Aufrufer:
-- private.is_admin() ist fuer das Admin-Panel wahr und laesst die Aenderung zu.
create or replace function public.guard_profile_privileges()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role is distinct from old.role
     or new.is_approved is distinct from old.is_approved then
    -- auth.uid() is null bedeutet: kein Endnutzer-Kontext (postgres, Migration,
    -- service_role, Seed). Diese Pfade sind bereits vertrauenswuerdig und
    -- duerfen nicht blockiert werden — sonst scheitert schon das Anlegen des
    -- ersten Admins. Geprueft wird ausschliesslich der angemeldete Nutzer.
    if (select auth.uid()) is not null and not private.is_admin() then
      raise exception 'Nur Admins duerfen role oder is_approved aendern.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create trigger guard_profile_privileges before update on public.profiles
  for each row execute function public.guard_profile_privileges();

-- Legt das Profil zur Registrierung an und loest FOUND-08: doppelte
-- Wunsch-Slugs duerfen die Registrierung nicht scheitern lassen.
--
-- Warum die EXCEPTION-Schleife und nicht "while exists(select …)": beide
-- gleichzeitigen Transaktionen sehen denselben Snapshot und waehlen denselben
-- Kandidaten; der zweite INSERT blockiert bis zum Commit des ersten und wirft
-- dann unique_violation. In plpgsql eroeffnet dagegen JEDER begin…exception-
-- Block eine Subtransaktion (impliziter SAVEPOINT). Ein abgefangener
-- unique_violation rollt nur diese zurueck — der auth.users-INSERT der
-- aeusseren Transaktion bleibt intakt und der naechste Kandidat kann laufen.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_base       text;
  v_candidate  text;
  v_display    text;
  v_email      text;
  v_attempt    int  := 1;
  v_constraint text;
begin
  v_email := coalesce(new.email, new.phone, new.id::text);

  v_display := coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    split_part(v_email, '@', 1)
  );

  v_base := coalesce(
    nullif(public.slugify(new.raw_user_meta_data ->> 'slug'), ''),
    nullif(public.slugify(split_part(v_email, '@', 1)), ''),
    'tastebook'
  );

  -- Reservierte Slugs: statische Next.js-Routen gewinnen gegen /[slug].
  -- Wer sich "admin" oder "login" als Slug nimmt, haette ein unerreichbares
  -- Tastebook. Liste gegen den Routenbaum in src/app/ verifiziert.
  if v_base in ('admin','dashboard','login','signup','api','new','edit',
                'static','public','assets','favicon','robots','sitemap',
                'tastebook','_next') then
    v_base := v_base || '-1';
  end if;

  v_candidate := v_base;

  loop
    begin
      insert into public.profiles (id, email, display_name, slug, role)
      values (new.id, v_email, v_display, v_candidate, 'viewer');
      return new;
    exception when unique_violation then
      get stacked diagnostics v_constraint = constraint_name;
      -- Nur Slug-Kollisionen sind wiederholbar. Alles andere (z. B. der PK,
      -- falls der Trigger doppelt feuert) muss laut durchschlagen.
      if v_constraint is distinct from 'profiles_slug_key' then
        raise;
      end if;

      v_attempt := v_attempt + 1;
      if v_attempt > 25 then
        -- Reissleine: praktisch kollisionsfrei, danach genau ein Versuch.
        v_candidate := left(v_base, 30) || '-'
                    || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
        insert into public.profiles (id, email, display_name, slug, role)
        values (new.id, v_email, v_display, v_candidate, 'viewer');
        return new;
      end if;

      v_candidate := left(v_base, 44) || '-' || v_attempt;
    end;
  end loop;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();


-- ============================================================================
-- Abschnitt 10 — Seed-Daten
-- ============================================================================
-- 40 Kuechen, 6 Stile, 5 Tags — wortgleich aus der alten Migration.
-- Die Zahlen 40/6/5 sind Pruefwerte in scripts/verify-schema.sql.
-- ON CONFLICT macht die Migration re-runnable.

insert into public.cuisine_categories (name) values
  ('Afghanisch'), ('Afrikanisch'), ('Armenisch'), ('Asiatisch'),
  ('Burger & More'), ('Chinesisch'), ('Deutsch'), ('Fisch'),
  ('Französisch'), ('Fusion'), ('Georgisch'), ('Griechisch'),
  ('Indisch'), ('Indonesisch'), ('International'), ('Israelisch'),
  ('Italienisch'), ('Japanisch'), ('Karibisch'), ('Koreanisch'),
  ('Libanesisch'), ('Mediterran'), ('Mexikanisch'), ('Peruanisch'),
  ('Österreichisch'), ('Pakistanisch'), ('Persisch'), ('Portugiesisch'),
  ('Spanisch'), ('Brasilianisch'), ('Schweizerisch'), ('Sri Lankisch'),
  ('Steak'), ('Südafrikanisch'), ('Sushi & Fisch'), ('Syrisch'),
  ('Thailändisch'), ('Tibetanisch'), ('Türkisch'), ('Vietnamesisch')
on conflict (name) do nothing;

insert into public.style_categories (name) values
  ('Restaurant'), ('Fine Dining'), ('Café'), ('Bar'),
  ('Street Food'), ('Imbiss')
on conflict (name) do nothing;

insert into public.tags (name) values
  ('Favorit'), ('Geheimtipp'), ('Date Spot'),
  ('Gruppenfreundlich'), ('Business Lunch')
on conflict (name) do nothing;


-- ============================================================================
-- Abschnitt 11 — RLS scharfschalten
-- ============================================================================
-- Neun Tabellen in public. Bewusst KEINE zehnte Zeile fuer storage.objects:
-- dort ist RLS bereits aktiv und postgres besitzt die Tabelle nicht
-- (supabase_storage_admin tut es) — der Versuch endet mit
-- "42501: must be owner of table objects".

alter table public.profiles enable row level security;
alter table public.tastebooks enable row level security;
alter table public.restaurants enable row level security;
alter table public.cuisine_categories enable row level security;
alter table public.style_categories enable row level security;
alter table public.tags enable row level security;
alter table public.restaurant_cuisines enable row level security;
alter table public.restaurant_styles enable row level security;
alter table public.restaurant_tags enable row level security;


-- ============================================================================
-- Abschnitt 12 — Policies auf public.*
-- ============================================================================

-- --- profiles ---------------------------------------------------------------
-- Keine Policy auf profiles liest profiles. Das ist die Rekursions-Aufloesung.
-- profiles_select_public gibt jede Spalte frei, auf die die Rolle ein
-- Spalten-GRANT hat — email hat keinen (Abschnitt 8).
-- Kein INSERT-Policy: Zeilen entstehen ausschliesslich ueber handle_new_user()
-- (security definer, umgeht RLS). Kein DELETE-Policy: ON DELETE CASCADE
-- von auth.users.

create policy "profiles_select_public" on public.profiles
  for select
  to anon, authenticated
  using (true);

create policy "profiles_update_self" on public.profiles
  for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "profiles_admin_all" on public.profiles
  for all
  to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

-- --- tastebooks -------------------------------------------------------------
-- Die alte INSERT-Policy las profiles direkt — die zweite Tuer zur Rekursion.

create policy "tastebooks_select_public" on public.tastebooks
  for select
  to anon, authenticated
  using (true);

create policy "tastebooks_insert_approved_owner" on public.tastebooks
  for insert
  to authenticated
  with check (
    owner_id = (select auth.uid())
    and (select private.is_approved_owner())
  );

create policy "tastebooks_update_owner" on public.tastebooks
  for update
  to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "tastebooks_admin_all" on public.tastebooks
  for all
  to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

-- --- restaurants (BROW-08) --------------------------------------------------
-- Zwei permissive SELECT-Policies, bewusst keine RESTRICTIVE: die Gesamtformel
-- lautet (P1 OR P2 OR …) AND R1 AND R2 …. Eine restriktive Policy wuerde fuer
-- jede Rolle und jeden Befehl mit-ausgewertet und muesste die Owner-Ausnahme
-- selbst tragen — also private.*-Aufrufe auch fuer anonyme Besucher.
--
-- Wahrheitstabelle:
--   anonym            -> nur nicht-archivierte
--   eingeloggt, fremd -> nur nicht-archivierte
--   Besitzer          -> zusaetzlich seine eigenen archivierten
--   Admin             -> alles (ueber restaurants_admin_all)
--
-- Der Performance-Advisor meldet dafuer erwartungsgemaess
-- "multiple_permissive_policies" auf public.restaurants (SELECT). Das IST die
-- Konstruktion, kein Fehler — nicht wegreparieren.
--
-- Kein Owner-DELETE: v1 archiviert nur. Admins loeschen ueber
-- restaurants_admin_all.

-- Reiner Spaltentest: kein Funktionsaufruf, anon fasst private nie an.
create policy "restaurants_select_active" on public.restaurants
  for select
  to anon, authenticated
  using (archived_at is null);

create policy "restaurants_select_owner_archived" on public.restaurants
  for select
  to authenticated
  using (
    archived_at is not null
    and (select private.owns_tastebook(tastebook_id))
  );

create policy "restaurants_insert_owner" on public.restaurants
  for insert
  to authenticated
  with check ((select private.owns_tastebook(tastebook_id)));

create policy "restaurants_update_owner" on public.restaurants
  for update
  to authenticated
  using ((select private.owns_tastebook(tastebook_id)))
  with check ((select private.owns_tastebook(tastebook_id)));

create policy "restaurants_admin_all" on public.restaurants
  for all
  to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

-- --- Taxonomien -------------------------------------------------------------
-- Bisher durfte JEDER eingeloggte Nutzer, auch ein unfreigegebener viewer, die
-- globale Taxonomie erweitern.

create policy "cuisines_select_public" on public.cuisine_categories
  for select
  to anon, authenticated
  using (true);

create policy "cuisines_insert_approved_owner" on public.cuisine_categories
  for insert
  to authenticated
  with check ((select private.is_approved_owner()));

create policy "styles_select_public" on public.style_categories
  for select
  to anon, authenticated
  using (true);

create policy "tags_select_public" on public.tags
  for select
  to anon, authenticated
  using (true);

-- --- Join-Tabellen ----------------------------------------------------------
-- Bewusst kein "for all": das schloesse SELECT ein und wuerde bei jedem Lesen
-- zusaetzlich owns_restaurant() auswerten. Kein UPDATE — die Tabellen bestehen
-- nur aus ihrem PK, und der Formularpfad macht delete-then-insert.
--
-- Bewusst akzeptiert: der offene SELECT unten gibt auch Join-Zeilen
-- archivierter Restaurants frei. Inhalt sind zwei UUIDs, die Elternzeile bleibt
-- unsichtbar, und ueber PostgREST-Embedding tauchen sie nicht auf. Eine engere
-- Formulierung braeuchte einen Join in der Policy.

create policy "restaurant_cuisines_select_public" on public.restaurant_cuisines
  for select
  to anon, authenticated
  using (true);

create policy "restaurant_cuisines_insert_owner" on public.restaurant_cuisines
  for insert
  to authenticated
  with check ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_cuisines_delete_owner" on public.restaurant_cuisines
  for delete
  to authenticated
  using ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_styles_select_public" on public.restaurant_styles
  for select
  to anon, authenticated
  using (true);

create policy "restaurant_styles_insert_owner" on public.restaurant_styles
  for insert
  to authenticated
  with check ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_styles_delete_owner" on public.restaurant_styles
  for delete
  to authenticated
  using ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_tags_select_public" on public.restaurant_tags
  for select
  to anon, authenticated
  using (true);

create policy "restaurant_tags_insert_owner" on public.restaurant_tags
  for insert
  to authenticated
  with check ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_tags_delete_owner" on public.restaurant_tags
  for delete
  to authenticated
  using ((select private.owns_restaurant(restaurant_id)));


-- ============================================================================
-- Abschnitt 13 — Storage-Bucket und Policies
-- ============================================================================
-- Die Bucket-ID 'restaurant-images' ist load-bearing (hartcodiert in
-- src/components/restaurant-form.tsx). Der Bucket bleibt oeffentlich (LOCKED):
-- Tastebook ist ein oeffentliches Restaurantverzeichnis, die Bilder sollen
-- gesehen werden, und die Auslieferung laeuft ueber die CDN ohne
-- Policy-Auswertung.
-- file_size_limit und allowed_mime_types werden von der Storage-API
-- serverseitig erzwungen — im Gegensatz zum trivial umgehbaren
-- accept="image/*" am <input>.
-- HEIC/HEIF bewusst nicht erlaubt: wuerde gespeichert, aber von den meisten
-- Browsern nicht gerendert. Besser laut scheitern.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'restaurant-images', 'restaurant-images', true,
  5242880,
  array['image/jpeg','image/png','image/webp','image/avif']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Pfadkonvention <tastebook_id>/<restaurant_id>.<ext> — die App laedt bereits
-- so hoch. storage.foldername(name) liefert alle Segmente ausser dem letzten,
-- (…)[1] ist damit die tastebook_id.
--
-- SELECT bewusst breit: (a) der Bucket ist public, Policies sind fuer den
-- Lesepfad dekorativ; (b) die App laedt mit upsert:true hoch, und Supabase
-- verlangt dafuer zusaetzlich SELECT und UPDATE. Eine "gehaertete" enge
-- SELECT-Policy wuerde den Bild-Ersatz still brechen.

create policy "restaurant_images_select" on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'restaurant-images');

create policy "restaurant_images_insert_own_folder" on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

create policy "restaurant_images_update_own_folder" on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  )
  with check (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

-- Fehlte bisher komplett -> verwaiste Dateien fuer immer.
create policy "restaurant_images_delete_own_folder" on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

create policy "restaurant_images_admin_all" on storage.objects
  for all
  to authenticated
  using (bucket_id = 'restaurant-images' and (select private.is_admin()))
  with check (bucket_id = 'restaurant-images' and (select private.is_admin()));
