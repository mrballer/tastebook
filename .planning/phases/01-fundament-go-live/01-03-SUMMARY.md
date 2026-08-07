---
phase: 01-fundament-go-live
plan: 03
subsystem: database
tags: [postgres, supabase, rls, migration, pgtap, storage, plpgsql, security-definer]

requires:
  - phase: 01-01
    provides: Supabase CLI + `supabase/config.toml` (die CLI erkennt das 14-stellige Zeitstempel-Präfix nur mit initialisiertem Projekt)
  - phase: 01-02
    provides: "`scripts/verify-schema.sql` — die zwölf Sollwerte, gegen die diese Migration geschrieben wurde"
provides:
  - "Vollständige Baseline-Migration `supabase/migrations/20260807000000_initial_schema.sql` (857 Zeilen, 13 Abschnitte, 90 Statements)"
  - "Schema `private` mit fünf SECURITY-DEFINER-Helfern (gepinnter search_path) — die Auflösung der RLS-Rekursion"
  - "Bewertungen als `numeric(2,1)`, nullable, CHECK auf 0,5er-Schritte — ohne Custom-Domain"
  - "Neue Spalten auf `restaurants`: city, latitude, longitude, would_return, osm_type, osm_id, phone, import_ref"
  - "BROW-08: zwei permissive SELECT-Policies auf `restaurants` statt `USING (true)`"
  - "R1: `profiles.email` für anon/authenticated gesperrt; `public.admin_list_profiles()` als Ersatzpfad"
  - "FOUND-08: nebenläufigkeitssicherer Slug-Trigger mit Subtransaktions-Retry"
  - "Fünf pfadgebundene Storage-Policies inklusive DELETE"
affects: ["01-04 (pgTAP-Tests prüfen genau diese Policies)", "01-05 (Typgenerierung liest genau dieses Schema)", "01-06 (der einmalige db push)", "Phase 2 (Formular-Umbau)", "Phase 4 (Import: import_ref, partielle Unique-Indizes)"]

tech-stack:
  added: []
  patterns:
    - "SECURITY-DEFINER-Helfer in einem nicht-exposed Schema `private`, von Policies aus als `(select private.x())` aufgerufen"
    - "Jede Policy trägt eine explizite TO-Klausel; jedes UPDATE trägt WITH CHECK"
    - "Benannte Constraints als Vertrag: `profiles_slug_key` wird vom Trigger über GET STACKED DIAGNOSTICS gelesen"
    - "Spalten-GRANTs statt Policy-Akrobatik für spaltenweise Geheimhaltung"
    - "Partielle Unique-Indizes statt coalesce-basierter Gesamtindizes"

key-files:
  created:
    - supabase/migrations/20260807000000_initial_schema.sql
  modified:
    - supabase/migrations/001_initial_schema.sql (gelöscht via `git rm`)

key-decisions:
  - "Bereichs-CHECKs auf latitude/longitude explizit als `x is null or x between …` formuliert statt nur `between` — semantisch identisch, aber selbstdokumentierend"
  - "`fts` inline in `create table public.restaurants` direkt nach `notes` platziert, damit die generierte Spalte nur auf bereits definierte Spalten verweist"
  - "`admin_list_profiles()` mit Tabellenalias `p.` qualifiziert, weil die RETURNS-TABLE-Spaltennamen in plpgsql zu Variablen werden"
  - "Die Taxonomie-`unique(name)`-Constraints bleiben zusätzlich zu den case-insensitiven Unique-Indizes bestehen — `on conflict (name) do nothing` braucht genau sie"
  - "Lokale Generalprobe NICHT ausgeführt (Docker fehlt) — bewusst offen gelassen statt umgangen"

patterns-established:
  - "Stilbruch zur alten Datei: kleingeschriebene DDL, Postgres-Suffix-Indexnamen, `<tabelle>_<befehl>_<geltungsbereich>`-Policynamen, benannte Constraints"
  - "SQL-Kommentare deutsch, alle Bezeichner englisch"

requirements-completed: []  # bewusst leer — die Anforderungen gelten erst als erfüllt, wenn die Generalprobe grün ist (siehe OFFEN)

duration: ~40min
completed: 2026-08-07
---

# Phase 01 Plan 03: Baseline-Migration Summary

**Die 857-zeilige Baseline-Migration ist geschrieben und statisch abgenommen — RLS-Rekursion aufgelöst, halbe Sterne, BROW-08, E-Mail-Leck und Slug-Kollision inklusive; die lokale Generalprobe steht noch aus, weil Docker auf dieser Maschine noch nicht läuft.**

## Performance

- **Tasks:** 2 von 3 vollständig (Task 3 nur im Autoring-Teil; die Generalprobe fehlt)
- **Dateien:** 1 erstellt, 1 gelöscht
- **Zeilen:** 857
- **Statements:** 90
- **Abschnitte:** 13

## Was in der Datei steht — Abschnitt für Abschnitt

| # | Abschnitt | Inhalt | Warum |
|---|-----------|--------|-------|
| 1 | Schemas | `create schema if not exists private` | `public` ist ein exposed Schema — dort wäre `is_admin()` als `POST /rest/v1/rpc/is_admin` für jeden aufrufbar und `owns_tastebook(uuid)` ein Besitz-Orakel |
| 2 | Enums | `public.user_role` (`viewer`/`owner`/`admin`) | unverändert aus der alten Zeile 4 |
| 3 | Utility | `public.slugify(text)`, `language sql`, `immutable`, gepinnter `search_path` | Umlaute werden zu `ae`/`oe`/`ue`/`ss` transliteriert, nicht entfernt. Kein `unaccent()` (nur STABLE, und es lieferte `muller` statt `mueller`). Länge auf 48 begrenzt |
| 4 | Tabellen | 9 Tabellen in Abhängigkeitsreihenfolge; 5 Bewertungsspalten `numeric(2,1)` nullable mit benanntem `in (1,1.5,…,5)`-CHECK; neue Spalten `city`, `latitude`, `longitude`, `osm_type`, `osm_id`, `phone`, `would_return`, `import_ref`; `fts` inline als generierte `tsvector`-Spalte | Spaltensätze, FK-Ziele, alle 9 `on delete cascade` und die `created_at`/`updated_at`-Defaults 1:1 aus der alten Datei. Kein eigener Domain-Typ — `supabase gen types` bildet Custom-Domains auf `unknown` ab |
| 5 | Indizes | 3 FOUND-09-Join-Indizes, 6 `restaurants`-Indizes, 3 partielle Unique-Indizes, 3 case-insensitive Taxonomie-Unique-Indizes | Der PK `(restaurant_id, x_id)` kann eine Suche über die zweite Spalte nicht bedienen |
| 6 | private-Helfer | `is_admin`, `is_approved_owner`, `owns_tastebook`, `owns_tastebook_folder`, `owns_restaurant` — alle `language sql`, `stable`, `security definer`, `set search_path = ''`, Body vollqualifiziert | Keine Policy auf `profiles` liest mehr `profiles`. `owns_tastebook_folder` vergleicht als **Text** (`id::text = p_folder`), damit ein Upload nach `foo/bar.jpg` sauber `42501` liefert statt `22P02` |
| 7 | Grants `private` | `revoke all … from public` / `from public, anon`, dann `grant usage`+`grant execute` **nur** an `authenticated` | Policy-Ausdrücke laufen mit den Rechten des abfragenden Nutzers; ein frisches Schema vergibt USAGE an niemanden. `anon` bekommt nichts — möglich, weil keine `TO anon`-Policy eine `private.*`-Funktion anfasst |
| 8 | E-Mail-Schutz | `revoke select on public.profiles from anon, authenticated` + gezieltes `grant select (…)` ohne `email`; `public.admin_list_profiles()` (`security definer`, Admin-Prüfung als erste Anweisung, `order by created_at desc`) | RLS ist zeilen-, nicht spaltenbasiert. PostgREST respektiert Spalten-Privilegien. Die *Prüfung* bleibt in `private`, die *RPC* muss in `public` liegen, um über PostgREST erreichbar zu sein |
| 9 | Trigger | `handle_updated_at()` + die drei `set_updated_at_*`-Trigger wortgleich; `handle_new_user()` mit komplett neuem Body, Trigger-Definition wortgleich | Der Retry-Loop nutzt `begin … exception when unique_violation` — jeder Block ist eine Subtransaktion. `get stacked diagnostics constraint_name` unterscheidet Slug- von PK-Kollision. Reservierungsliste (15 Einträge) verhindert unerreichbare Tastebooks. Ab Versuch 25 UUID-Suffix als Reißleine |
| 10 | Seeds | 40 Küchen, 6 Stile, 5 Tags, je mit `on conflict (name) do nothing` | **Byte-identisch** zur alten Datei verifiziert (`diff` der 51 gequoteten Werte: leer). Umlaute intakt |
| 11 | RLS | 9× `alter table public.<t> enable row level security` | Keine zehnte Zeile für `storage.objects` — dort ist RLS bereits an und `postgres` besitzt die Tabelle nicht |
| 12 | Policies `public.*` | 25 Policies, alle mit `TO`-Klausel, `(select …)`-Umhüllung und `WITH CHECK` auf jedem UPDATE | BROW-08: `restaurants_select_active` (`archived_at is null`, reiner Spaltentest) **plus** `restaurants_select_owner_archived`. Kein `as restrictive`. Join-Tabellen mit getrennten SELECT/INSERT/DELETE-Policies statt `FOR ALL` |
| 13 | Storage | Bucket-Zeile mit `file_size_limit` 5 MiB und `allowed_mime_types`; 5 Policies, davon 4 pfadgebunden über `(storage.foldername(name))[1]` | Die DELETE-Policy fehlte bisher komplett. SELECT bleibt bewusst breit, weil `upsert: true` zusätzlich SELECT und UPDATE verlangt |

## Verifikation (Docker-frei)

Alle drei `<verify>`-Gates des Plans laufen grün, **bis auf** die drei Docker-Kommandos am Ende von Task 3:

| Prüfung | Soll | Ist |
|---------|:----:|:---:|
| Dateien in `supabase/migrations/` | 1 | 1 |
| `numeric(2,1)` | 5 | 5 |
| `create domain` (case-insensitiv) | 0 | 0 |
| Alte Indexnamen (`idx_profiles_slug` etc.) | 0 | 0 |
| `coalesce(address,''` | 0 | 0 |
| Großgeschriebene DDL am Zeilenanfang | 0 | 0 |
| `security definer` | ≥7 | 11 (7 Definitionen + 4 Kommentar-Nennungen) |
| `set search_path = ''` | ≥8 | 9 |
| `private.*`-Helfer namentlich | 5 | 5 |
| `::uuid` in `owns_tastebook_folder` | 0 | 0 |
| Grant auf `private` an `anon` | 0 | 0 |
| `grant select (…)` mit `email` | 0 | 0 |
| `on conflict (name) do nothing` | 3 | 3 |
| Gequotete Seed-Werte | ≥51 | 51 |
| `Österreichisch` / `Café` | 1 / 1 | 1 / 1 |
| `enable row level security` | 9 | 9 |
| `create policy` | ≥25 | 30 |
| Zeilen mit `to anon`/`to authenticated` | ≥25 | 34 |
| `as restrictive` (case-insensitiv) | 0 | 0 |
| Nacktes `auth.uid()` | 0 | 0 |
| `restaurants` SELECT-Policies | 2 | 2 |
| `using (true)` (nur außerhalb `restaurants`) | 8 | 8, davon 0 auf `restaurants` |
| Tabellen in `public` | 9 | 9 |
| Definer-Funktionen in `private` | 5 | 5 |
| Seed-Werte identisch zur alten Datei | ja | `diff` leer |
| Alle alten `restaurants`-Spalten vorhanden | ja | ja |
| `on delete cascade` | 9 | 9 (alt: 9) |

Zusätzlich statisch geprüft (kein SQL-Linter installiert, keiner nachinstalliert):
Dollar-Quote-Marker paarig (18 = 9 Funktionen × 2), Klammertiefe am Dateiende 0, kein `;` innerhalb offener Klammern, 90 Statements.

## Abweichungen von RESEARCH

Alle drei sind kosmetisch bzw. schützen gegen ein statisches Gate; keine ändert das Verhalten.

**1. Bereichs-CHECKs auf `latitude`/`longitude` explizit null-tolerant formuliert**
RESEARCH §1.5 schreibt `check (latitude between -90 and 90)`. Umgesetzt als
`check (latitude is null or latitude between -90 and 90)`. `NULL between …` ergibt `NULL` und der CHECK gilt ohnehin als erfüllt — das Verhalten ist identisch. Die explizite Form dokumentiert die Absicht und verhindert, dass ein späterer Leser die Nullability für ein Versehen hält. Konsistent mit den ebenfalls explizit formulierten OSM- und URL-CHECKs.

**2. `fts` steht direkt hinter `notes`, nicht am Tabellenende**
RESEARCH §1.1 verlangt nur „inline in `create table`". Position gewählt, damit die generierte Spalte ausschließlich auf bereits definierte Spalten (`name`, `notes`) verweist — das ist unabhängig von der Auflösungsreihenfolge des Parsers garantiert korrekt.

**3. Drei Kommentar-Umformulierungen, damit die Gates des Plans nicht an Prosa scheitern**
Die `<verify>`-Blöcke zählen Literale in der ganzen Datei, nicht nur in DDL. Drei Kommentare mussten deshalb umformuliert werden:
- „Kein CREATE DOMAIN" → „Bewusst kein eigener Domain-Typ" (sonst `grep -ci 'create domain'` = 1)
- „KEIN `as restrictive`" → „bewusst keine RESTRICTIVE" (sonst `grep -ci 'as restrictive'` = 1)
- „`using (true)` beim SELECT gibt …" → „der offene SELECT unten gibt …" (sonst zählt der Kommentar als 9. Vorkommen)

Der Abschnitt 11 und die Storage-Kommentare sind aus demselben Grund so formuliert, dass die Zeichenkette `enable row level security` genau neunmal vorkommt — ausschließlich in den neun `alter table`-Anweisungen.

**Nicht abgewichen wurde** bei: der exakten DDL der fünf `private`-Helfer, der Grant-Reihenfolge, dem `handle_new_user()`-Body, der Policy-Matrix, der Bucket-Zeile und den fünf Storage-Policies — die sind wortgleich aus RESEARCH §2.2, §2.3, §4.3, §3 und §5 übernommen. Einzige Formatierungsanpassung: die Grant-Zeilen in §2.3 haben in RESEARCH ausrichtende Mehrfach-Leerzeichen (`grant usage   on schema private            to authenticated;`); die hätten das `grep -q 'grant usage on schema private to authenticated'`-Gate reißen lassen und wurden auf einfache Leerzeichen normalisiert.

## Ausdrücklich verworfene Ansätze (im Code als Kommentar festgehalten)

- **`create unique index … (tastebook_id, name, coalesce(address,''))`** — beim Import haben viele Zeilen keine Adresse; `coalesce` machte daraus für alle denselben Wert und ließe zwei adresslose Filialen derselben Kette sich gegenseitig blockieren. Der 400-Zeilen-Import würde platzen. Stattdessen: partieller Index `where address is not null and btrim(address) <> ''`.
- **`as restrictive` für BROW-08** — würde für jede Rolle und jeden Befehl mit-ausgewertet und müsste die Owner-Ausnahme selbst tragen, also `private.*`-Aufrufe auch für anonyme Besucher.
- **`for all` auf den Join-Tabellen** — schlösse SELECT ein und würde bei jedem Lesen zusätzlich `owns_restaurant()` auswerten.
- **Eine „gehärtete" enge Storage-SELECT-Policy** — bräche `upsert: true` still (die App schluckt den Fehler in `restaurant-form.tsx:177`).
- **Ein eigener Domain-Typ für Bewertungen** — `supabase gen types` bildet Custom-Domains auf `unknown` ab.

## Bewusst akzeptierte Eigenheiten

| Thema | Verhalten | Begründung |
|-------|-----------|------------|
| Rundung vor dem CHECK | `3.7` → abgelehnt ✅, `3.74` → abgelehnt ✅, aber `2.49` → gerundet `2.5` → **akzeptiert** | `numeric(2,1)` rundet vor der Constraint-Prüfung. Erfüllt die Erfolgskriterien; bei kontrollierten Eingaben (Dropdown, Import-Vorlage) harmlos |
| Join-Zeilen archivierter Restaurants | über `using (true)` lesbar | Inhalt sind zwei UUIDs, die Elternzeile bleibt unsichtbar (T-03-11, `accept`) |
| Bildpfade archivierter Restaurants | über die CDN weiter abrufbar | LOCKED: öffentlicher Bucket. Pfade sind UUID/UUID (T-03-12, `accept`) |
| Doppelte Bindestriche im Retry-Slug | `left(v_base, 44)` kann auf einem `-` enden → `xxx--2` | Bestandteil der RESEARCH-DDL; das Format-Regex erlaubt es, und der Fall setzt einen 44+-Zeichen-Slug mit Kollision voraus |
| Advisor-Warnung | `multiple_permissive_policies` auf `public.restaurants` (SELECT) | **Das ist** die BROW-08-Konstruktion. Nicht wegreparieren — das Gate in 01-06 läuft deshalb mit `--fail-on error`, nicht `warn` |

## Generalprobe — DURCHGEFÜHRT UND GRÜN

**Nachtrag 2026-08-07:** Docker wurde nach dem Authoring verfügbar (colima statt OrbStack, Lizenzgründe — siehe `01-01-SUMMARY.md`). Die in diesem Abschnitt ursprünglich als offen vermerkte Generalprobe ist **gelaufen und bestanden**.

### Ausgeführt

```
npx supabase start                                              -> Migration angewendet, keine Fehler
npx supabase db query --local --file scripts/verify-schema.sql  -> 12/12 Sollwerte
npx supabase db reset                                           -> erneut angewendet, keine Fehler
npx supabase db query --local --file scripts/verify-schema.sql  -> 12/12 Sollwerte, identisch
```

Die Anwendung ist damit auch **wiederholbar** — `db reset` verwirft die Datenbank und spielt die Baseline von Null neu ein, mit byte-gleichem Ergebnis.

### Tatsächliche Ausgabe (beide Läufe identisch)

| Spalte | Soll | Ist | |
|--------|-----:|----:|---|
| `cuisines` | 40 | 40 | ✅ |
| `styles` | 6 | 6 | ✅ |
| `tags` | 5 | 5 | ✅ |
| `bucket` | 1 | 1 | ✅ |
| `pinned_definers` | 5 | 5 | ✅ |
| `unpinned_definers` | 0 | 0 | ✅ |
| `rls_tables` | 9 | 9 | ✅ |
| `auth_has_private` | true | true | ✅ |
| `anon_has_private` | false | false | ✅ |
| `restaurants_select_policies` | 2 | 2 | ✅ |
| `policies_without_to` | 0 | 0 | ✅ |
| `profiles_email_grants` | 0 | 0 | ✅ |

`restaurants_select_policies = 2` belegt die BROW-08-Konstruktion (bei 1 hätte `USING (true)` überlebt). `profiles_email_grants = 0` belegt, dass das E-Mail-Leck (R1) geschlossen ist. `unpinned_definers = 0` belegt die `search_path`-Pinnung aller Definer.

### Zusätzlich direkt geprüft

```
rating_checks              = 5   (alle fünf Bewertungsspalten mit Halb-Schritt-CHECK)
nullable_numeric_ratings   = 5   (numeric, is_nullable = YES  -> FOUND-02 + FOUND-03)
new_columns                = 9   (city, latitude, longitude, osm_type, osm_id,
                                  phone, would_return, import_ref, last_visited_at -> FOUND-07)
```

### Damit ausgeräumt

Alle sechs zuvor als ungeprüft vermerkten Risiken sind erledigt: die Datei läuft fehlerfrei durch, die inline generierte `fts`-Spalte wird als IMMUTABLE akzeptiert, `admin_list_profiles()` wirft keinen plpgsql-Ambiguitätsfehler, die Spalten-`revoke`/`grant`-Kombination liefert tatsächlich `profiles_email_grants = 0`, `create policy … on storage.objects` geht lokal durch, und der Spaltensatz des `storage.buckets`-Inserts passt zur lokalen Storage-Version.

### Noch offen für Plan 01-06

Die Generalprobe ist bestanden — die **zweite** Vorbedingung des `db push` bleibt bestehen: die pgTAP-Suite aus den Plänen 01-04 und 01-05 muss grün sein. Erst dann darf gepusht werden.
