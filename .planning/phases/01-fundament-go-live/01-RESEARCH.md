# Phase 1: Fundament & Go-Live — Research

**Researched:** 2026-08-07
**Domain:** Postgres schema design + RLS hardening + Supabase CLI/deployment + Next.js 16 typed client & env validation
**Confidence:** HIGH for everything verified against the shipped Supabase CLI binary, PostgreSQL docs, and the repo itself. MEDIUM only where explicitly marked.

---

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

**Migration & Schema**
- **LOCKED**: Die bestehende `supabase/migrations/001_initial_schema.sql` wird durch **eine** neue Baseline-Migration ersetzt (Squash), nicht durch eine zusätzliche Fix-Migration ergänzt. Begründung: App nie deployed, null Daten, Fenster schließt beim ersten Push.
- **LOCKED**: Der Dateiname bekommt das von der Supabase-CLI geforderte 14-stellige `YYYYMMDDHHMMSS_`-Präfix. Ohne das überspringt `supabase db push` die Datei stillschweigend und meldet Erfolg.
- **LOCKED**: Bewertungen sind `numeric(2,1)`, nicht verdoppelte Ganzzahlen. Wertebereich 1,0–5,0, nur 0,5er-Schritte (Check-Constraint gegen 3,7).
- **LOCKED**: Alle fünf Bewertungsspalten sind in der Datenbank **nullable**. Der Import aus der PowerPoint hat sicher Lücken; Werte werden niemals erfunden. Die Pflicht zur Vollständigkeit gehört ins Anlege-Formular (Phase 2), nicht in die Datenbank.
- **LOCKED**: Zusätzliche Spalten in dieser Migration: Stadt, Koordinaten (Breite/Länge), Besuchsdatum (existiert bereits als `last_visited_at`), „würde wieder hingehen" (Ja/Nein), OpenStreetMap-Referenz. Begründung: Nach dem Import kostet jede vergessene Spalte ~400 manuelle Nachträge.
- **LOCKED**: Ab dieser Phase gilt: nur noch additive Migrationen. Keine Schema-Änderungen über den Supabase-Dashboard-SQL-Editor (erzeugt Drift zwischen Migrationsdateien und echtem Schema).

**Zugriffsregeln (RLS)**
- **LOCKED**: Admin-Prüfung läuft über eine `SECURITY DEFINER`-Funktion mit gepinntem `search_path`. Die heutigen Admin-Policies fragen `profiles` innerhalb von Policies **auf** `profiles` ab → Postgres-Endlos-Rekursion. Alle drei betroffenen Tabellen (`profiles`, `tastebooks`, `restaurants`) müssen umgestellt werden — nur eine zu fixen lässt die Rekursion über die anderen erreichbar.
- **LOCKED**: `LANGUAGE sql` ist für diese Funktion zulässig. Die verbreitete Behauptung, SQL-Funktionen würden inline expandiert und verlören den Definer-Kontext, wurde gegen den PostgreSQL-Quellcode widerlegt (`inline_function()` bricht bei `prosecdef` ab).
- **LOCKED**: Alle Policies werden performant formuliert: `(select auth.uid())` statt nacktem `auth.uid()`, explizite `TO authenticated`-Klauseln, keine Joins in Policy-Ausdrücken. Belegte Effekte laut Supabase-Benchmarks: 179ms→9ms, 170ms→<0,1ms, 178.000ms→12ms.
- **LOCKED**: Archivierte Restaurants dürfen über einen Direktlink für Fremde nicht mehr sichtbar sein, für den Besitzer weiterhin schon. Wichtig: Eine zweite, strengere Policy **neben** `USING (true)` bewirkt nichts — permissive Policies werden ODER-verknüpft. Die Regel muss direkt richtig formuliert werden.
- **LOCKED**: Bild-Uploads sind pfad-gebunden — ein Nutzer schreibt, ersetzt und löscht nur im Ordner seines eigenen Tastebooks. Heute darf jeder eingeloggte Nutzer jede Datei im gemeinsamen Bucket überschreiben.
- **LOCKED**: Es muss auch eine DELETE-Regel für Bilder geben (fehlt heute komplett → verwaiste Dateien für immer).
- **NOTE**: `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY` schlägt seit Supabases Schema-Restriktionen (April 2025) mit Fehler 42501 fehl — nicht versuchen.

**Registrierung & Eindeutigkeit**
- **LOCKED**: Doppelte Slugs dürfen die Registrierung nicht mehr scheitern lassen. Heute leitet der Trigger den Slug aus dem E-Mail-Präfix ab → Kollision → Unique-Verletzung → Registrierung schlägt fehl. Zwei gleichzeitige Registrierungen mit gleichem Wunsch-Slug müssen beide zu einem funktionierenden Konto führen.
- **LOCKED**: `tastebooks.owner_id` bekommt eine Eindeutigkeitsprüfung. Ohne sie können zwei Tastebooks pro Besitzer entstehen, was die `.single()`-Abfragen an drei Stellen zum Fehler bringt.
- **LOCKED**: Eindeutigkeitsprüfungen auf Slugs sind case-insensitiv.
- **LOCKED**: `handle_new_user()` bekommt einen gepinnten `search_path`.

**Deployment**
- **LOCKED**: Eigenständiges Supabase-Projekt, **nicht** die Vercel-Marketplace-Integration. Grund: volle Kontrolle, getrennte Abrechnung, jederzeit von Vercel lösbar.
- **LOCKED**: Die App muss auf das aktuelle Supabase-Schlüsselformat umgestellt werden. Neue Projekte vergeben seit November 2025 **keine** `anon`-Keys mehr, nur noch `sb_publishable_…`. Drei Dateien lesen heute `NEXT_PUBLIC_SUPABASE_ANON_KEY` mit Non-Null-Assertion: `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, `src/lib/supabase/middleware.ts`. Gegen das frische Projekt würden sie zur Laufzeit werfen.
- **LOCKED**: Fehlende Umgebungsvariablen müssen eine benannte Fehlermeldung erzeugen statt eines undurchsichtigen Laufzeitfehlers (heute: `!`-Assertion).
- **LOCKED**: `.env.example` gehört ins Repo, lokales Setup wird dokumentiert.
- **LOCKED**: Kein `vercel.json` und kein `vercel.ts` anlegen — die App braucht beides nicht (Zero-Config), und Vercel erlaubt ohnehin nur eines von beiden.
- **LOCKED**: Deployment auf eine Vercel-URL. Keine eigene Domain in v1.

**Typisierung**
- **LOCKED**: TypeScript-Typen werden aus dem Schema generiert (`supabase gen types`) und die Supabase-Client-Factories werden generisch typisiert. Heute existiert `src/types/database.ts` von Hand gepflegt, wird aber nie an den Client übergeben → 27 `any`-Stellen in 7 Dateien.
- **LOCKED**: Die Typgenerierung läuft nach **jeder** schema-berührenden Phase erneut, nicht nur hier. Ein npm-Skript dafür einrichten.

**Test**
- **LOCKED**: Ein automatisierter Datenbanktest weist nach, dass (a) die Rekursion tot ist, (b) Admin-Zugriff funktioniert, (c) archivierte Restaurants für Fremde unsichtbar sind, (d) Bild-Pfad-Bindung greift. Das Projekt hat heute keinerlei Tests; dies ist der höchstwertige erste Testinvest, weil die Rekursion der kritische Blocker des Projekts ist.

### Claude's Discretion

- Konkrete Benennung der neuen Spalten und der Helper-Funktion (Schema/Namensraum)
- Struktur und Testframework des Datenbanktests (pgTAP wurde in der Recherche empfohlen)
- Aufteilung in Pläne und Wellen
- Ob die Env-Var-Validierung als eigenes Modul oder inline erfolgt
- Reihenfolge innerhalb der Migration
- Ob `getClaims()` statt `getUser()` im Session-Refresh genutzt wird (Recherche empfahl es zur Vermeidung eines Auth-Server-Roundtrips pro Anfrage — Verfügbarkeit auf `@supabase/ssr ^0.9.0` prüfen)

### Deferred Ideas (OUT OF SCOPE)

- Zentralisierte Auth-Prüfung über einen `server-only` Datenzugriffs-Layer (Recherche empfahl es; gehört zu Phase 2, wo der Schreibpfad ohnehin umgebaut wird)
- Serverseitige Filterung und Blättern — Phase 3
- Cache-Components / `use cache` — bewusst als eigene Entscheidung behandeln, nicht als Nebeneffekt
- Endgültiges Löschen von Restaurants — v2
</user_constraints>

---

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| FOUND-01 | Baseline-Migration mit gültigem Zeitstempel-Präfix, `db push` wendet sie an | §1 Migration-Bauplan · §11 Runbook Schritt 8–10 · **§0 Korrektur** zur Skip-Behauptung |
| FOUND-02 | Bewertungen `numeric(2,1)`, 1,0–5,0 in 0,5er-Schritten | §1.4 Spalten & CHECK-Formulierung (inkl. `numeric(2,1)`-Rundungsfalle) |
| FOUND-03 | Bewertungsspalten nullable | §1.4 · §7.3 Typ-Fallout (`number \| null` bricht 4 Rechenstellen) |
| FOUND-04 | `SECURITY DEFINER` + gepinnter `search_path`, keine Rekursion, alle drei Tabellen | §2 Helper-Funktionen (exakte DDL + Grants) · §3 Policy-Matrix |
| FOUND-05 | Performante Policies (`(select auth.uid())`, `TO`-Klauseln, keine Joins) | §3 Policy-Matrix (vollständige DDL) |
| FOUND-06 | Pfadgebundene Bild-Uploads inkl. DELETE | §5 Storage-Policies (inkl. Upsert-Fallstrick) |
| FOUND-07 | Stadt, Koordinaten, Besuchsdatum, „würde wieder hin", OSM-Referenz | §1.5 Neue Spalten mit Typbegründung |
| FOUND-08 | Slug- und Tastebook-Eindeutigkeit; Registrierung scheitert nicht mehr | §4 Slug-Kollision (nebenläufigkeitssicherer Trigger) |
| FOUND-09 | Indizes auf Join-Tabellen für Küche/Stil/Tag | §1.7 Index-Liste |
| FOUND-10 | Automatisierter Datenbanktest | §6 pgTAP-Setup + konkrete Testliste · §12 Validation Architecture |
| DEPL-01 | Neues Supabase-Projekt, Migration angewendet | §11 Runbook Schritt 1–10 |
| DEPL-02 | Publishable-Key-Format | §8 Client-Wiring · §0 Blocker B |
| DEPL-03 | Deployed auf neuem Vercel-Projekt | §11 Runbook Schritt 14–18 |
| DEPL-04 | Lokales Setup dokumentiert, `.env.example` im Repo | §9 Env-Validierung · §11 Runbook |
| DEPL-05 | Generierte Typen, keine `any`-Zugriffe | §7 Typed Client Wiring (alle 7 Dateien, 27 Stellen) |
| BROW-08 | Archivierte Restaurants nicht per Direktlink öffentlich | §3.3 Exakte Policy-Formulierung (zwei permissive Policies, kein RESTRICTIVE) |
</phase_requirements>

---

## Summary

Diese Phase ist zu 80 % SQL und zu 20 % Konfiguration. Der Kern ist **eine** Datei — die neue Baseline-Migration — plus fünf kleine Codeänderungen (Client-Typisierung, Schlüsselname, Env-Validierung, Null-sichere Durchschnitte, Signup-Slug-Vorprüfung) und ein Deployment-Runbook, das an drei Stellen den User braucht.

Die Recherche hat drei Dinge ergeben, die den Plan direkt verändern:

1. **Zwei Behauptungen der Vorrecherche sind für die aktuelle CLI faktisch falsch bzw. unvollständig** (§0). Der `db push`-Silent-Skip existiert in CLI 2.111.0 **nicht** — das Regex ist `^([0-9]+)_(.*)\.sql$`, `001_initial_schema.sql` matcht und würde angewendet. Die Umbenennung bleibt richtig (LOCKED, und aus anderen Gründen sinnvoll), aber der Verifikationsschritt muss anders formuliert werden. Und `supabase test db` startet **immer** einen Docker-Container (`supabase/pg_prove:3.36`) — auch mit `--linked`. Docker ist auf dieser Maschine **nicht installiert**. FOUND-10 hat damit eine echte Umgebungsabhängigkeit, die vor der Planung entschieden werden muss.
2. **Die entscheidende MEDIUM-Confidence-Frage der Vorrecherche ist jetzt HIGH beantwortet** (§2): PostgreSQL-Doku sagt wörtlich, dass Policy-Ausdrücke mit den Rechten des *abfragenden* Nutzers laufen — `GRANT USAGE ON SCHEMA private` ist also zwingend. Gleichzeitig lassen sich die Policies so formulieren, dass `anon` das `private`-Schema **nie** anfasst; damit bleibt der Grant auf `authenticated` beschränkt.
3. **Zwei stille Go-Live-Blocker, die in keinem bisherigen Dokument stehen** (§10): Supabases eingebauter Mailversand liefert nur an Team-Mitglieder und maximal 2 Mails/Stunde — mit aktivierter E-Mail-Bestätigung bekommt der Kollege seine Bestätigungsmail **nie**. Und `profiles` ist mit `USING (true)` öffentlich lesbar, inklusive Spalte `email` — ein DSGVO-relevanter Klartext-Dump aller Nutzer-E-Mails über `/rest/v1/profiles?select=email`.

**Primary recommendation:** Eine Baseline-Migration in 12 klar abgegrenzten Abschnitten (§1), fünf `SECURITY DEFINER`-Helper im `private`-Schema mit `GRANT ... TO authenticated` (§2), zwei permissive SELECT-Policies auf `restaurants` statt einer `RESTRICTIVE` (§3.3), ein Slug-Trigger mit `EXCEPTION WHEN unique_violation`-Subtransaktions-Retry (§4), pfadgebundene Storage-Policies **plus** einer breiten SELECT-Policy, weil `upsert` sonst bricht (§5), und pgTAP-Tests, deren Ausführungspfad (Docker vs. `supabase db query --file`) eine Nutzerentscheidung ist (§6).

---

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Rollen-/Besitzprüfung (Admin, Owner) | Database (RLS + `private.*`) | — | RLS ist laut `codebase/ARCHITECTURE.md` die einzige echte Autorisierungsgrenze; alle Schreibvorgänge kommen heute direkt aus dem Browser |
| Archiv-Sichtbarkeit (BROW-08) | Database (RLS SELECT-Policy) | App (Detailseite, UX) | Ein `notFound()` in der Page ist umgehbar (Direktabfrage der REST-API); nur die Policy schließt es wirklich |
| Bild-Pfadbindung (FOUND-06) | Database (`storage.objects` RLS) | Browser (Upload-Pfad-Konvention) | Der Client legt den Pfad fest, die Policy erzwingt ihn. Pfadkonvention existiert bereits korrekt |
| Slug-Eindeutigkeit (FOUND-08) | Database (Trigger + UNIQUE) | App (UX-Vorschlag im Formular) | Nur der Trigger sieht die gleiche Transaktion wie der `auth.users`-INSERT; App-Vorprüfung ist prinzipiell TOCTOU |
| Bewertungs-Wertebereich (FOUND-02) | Database (CHECK) | App (Eingabewidget, Phase 2) | DB ist der Backstop gegen 3,7 aus Import und API |
| Typsicherheit (DEPL-05) | Build (tsc) | Database (Schema als Quelle) | Generierte Typen; kein Laufzeitanteil |
| Env-Var-Validierung (DEPL-04) | Build (`next.config.ts`) | Client + Server (`src/lib/env.ts`) | `NEXT_PUBLIC_*` wird zur Buildzeit eingebettet — Laufzeitprüfung allein greift zu spät |
| Session-Refresh | Frontend Server (`src/proxy.ts`) | — | Muss bleiben; ohne ihn zufällige Logouts unter SSR |
| Deployment-Konfiguration | CDN/Platform (Vercel) | — | Zero-Config; keine `vercel.json`/`vercel.ts` |

---

## §0 Korrekturen an vorheriger Recherche (vor der Planung lesen)

> Diese Phase steht und fällt mit ein paar sehr konkreten Tatsachenbehauptungen. Drei davon habe ich gegen die **ausgelieferte CLI-Binary** und Primärquellen geprüft. Zwei stimmen nicht.

### K-1 — `db push` überspringt `001_initial_schema.sql` **nicht** (CLI 2.111.0)

`PITFALLS.md` Pitfall 4, `ROADMAP.md` Notes und die LOCKED-Begründung in `CONTEXT.md` behaupten, die Supabase-CLI verlange 14 Ziffern und überspringe die Datei sonst stillschweigend.

Das Regex in der ausgelieferten Binary lautet:

```
vzR=/^([0-9]+)_(.*)\.sql$/
```

`[VERIFIED: strings node_modules/@supabase/cli-darwin-arm64/bin/supabase, CLI 2.111.0]` — dasselbe Muster steht auch im Go-Quellcode (`apps/cli-go/pkg/migration/file.go`). Die Meldung

```
Skipping migration <name>... (file name must match pattern "<timestamp>_name.sql")
```

wird nur ausgegeben, wenn dieses Muster **nicht** matcht. `001_initial_schema.sql` matcht (`001` ist `[0-9]+`) und würde mit Version-String `"001"` in `supabase_migrations.schema_migrations` eingetragen und angewendet.

**Konsequenz für den Plan:**
- Die Umbenennung bleibt **verpflichtend** (LOCKED) und ist auch sachlich richtig — aber aus anderen Gründen: `schema_migrations.version` ist `text`, `FindPendingMigrations` vergleicht lokale und entfernte Listen **positionell nach Sortierung**; ein Mischbestand aus `001_` und `2026…_` ist eine Zeitbombe, `supabase migration new` erzeugt immer Zeitstempel, und `db pull`/`migration repair` sprechen ausschließlich Zeitstempel.
- Der Verifikationsschritt darf sich **nicht** darauf verlassen, einen Skip abzufangen. Er muss positiv prüfen (§11 Schritt 10): `supabase migration list --linked` zeigt den Zeitstempel in **beiden** Spalten *und* ein Daten-Smoke-Check liefert 40 Küchen.
- Empfohlener Dateiname: `supabase/migrations/20260807000000_initial_schema.sql` (Vergangenheit, eindeutig, sortiert vor allem Künftigen).

### K-2 — `supabase test db` braucht Docker, auch mit `--linked`

`STACK.md` empfiehlt `supabase test db` für FOUND-10. Die Implementierung startet in **allen** Modi einen Container:

- Go-Pfad: `utils.DockerRunOnceWithConfig(...)` mit `cmd = ["pg_prove", "--ext", ".pg", "--ext", ".sql", "-r", ...]` `[VERIFIED: apps/cli-go/internal/db/test/test.go]`
- Ausgelieferter TS-Pfad: `PvR="supabase/pg_prove:3.36"` und der Porting-Status sagt wörtlich *„runs `supabase/pg_prove:3.36` via `docker run`"* `[VERIFIED: CLI-Binary + apps/cli/docs/go-cli-porting-status.md]`
- Mit `--linked` wird lediglich `NetworkMode: host` gesetzt, damit der Container die Remote-DB erreicht.

**Auf dieser Maschine ist Docker nicht installiert** — kein `docker` im PATH, kein Docker Desktop / OrbStack / Colima in `/Applications`, kein `podman`. `supabase db advisors` (ohne Flags) scheitert bereits mit `"Make sure Docker is running, then run: supabase start"`. `[VERIFIED: lokale Prüfung, 2026-08-07]`

Nützlich, weil es das ohnehin erledigt: Die CLI führt vor dem Testlauf selbst `create extension if not exists pgtap with schema extensions` aus und droppt sie danach wieder, falls sie vorher nicht existierte. pgTAP muss also **nicht** in die Migration.

→ Lösungsoptionen und Empfehlung in §6.

### K-3 — Die `private`-Schema-Grant-Frage ist entschieden (war MEDIUM, ist jetzt HIGH)

`ARCHITECTURE.md` markierte als MEDIUM: *„grant usage/execute on `private` needed for policy evaluation … nicht wörtlich in Supabase-Docs — lokal testen."*

PostgreSQL-Doku, `CREATE POLICY`, Abschnitt Notes, wörtlich:

> „Since policy expressions are added to the user's query directly, they will be run with the rights of the user running the overall query. Therefore, users who are using a given policy must be able to access any tables or functions referenced in the expression or they will simply receive a permission denied error when attempting to query the table that has row-level security enabled."

`[CITED: postgresql.org/docs/current/sql-createpolicy.html]`

Ein frisch erzeugtes Schema vergibt `USAGE` an niemanden außer den Eigentümer. **`GRANT USAGE ON SCHEMA private TO authenticated` ist also zwingend**, sonst kommt `42501: permission denied for schema private` — und das sieht aus wie ein RLS-Bug.

Die gleiche Doku-Stelle liefert außerdem die Formel für §3.3:

> „(PERMISSIVE_1 OR PERMISSIVE_2 OR …) AND RESTRICTIVE_1 AND RESTRICTIVE_2 AND …"

---

## §1 Der Migration-Bauplan (Abschnitt für Abschnitt)

Datei: `supabase/migrations/20260807000000_initial_schema.sql`
Ersetzt: `supabase/migrations/001_initial_schema.sql` (277 Zeilen) — die alte Datei wird **gelöscht**, nicht auskommentiert.

### 1.1 Was unverändert übernommen wird

| Element | Zeilen alt | Anmerkung |
|---------|-----------|-----------|
| `CREATE TYPE public.user_role AS ENUM ('viewer','owner','admin')` | 4 | unverändert |
| 40 Küchen-Seeds | 141–151 | wortgleich, aber `ON CONFLICT (name) DO NOTHING` ergänzen (Re-Run-Sicherheit) |
| 6 Stil-Seeds | 154–156 | dito |
| 5 Tag-Seeds | 159–161 | dito |
| Generierte `fts`-Spalte (German FTS) | 98–102 | wortgleich, aber **inline in `CREATE TABLE`** statt als nachgelagertes `ALTER TABLE`. Ausdruck ist IMMUTABLE (expliziter `'german'`-Literal), Rating-Typwechsel berührt sie nicht |
| GIN-Index auf `fts` | 103 | unverändert |
| `handle_updated_at()` + 3 Trigger | 106–119 | Body unverändert; `SET search_path = ''` ergänzen (Advisor-Lint) |
| `handle_new_user()` + `on_auth_user_created` | 122–138 | **Body komplett neu** (§4), Trigger-Definition identisch |
| Alle FK-Beziehungen und `ON DELETE CASCADE` | durchgehend | unverändert |

### 1.2 Was ersatzlos verschwindet

| Element | Grund |
|---------|-------|
| 3 Admin-`FOR ALL`-Policies mit `EXISTS (SELECT … FROM public.profiles …)` (210–221) | Rekursionsursache → ersetzt durch `(select private.is_admin())` |
| `idx_profiles_slug` (94) | wird von der UNIQUE-Constraint auf `slug` gestellt |
| `idx_tastebooks_owner` (95) | wird von der neuen UNIQUE-Constraint auf `owner_id` gestellt |
| `"Restaurants are publicly readable" USING (true)` (192–193) | ersetzt (BROW-08) |
| `"Users can update own restaurant images" … auth.uid() IS NOT NULL` (275–276) | ersetzt durch Pfadbindung |
| Alle nackten `auth.uid()` | ersetzt durch `(select auth.uid())` bzw. Helper |

### 1.3 Empfohlene Abschnittsreihenfolge

Reihenfolge ist Claude's Discretion. Diese Reihenfolge hat keine Vorwärtsreferenzen:

```
 1. Extensions & Schemas          -- create schema private
 2. Enums                          -- user_role
 3. Utility-Funktionen             -- public.slugify()
 4. Tabellen                       -- profiles, tastebooks, restaurants, taxonomien, join tables
 5. Constraints & Indizes
 6. SECURITY DEFINER Helper        -- private.* (braucht die Tabellen aus 4)
 7. Grants für private
 8. Trigger-Funktionen + Trigger   -- handle_updated_at, handle_new_user
 9. Seed-Daten                     -- 40/6/5 mit ON CONFLICT DO NOTHING
10. RLS aktivieren                 -- ALTER TABLE public.* ENABLE ROW LEVEL SECURITY
11. Policies public.*
12. Storage-Bucket + Policies storage.objects
```

⚠️ **In Abschnitt 10 niemals `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY`** — dort ist RLS bereits an und `postgres` ist nicht Eigentümer → `42501: must be owner of table objects`.

### 1.4 Bewertungsspalten (FOUND-02, FOUND-03)

```sql
  rating_overall  numeric(2,1)
    constraint restaurants_rating_overall_check
    check (rating_overall  in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_cuisine  numeric(2,1)
    constraint restaurants_rating_cuisine_check
    check (rating_cuisine  in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_service  numeric(2,1)
    constraint restaurants_rating_service_check
    check (rating_service  in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_ambiance numeric(2,1)
    constraint restaurants_rating_ambiance_check
    check (rating_ambiance in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
  rating_price    numeric(2,1)
    constraint restaurants_rating_price_check
    check (rating_price    in (1,1.5,2,2.5,3,3.5,4,4.5,5)),
```

Warum die `IN`-Liste statt `(x*2) = trunc(x*2)`: selbstdokumentierend, liest sich wie die Anforderung, und `NULL IN (…)` ergibt `NULL` → CHECK gilt als erfüllt, was für nullable Spalten genau richtig ist.

**Keine `CREATE DOMAIN`.** `ARCHITECTURE.md` schlug `create domain public.star_rating as numeric(2,1)` vor. Das würde DEPL-05 kaputtmachen: `supabase gen types` bildet Custom-Domains als **`unknown`** ab (dokumentiertes Verhalten, `postgres-meta` Issue #833/#581) `[CITED: github.com/supabase/postgres-meta/issues/833]`. Aus `rating_overall: number` würde `rating_overall: unknown`, und jeder Rechen-/Anzeigepfad bräuchte wieder Casts. Fünf inline-CHECKs kosten fünf Zeilen mehr und liefern `number`.

**Bekannte, akzeptierte Rundungs-Eigenheit:** `numeric(2,1)` rundet vor der CHECK-Prüfung. `3.7` → gespeichert `3.7` → abgelehnt ✓. `3.74` → `3.7` → abgelehnt ✓. Aber `2.49` → gerundet `2.5` → **akzeptiert**. Das erfüllt die Erfolgskriterien („3,7 wird abgelehnt, 3,5 angenommen") und ist bei kontrollierten Eingaben (Dropdown, Import-Vorlage) harmlos. Wer echte Strenge will, nimmt unbeschränktes `numeric` + CHECK — widerspricht aber der LOCKED-Entscheidung. Als bekanntes Verhalten dokumentieren.

**PostgREST/TypeScript:** `numeric` → JSON-Number → TS `number` `[VERIFIED: postgres-meta src/server/templates/typescript.ts, Vorrecherche STACK.md]`.

### 1.5 Neue Spalten (FOUND-07)

| Spalte | Typ | Null | Begründung |
|--------|-----|------|-----------|
| `city` | `text` | ja | Import-Lücken; BROW-06 (Stadtfilter, Phase 3) liest sie |
| `latitude` | `numeric(9,6)` | ja | ±90; `numeric(9,6)` = 3 Vorkomma- + 6 Nachkommastellen → ±180,123456 passt. 6 Nachkommastellen ≈ 0,11 m. Exakt, kein Float-Rauschen, mappt auf TS `number`. CHECK `between -90 and 90` |
| `longitude` | `numeric(9,6)` | ja | dito, CHECK `between -180 and 180` |
| `last_visited_at` | `date` | ja | **existiert bereits** (Zeile 40) — unverändert übernehmen, nicht neu anlegen |
| `would_return` | `boolean` | ja | Dreiwertig: ja / nein / unbekannt. NOT NULL würde beim Import erfundene Werte erzwingen — genau das, was Pitfall 9 verbietet |
| `osm_type` | `text` | ja | Nominatim liefert `node` / `way` / `relation`. CHECK auf diese drei Werte |
| `osm_id` | `bigint` | ja | Der stabile OSM-Objektschlüssel. **Nicht** Nominatims `place_id` — der ist instanz- und reimportabhängig und taugt nicht als Schlüssel |

Warum zwei OSM-Spalten statt eines Textfelds `"node/240109189"`: Die kanonische URL für die ADDR-03-Quellenangabe ist `https://www.openstreetmap.org/{osm_type}/{osm_id}` — ohne Parsen zusammensetzbar. Und ein zusammengesetzter Index über `(tastebook_id, osm_type, osm_id)` ist die beste verfügbare Dubletten-Bremse (§10.2).

Konsistenz-Constraint, damit nie halb befüllt:

```sql
  constraint restaurants_osm_ref_complete
    check ((osm_type is null) = (osm_id is null)),
  constraint restaurants_osm_type_valid
    check (osm_type is null or osm_type in ('node','way','relation')),
```

**`google_maps_url` bleibt wie es ist.** Google Places ist zwar out of scope, aber die Spalte wird an vier Stellen gelesen/geschrieben; Umbenennen ist Churn in der riskantesten Phase ohne Nutzergewinn. Phase 2 schreibt `restaurant-form.tsx` ohnehin um — dort kostet die Umbenennung nichts.

### 1.6 Constraints

```sql
-- profiles: Slug-Eindeutigkeit, case-insensitiv durch Normalisierung
  slug text not null
    constraint profiles_slug_lowercase check (slug = lower(slug))
    constraint profiles_slug_format    check (slug ~ '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$'),
  ...
  constraint profiles_slug_key unique (slug),

-- tastebooks: genau ein Tastebook pro Besitzer
  constraint tastebooks_owner_id_key unique (owner_id),
```

Warum `UNIQUE (slug)` + `CHECK (slug = lower(slug))` statt eines funktionalen Index auf `lower(slug)`:
- Beides ergibt case-insensitive Eindeutigkeit. Die CHECK-Variante garantiert zusätzlich, dass **gespeicherte** Slugs immer lowercase sind — die App kann also mit `.eq("slug", …)` arbeiten, ohne `lower()` in der Query (das den Index sonst umgeht).
- Und, entscheidend für §4: Eine benannte **Constraint** liefert in plpgsql einen verlässlichen `CONSTRAINT_NAME` in `GET STACKED DIAGNOSTICS`, sodass der Retry-Loop eine Slug-Kollision sicher von einer PK-Kollision unterscheiden kann.

**Folgeänderung in der App:** `src/app/[slug]/page.tsx` muss den URL-Parameter vor der Abfrage lowercasen, sonst 404 bei `/Anna`. Eine Zeile.

Optional (§10.2): partieller Unique-Index auf die OSM-Referenz.

### 1.7 Indizes (FOUND-09 + billige Phase-3-Vorbereitung)

```sql
-- FOUND-09 (Pflicht): Rückwärtsrichtung der Join-Tabellen.
-- Der PK (restaurant_id, x_id) kann eine Suche über die ZWEITE Spalte nicht bedienen.
create index restaurant_cuisines_cuisine_id_idx on public.restaurant_cuisines (cuisine_id);
create index restaurant_styles_style_id_idx     on public.restaurant_styles   (style_id);
create index restaurant_tags_tag_id_idx         on public.restaurant_tags     (tag_id);

-- Bestand, unverändert
create index restaurants_tastebook_id_idx on public.restaurants (tastebook_id);
create index restaurants_fts_idx          on public.restaurants using gin (fts);

-- Billig, Phase 3 braucht sie ohnehin
create index restaurants_tastebook_active_idx on public.restaurants (tastebook_id)
  where archived_at is null;
create index restaurants_tastebook_rating_idx on public.restaurants (tastebook_id, rating_overall desc nulls last);
create index restaurants_city_idx             on public.restaurants (city) where city is not null;

-- Phase 4 (Dubletten-Report im Trockenlauf) — kein UNIQUE, siehe §10.2
create index restaurants_tastebook_name_norm_idx
  on public.restaurants (tastebook_id, lower(btrim(name)));
```

`idx_restaurants_archived` (alt, Zeile 93) entfällt: der partielle Index oben ist für jede reale Abfrage besser.

---

## §2 Die Helper-Funktionen — exakte Form (FOUND-04)

### 2.1 Schema: `private`, nicht `public`

Supabase-Doku, wörtlich: *„Security-definer functions should never be created in a schema in the 'Exposed schemas' inside your API settings."* `[CITED: supabase.com/docs/guides/database/postgres/row-level-security]` — `public` **ist** exposed. Läge `is_admin()` in `public`, wäre sie als `POST /rest/v1/rpc/is_admin` für jeden aufrufbar; `owns_tastebook(uuid)` wäre ein Besitz-Orakel.

Supabase bestätigt außerdem, dass PostgREST von der Funktion nichts wissen muss: *„You do not need to add your 'security definer' Functions to either of these if you are using them in your Policies … as long as you explicitly use the schema inside RLS."* `[CITED: supabase.com/docs/guides/troubleshooting/do-i-need-to-expose-security-definer-functions-…]`

Nebeneffekt, der DEPL-05 hilft: `supabase gen types --schema public` erzeugt für `private.*` nichts — kein Rauschen im `Database`-Typ.

### 2.2 Exakte DDL

```sql
create schema if not exists private;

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

-- Textvariante für storage.objects: (storage.foldername(name))[1] ist text.
-- Bewusst KEIN ::uuid-Cast — ein Upload nach "foo/bar.jpg" würde sonst
-- 22P02 (invalid input syntax for uuid) werfen statt sauber 403 zu liefern.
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
```

### 2.3 Grants — der Teil, an dem es scheitert

```sql
revoke all on schema private from public;
revoke all on all functions in schema private from public, anon;

grant usage   on schema private            to authenticated;
grant execute on all functions in schema private to authenticated;
```

**Warum genau so:**

1. `GRANT USAGE ON SCHEMA private TO authenticated` ist **zwingend** — Policy-Ausdrücke laufen mit den Rechten des abfragenden Nutzers (§0 K-3). Ohne den Grant: `42501: permission denied for schema private`, was wie ein RLS-Bug aussieht.
2. `EXECUTE` wird auf neu erzeugte Funktionen per Default an `PUBLIC` vergeben — das explizite `REVOKE … FROM public, anon` vor dem gezielten `GRANT` ist also kein Ritual, sondern nötig.
3. **`anon` bekommt bewusst nichts.** Das ist nur möglich, weil die Policy-Matrix in §3 so gebaut ist, dass keine einzige `TO anon`-Policy eine `private.*`-Funktion anfasst. Prüfe das bei jeder Policy-Änderung erneut — und der pgTAP-Test T3 fängt einen Rückfall (§6.4).
4. `service_role` braucht nichts: es hat `BYPASSRLS`, Policies werden für diese Rolle nie ausgewertet.
5. `LANGUAGE sql` ist sicher. `inline_function()` in `src/backend/optimizer/util/clauses.c` bricht bei gesetztem `prosecdef` **und** bei non-null `proconfig` ab — beides trifft hier zu. `[VERIFIED: PostgreSQL-Quellcode, Vorrecherche PITFALLS.md/STACK.md]`
6. `SET search_path = ''` ist bei allen fünf Funktionen Pflicht und kostet hier nichts (Inlining ist durch `SECURITY DEFINER` ohnehin ausgeschlossen). Alle Bezeichner im Body sind vollqualifiziert.

### 2.4 Zusätzlich `SET search_path` auf die Nicht-Definer-Funktionen

`handle_updated_at()`, `handle_new_user()` und die neue `public.slugify()` bekommen ebenfalls `set search_path = ''`. Grund: der Supabase-Advisor-Lint `function_search_path_mutable` prüft *alle* Funktionen im `public`-Schema, nicht nur `SECURITY DEFINER`. Ohne das rauscht `supabase db advisors` (§11 Schritt 10) und der Gate wird unbrauchbar.

---

## §3 Policy-Matrix (FOUND-04, FOUND-05, BROW-08)

Grundregeln, überall angewandt: explizite `TO`-Klausel · `(select auth.uid())` bzw. `(select private.x())` statt nacktem Aufruf · **keine** Joins im Policy-Ausdruck · `WITH CHECK` auf jedem UPDATE (fehlt heute überall — ohne das kann ein Besitzer `owner_id`/`tastebook_id` auf einen fremden Wert umbiegen).

### 3.1 `profiles`

```sql
alter table public.profiles enable row level security;

create policy "profiles_select_public" on public.profiles
  for select to anon, authenticated
  using (true);

create policy "profiles_update_self" on public.profiles
  for update to authenticated
  using  ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "profiles_admin_all" on public.profiles
  for all to authenticated
  using      ((select private.is_admin()))
  with check ((select private.is_admin()));
```

Das ist die Rekursions-Auflösung: keine einzige Policy auf `profiles` liest `profiles`.

> ⚠️ `profiles_select_public` gibt **jede Spalte** frei, inklusive `email` — siehe §10.1. Der Fix ist eine Spalten-GRANT-Frage, keine Policy-Frage.

Kein INSERT-Policy: Zeilen entstehen ausschließlich über `handle_new_user()` (SECURITY DEFINER, umgeht RLS). Kein DELETE-Policy: `ON DELETE CASCADE` von `auth.users`.

### 3.2 `tastebooks`

```sql
alter table public.tastebooks enable row level security;

create policy "tastebooks_select_public" on public.tastebooks
  for select to anon, authenticated
  using (true);

create policy "tastebooks_insert_approved_owner" on public.tastebooks
  for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and (select private.is_approved_owner())
  );

create policy "tastebooks_update_owner" on public.tastebooks
  for update to authenticated
  using  (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "tastebooks_admin_all" on public.tastebooks
  for all to authenticated
  using      ((select private.is_admin()))
  with check ((select private.is_admin()));
```

Die alte INSERT-Policy las `profiles` direkt (Zeile 186) — genau die zweite Tür zur Rekursion. Ersetzt durch `private.is_approved_owner()`.

### 3.3 `restaurants` — die BROW-08-Formulierung

**Die Frage:** `RESTRICTIVE` oder permissive Policy umschreiben?

**Antwort: umschreiben, kein `RESTRICTIVE`.** Zwei permissive SELECT-Policies mit disjunkten `TO`-Rollen. Grund: Die Gesamtformel lautet `(P1 OR P2 OR …) AND R1 AND R2 …` `[CITED: postgresql.org/docs/current/sql-createpolicy.html]`. Eine `RESTRICTIVE`-Policy würde für **jede** Rolle und **jeden** Befehl mit-ausgewertet und müsste die Owner-/Admin-Ausnahme selbst mittragen — also genau die teuren `private.*`-Aufrufe auch für anonyme Besucher, was FOUND-05 zuwiderläuft. Und restriktive Policies sind, wie `PITFALLS.md` zu Recht anmerkt, leicht zu vergessen und schwer zu debuggen.

```sql
alter table public.restaurants enable row level security;

-- (1) Jeder sieht nicht-archivierte Restaurants.
--     Reiner Spaltentest: kein Funktionsaufruf, kein private-Zugriff für anon.
create policy "restaurants_select_active" on public.restaurants
  for select to anon, authenticated
  using (archived_at is null);

-- (2) Eingeloggte Besitzer sehen zusätzlich ihre eigenen archivierten.
--     Admins deckt restaurants_admin_all (FOR ALL schließt SELECT ein) ab.
create policy "restaurants_select_owner_archived" on public.restaurants
  for select to authenticated
  using (
    archived_at is not null
    and (select private.owns_tastebook(tastebook_id))
  );

create policy "restaurants_insert_owner" on public.restaurants
  for insert to authenticated
  with check ((select private.owns_tastebook(tastebook_id)));

create policy "restaurants_update_owner" on public.restaurants
  for update to authenticated
  using      ((select private.owns_tastebook(tastebook_id)))
  with check ((select private.owns_tastebook(tastebook_id)));

create policy "restaurants_admin_all" on public.restaurants
  for all to authenticated
  using      ((select private.is_admin()))
  with check ((select private.is_admin()));
```

Wahrheitstabelle (das ist der Test, der in §6.4 automatisiert wird):

| Betrachter | nicht-archiviert | archiviert (eigenes) | archiviert (fremdes) |
|-----------|:---:|:---:|:---:|
| anonym | ✅ (1) | — | ❌ |
| eingeloggt, fremd | ✅ (1) | — | ❌ |
| Besitzer | ✅ (1) | ✅ (2) | ❌ |
| Admin | ✅ (1) | ✅ (admin_all) | ✅ (admin_all) |

Kein owner-DELETE-Policy: v1 archiviert nur (`Endgültiges Löschen` ist v2/deferred). Admins können über `restaurants_admin_all` löschen.

**Folgeänderung in der App (klein, aber nötig):** `src/app/[slug]/restaurant/[id]/page.tsx:29-39` fragt heute nur nach `id`. Nach der Policy-Änderung liefert die Query für Fremde bei archivierten Restaurants `null` → das vorhandene `notFound()` greift automatisch. Kein Codeeingriff nötig — aber im Smoke-Test explizit prüfen.

### 3.4 Taxonomien

```sql
alter table public.cuisine_categories enable row level security;
alter table public.style_categories   enable row level security;
alter table public.tags               enable row level security;

create policy "cuisines_select_public" on public.cuisine_categories
  for select to anon, authenticated using (true);
create policy "styles_select_public" on public.style_categories
  for select to anon, authenticated using (true);
create policy "tags_select_public" on public.tags
  for select to anon, authenticated using (true);

-- Empfehlung R5 (§10): heute darf JEDER eingeloggte Nutzer, auch ein
-- unfreigegebener viewer, die globale Taxonomie erweitern.
create policy "cuisines_insert_approved_owner" on public.cuisine_categories
  for insert to authenticated
  with check ((select private.is_approved_owner()));
```

Dazu die Normalisierung, die Pitfall 12 („Italienisch / italienisch / Italienisch ") verhindert:

```sql
create unique index cuisine_categories_name_norm_key
  on public.cuisine_categories (lower(btrim(name)));
create unique index style_categories_name_norm_key
  on public.style_categories (lower(btrim(name)));
create unique index tags_name_norm_key
  on public.tags (lower(btrim(name)));
```

(Die alten `UNIQUE(name)`-Constraints bleiben zusätzlich bestehen — sie kosten nichts.)

### 3.5 Join-Tabellen

Bewusst **keine** `FOR ALL`-Policies: `FOR ALL` schließt SELECT ein, und dann würde bei jedem Lesen zusätzlich `owns_restaurant()` ausgewertet. Getrennte Befehle sind eindeutig und billiger.

```sql
alter table public.restaurant_cuisines enable row level security;
alter table public.restaurant_styles   enable row level security;
alter table public.restaurant_tags     enable row level security;

-- Muster, dreimal (cuisines / styles / tags):
create policy "restaurant_cuisines_select_public" on public.restaurant_cuisines
  for select to anon, authenticated using (true);

create policy "restaurant_cuisines_insert_owner" on public.restaurant_cuisines
  for insert to authenticated
  with check ((select private.owns_restaurant(restaurant_id)));

create policy "restaurant_cuisines_delete_owner" on public.restaurant_cuisines
  for delete to authenticated
  using ((select private.owns_restaurant(restaurant_id)));

-- kein UPDATE: die Tabelle besteht nur aus ihrem PK; der Formularpfad
-- macht delete-then-insert (restaurant-form.tsx:219-284).
```

Der Helper ersetzt den Zwei-Tabellen-Join, der heute in jeder dieser Policies steht (Zeilen 237–266) — das ist die 178.000 ms → 12 ms-Position aus den Supabase-Benchmarks.

**Bewusst akzeptierte Kleinigkeit:** `USING (true)` beim SELECT gibt Join-Zeilen archivierter Restaurants frei. Der Inhalt sind zwei UUIDs; das Restaurant selbst bleibt unsichtbar, und über PostgREST-Embedding tauchen sie ohnehin nicht auf, weil die Elternzeile gefiltert ist. Eine engere Formulierung bräuchte einen Join in der Policy und wäre teurer als der Nutzen. Als bewusste Entscheidung dokumentieren.

---

## §4 Slug-Kollision — die eigentliche Lösung (FOUND-08)

### 4.1 Warum die naheliegenden Varianten nicht reichen

| Ansatz | Überlebt zwei gleichzeitige Registrierungen? | Bewertung |
|--------|:---:|-----------|
| Vorprüfung in `signup()` (heutiger Stand, `actions.ts:20-29`) | ❌ | Klassisches TOCTOU. Beide sehen „frei", beide schreiben, der zweite rollt den `auth.users`-INSERT mit zurück |
| `while exists(select …) loop`-Suche im Trigger (Vorschlag PITFALLS 6) | ❌ | Beide Transaktionen sehen denselben Snapshot, wählen denselben Kandidaten. Der zweite INSERT blockiert bis zum Commit des ersten und wirft dann `unique_violation` → Trigger scheitert → Registrierung scheitert. **Genau der Fehler, der behoben werden soll** |
| Slug aus der UUID ableiten | ✅ | Kollisionsfrei, aber der Nutzer verliert seinen Wunschnamen. Für ein „MySpace für Foodies" unbrauchbar |
| Slug erst beim Anlegen des Tastebooks vergeben | ✅ | Verschiebt das Problem nur; die Route `/[slug]` liest `profiles.slug` |
| **`INSERT` in einer `EXCEPTION`-Schleife** | ✅ | **Empfehlung** |

### 4.2 Warum die Exception-Schleife wirklich funktioniert

In plpgsql eröffnet **jeder `BEGIN … EXCEPTION`-Block eine Subtransaktion (impliziter SAVEPOINT)**. Ein abgefangener `unique_violation` rollt nur diese Subtransaktion zurück — die äußere Transaktion (und damit der `auth.users`-INSERT) bleibt intakt und der nächste Kandidat kann versucht werden. Das ist der einzige Weg, der auch dann funktioniert, wenn eine konkurrierende Transaktion den Slug gerade erst committet hat.

### 4.3 Exakte DDL

```sql
-- Normalisierer. IMMUTABLE, damit auch in Indizes/Generated Columns nutzbar.
-- Kein unaccent(): das ist nur STABLE und deutsche Umlaute wollen ohnehin
-- ae/oe/ue/ss, nicht a/o/u/s.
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
  -- Wer sich "admin" oder "login" als Slug nimmt, hat ein unerreichbares
  -- Tastebook. Verifiziert gegen den Routenbaum in src/app/.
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
        -- Reißleine: praktisch kollisionsfrei, danach genau ein weiterer Versuch.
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

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
```

Ergebnis bei drei Registrierungen mit Wunsch-Slug `anna`: `anna`, `anna-2`, `anna-3`. Bei echter Nebenläufigkeit identisch, weil jeder Versuch eine eigene Subtransaktion ist.

`CREATE TRIGGER` auf `auth.users` ist weiterhin erlaubt — die April-2025-Restriktion listet `auth.users` explizit unter *„you will still have permissions to … Create RLS policies and database triggers on the following tables"*. `[VERIFIED: github.com/orgs/supabase/discussions/34270, Volltext via gh api]`

### 4.4 Folgeänderungen in der App

| Datei | Änderung | Warum |
|-------|----------|-------|
| `src/app/signup/actions.ts:20-29` | `.single()` → `.maybeSingle()`; die Vorprüfung wird zum **Hinweis**, nicht zum Abbruch | Der Trigger regelt Kollisionen. Ein harter Abbruch verhindert eine Registrierung, die sonst funktioniert hätte. `.single()` erzeugt bei 0 Treffern zusätzlich einen PGRST116-Fehler |
| `src/app/signup/actions.ts:9-14` + `src/app/signup/page.tsx:17-24` | Beide `generateSlug`-Kopien nach `src/lib/slug.ts` extrahieren und an `public.slugify()` angleichen (Umlaute!) | Heute macht die TS-Variante aus „Müller" ein `mller`, die SQL-Variante `mueller` → der Nutzer sieht im Formular etwas anderes, als er bekommt |
| `src/app/[slug]/page.tsx:21` | `.eq("slug", slug.toLowerCase())` | `CHECK (slug = lower(slug))` garantiert lowercase in der DB; die URL nicht |

---

## §5 Storage-Policies (FOUND-06)

### 5.1 Die Pfadkonvention stimmt bereits

**Wichtige Korrektur zur Aufgabenstellung:** Die App lädt **nicht** flach hoch. `src/components/restaurant-form.tsx:172` lautet bereits:

```ts
const path = `${tastebookId}/${restaurantId}.${ext}`;
```

`[VERIFIED: Datei gelesen, 2026-08-07]` — die Konvention `<tastebook_id>/<restaurant_id>.<ext>` ist genau die, auf die `(storage.foldername(name))[1]` scoped. **Es ist keine Änderung am Upload-Code nötig.** Was fehlt, ist ausschließlich die Policy, die diese Konvention erzwingt statt sie nur zu suggerieren.

`storage.foldername(name)` liefert alle Pfadsegmente **außer dem letzten**; `(…)[1]` ist damit die `tastebook_id`. `[CITED: supabase.com/docs/guides/storage/security/access-control]`

### 5.2 Bucket-Zeile

```sql
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'restaurant-images', 'restaurant-images', true,
  5242880,                                            -- 5 MiB
  array['image/jpeg','image/png','image/webp','image/avif']
)
on conflict (id) do update set
  public             = excluded.public,
  file_size_limit    = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;
```

- `INSERT INTO storage.buckets` ist weiterhin erlaubt. Die April-2025-Restriktion nennt namentlich nur `auth.schema_migrations`, `storage.migrations`, `realtime.schema_migrations` als für DML gesperrt. `[VERIFIED: discussions/34270 Volltext]` Die Supabase-Storage-Doku zeigt `insert into storage.buckets (id, name) values ('avatars','avatars');` weiterhin als Standardweg. `[CITED: supabase.com/docs/guides/storage/quickstart]`
- `on conflict do update` macht die Migration re-runnable **und** selbstkorrigierend.
- `file_size_limit` und `allowed_mime_types` werden von der Storage-API **serverseitig** erzwungen — im Gegensatz zu `accept="image/*"` am `<input>` (`restaurant-form.tsx:329`), das client-seitig und trivial umgehbar ist.
- HEIC/HEIF bewusst **nicht** erlaubt: würde gespeichert, aber von den meisten Browsern nicht gerendert. Besser laut scheitern. UX-Hinweis für Phase 2/5 notieren.

### 5.3 Policies — inklusive des Upsert-Fallstricks

⚠️ **Der Fallstrick:** Die App lädt mit `{ upsert: true }` hoch (`restaurant-form.tsx:174-176`). Supabase-Doku: *„To allow overwriting files using the `upsert` functionality you will need to additionally grant `SELECT` and `UPDATE` permissions."* `[CITED: supabase.com/docs/guides/storage/security/access-control]` Eine „gehärtete", enge SELECT-Policy würde also den Bild-Ersatz brechen. Bei einem **öffentlichen** Bucket ist eine breite SELECT-Policy ohnehin folgenlos — die CDN-URL umgeht Policies vollständig.

```sql
-- SELECT bewusst breit: (a) der Bucket ist public, Policies sind für den
-- Lesepfad dekorativ; (b) upsert:true braucht SELECT.
create policy "restaurant_images_select" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'restaurant-images');

create policy "restaurant_images_insert_own_folder" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

create policy "restaurant_images_update_own_folder" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  )
  with check (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

-- Fehlt heute komplett -> verwaiste Dateien für immer.
create policy "restaurant_images_delete_own_folder" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook_folder((storage.foldername(name))[1]))
  );

-- Admins dürfen aufräumen.
create policy "restaurant_images_admin_all" on storage.objects
  for all to authenticated
  using      (bucket_id = 'restaurant-images' and (select private.is_admin()))
  with check (bucket_id = 'restaurant-images' and (select private.is_admin()));
```

**Kein `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY`.** RLS ist dort bereits an; `postgres` besitzt die Tabelle nicht (`supabase_storage_admin` tut es) → `42501: must be owner of table objects`.

### 5.4 Bekannte Restlücke (Phase 2, nicht hier)

Wechselt der Nutzer die Dateiendung (`x.jpg` → `x.png`), entsteht ein zweites Objekt und das alte verwaist — `upsert` überschreibt nur denselben Pfad. Zusammen mit `getPublicUrl()` ohne Cache-Buster (Scaling-Limit aus `CONCERNS.md`) gehört das in den Formular-Umbau von Phase 2, nicht hierher.

---

## §6 pgTAP-Setup (FOUND-10)

### 6.1 Die Umgebungsentscheidung, die vor der Planung fallen muss

`supabase test db` startet **immer** `supabase/pg_prove:3.36` per `docker run` (§0 K-2). Docker ist hier nicht installiert. Drei Wege:

| Option | Aufwand | Wer | Bewertung |
|--------|---------|-----|-----------|
| **A — Docker installieren** (OrbStack empfohlen: leicht, schnell auf Apple Silicon) | ~10 min Install | **USER** | **Empfehlung.** Schaltet zusätzlich `supabase start` + `supabase db reset` frei — also die Möglichkeit, die Migration *vor dem ersten `db push`* lokal und kostenlos durchzuspielen. Genau das, was Pitfall 5 verlangt: „Validate locally first". Der Wert geht weit über FOUND-10 hinaus |
| **B — Ohne Docker: `supabase db query --file`** | ~30 min Skript | automatisierbar | **Empfohlener Fallback.** `supabase db query --linked --file supabase/tests/xxx.sql` führt SQL über die Management-API aus. `[VERIFIED: CLI-Binary — Flags `sql`(positional), `--db-url`, `--linked`, `--local`, `--file/-f`; `--linked` = „Queries the linked project's database via Management API"]` pgTAP-Ausgabe im TAP-Format abgreifen und auf `^not ok` prüfen. Kein pg_prove-Harness, aber funktional gleichwertig |
| C — Lokales Postgres via Homebrew | hoch | — | **Nicht empfohlen.** Ohne die Supabase-Rollen (`anon`, `authenticated`), ohne `auth.uid()`, ohne `storage.objects` würden die Tests eine Attrappe testen, nicht das Produkt |

**Empfehlung: A, mit B als dokumentiertem Rückfall.** Der Planer sollte das als `checkpoint:human-verify` früh in der Phase setzen — die Antwort verändert die Aufgabenstruktur.

Bei **B** muss pgTAP einmalig manuell aktiviert werden (bei A macht das die CLI selbst):

```bash
npx supabase db query --linked "create extension if not exists pgtap with schema extensions;"
```

Und bei B nicht vergessen: die Tests laufen dann gegen das **Produktionsprojekt**. Jede Testdatei muss `begin; … rollback;` sein (das ist die pgTAP-Konvention und die Vorlage von `supabase test new`), dann bleibt nichts zurück.

### 6.2 Verzeichnis und Ausführung

```
supabase/tests/
├── 010-schema.sql        -- Struktur, Typen, Constraints, Seeds
├── 020-rls-admin.sql     -- Rekursion tot, Admin-Zugriff        (FOUND-04)
├── 030-rls-archived.sql  -- Archiv-Sichtbarkeit                 (BROW-08)
├── 040-storage.sql       -- Pfadbindung inkl. DELETE            (FOUND-06)
├── 050-signup-slug.sql   -- Slug-Retry im Trigger               (FOUND-08)
└── 060-hygiene.sql       -- search_path gepinnt, Grants korrekt (FOUND-05)
```

pg_prove läuft mit `--ext .pg --ext .sql -r` über das Verzeichnis; die Zahlenpräfixe erzwingen die Reihenfolge. `[VERIFIED: CLI-Quellcode]`

Vorlage aus `supabase test new`:
```sql
BEGIN;
SELECT plan(1);
-- ...
SELECT * FROM finish();
ROLLBACK;
```

npm-Skripte:
```json
"db:test":     "supabase test db --linked",
"db:test:sql": "for f in supabase/tests/*.sql; do supabase db query --linked --file \"$f\"; done"
```

### 6.3 Rollen- und Nutzer-Impersonation ohne Fremdabhängigkeit

`STACK.md` empfahl `basejump-supabase_test_helpers`. Das zieht `pg_tle` + `http` + `dbdev` nach sich — drei Extensions und ein Paketmanager für sechs Hilfsfunktionen. **Empfehlung: die Helper selbst in der Testdatei definieren.** Sie leben in der Transaktion und verschwinden mit dem `ROLLBACK`.

Das Impersonationsmuster (`auth.uid()` liest `request.jwt.claims`):

```sql
-- Reihenfolge zählt: erst Claims setzen, dann Rolle wechseln.
create or replace function pg_temp.act_as(p_uid uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid::text, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;

create or replace function pg_temp.act_as_anon() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
end $$;

create or replace function pg_temp.act_as_postgres() returns void
language plpgsql as $$ begin execute 'reset role'; end $$;

-- Testnutzer anlegen. Der on_auth_user_created-Trigger erzeugt das Profil mit.
create or replace function pg_temp.make_user(p_email text, p_slug text)
returns uuid language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at,
    confirmation_token, email_change, email_change_token_new, recovery_token
  ) values (
    '00000000-0000-0000-0000-000000000000', v_id, 'authenticated','authenticated',
    p_email, '', now(),
    '{"provider":"email","providers":["email"]}',
    json_build_object('slug', p_slug)::jsonb,
    now(), now(), '', '', '', ''
  );
  return v_id;
end $$;
```

> **Verifikationshinweis für den Planer:** Die exakte NOT-NULL-Spaltenmenge von `auth.users` variiert mit der GoTrue-Version. Der erste Testlauf zeigt es sofort; die vier leeren Token-Spalten sind die üblichen Verdächtigen. Nicht raten — den ersten Fehler lesen. `[ASSUMED: die konkrete Spaltenliste; das Muster als solches ist Standard]`

### 6.4 Die konkrete Testliste

**`010-schema.sql`** — beweist FOUND-01/02/03/07/09
- `col_type_is('public','restaurants','rating_overall','numeric(2,1)')` ×5
- `col_is_null('public','restaurants','rating_overall')` ×5
- `throws_ok($$insert into public.restaurants (…, rating_overall) values (…, 3.7)$$, '23514')` ← **Erfolgskriterium 2, wörtlich**
- `lives_ok($$… rating_overall = 3.5 …$$)` und `lives_ok($$… rating_overall = null …$$)`
- `has_column` für `city`, `latitude`, `longitude`, `would_return`, `osm_type`, `osm_id`, `last_visited_at`
- `throws_ok` für `latitude = 91` (CHECK) und `osm_type = 'planet'` (CHECK)
- `col_is_unique('public','tastebooks', array['owner_id'])`
- `has_index('public','restaurant_cuisines','restaurant_cuisines_cuisine_id_idx')` ×3
- `results_eq($$select count(*) from public.cuisine_categories$$, array[40::bigint])`, Stile 6, Tags 5
- `results_eq($$select count(*) from storage.buckets where id='restaurant-images'$$, array[1::bigint])`

**`020-rls-admin.sql`** — beweist FOUND-04, „Rekursion ist tot"
- **Statischer Beweis, der die ganze Fehlerklasse erschlägt:**
  ```sql
  select is_empty($$
    select policyname from pg_policies
    where schemaname = 'public'
      and (coalesce(qual,'') ilike '%profiles%' or coalesce(with_check,'') ilike '%profiles%')
  $$, 'keine Policy in public liest profiles direkt');
  ```
  Das ist exakt der Warnsignal-Check aus `PITFALLS.md` („Grep for `FROM public.profiles` inside any `CREATE POLICY`") — als Test statt als Checkliste.
- Dynamischer Beweis: Admin-Nutzer anlegen, `role='admin'`, `act_as(admin)`, dann
  `lives_ok($$select count(*) from public.profiles$$)` ← würde vor dem Fix mit `42P17 infinite recursion` scheitern
  `lives_ok($$select count(*) from public.tastebooks$$)`, `lives_ok($$select count(*) from public.restaurants$$)`
  `lives_ok($$update public.profiles set is_approved = true where id = <userB>$$)`
- Negativ: `act_as(userB)` (kein Admin) → `is( (with u as (update public.profiles set role='admin' where id=<userA> returning 1) select count(*) from u), 0::bigint )`
  (RLS-Denial bei UPDATE liefert **0 betroffene Zeilen**, keinen Fehler — das ist der häufigste Testfehler in RLS-Suites.)

**`030-rls-archived.sql`** — beweist BROW-08 (die Wahrheitstabelle aus §3.3)
- Setup: Owner + Tastebook + 2 Restaurants, eines mit `archived_at = now()`
- `act_as_anon()`: `results_eq(count, 1)`; `is_empty(select 1 … where id = <archived>)`
- `act_as_anon()`: `lives_ok($$select count(*) from public.restaurants$$)` ← **beweist zusätzlich, dass keine `TO anon`-Policy ins `private`-Schema greift** (sonst `42501 permission denied for schema private`). Das ist der Wächter für §2.3
- `act_as(fremder)`: `is_empty(… where id = <archived>)`
- `act_as(owner)`: `isnt_empty(… where id = <archived>)`
- `act_as(admin)`: `isnt_empty(… where id = <archived>)` (auch für ein fremdes Tastebook)

**`040-storage.sql`** — beweist FOUND-06
- `act_as(ownerA)`: `lives_ok($$insert into storage.objects (bucket_id, name) values ('restaurant-images', '<tbA>/<r1>.jpg')$$)`
- `act_as(ownerA)`: `throws_ok($$insert … '<tbB>/hack.jpg'$$, '42501')` ← Kernaussage
- `act_as(ownerA)`: `throws_ok($$insert … 'ohne-ordner.jpg'$$, '42501')` (kein `22P02`! — beweist, dass die Text-Variante des Helpers den UUID-Cast-Fehler vermeidet)
- `act_as(ownerA)`: UPDATE auf ein Objekt in `<tbB>/` → 0 Zeilen betroffen
- `act_as(ownerA)`: DELETE auf `<tbB>/…` → 0 Zeilen; DELETE auf `<tbA>/…` → 1 Zeile
- `act_as(unfreigegebener_viewer)`: `throws_ok($$insert … '<tbA>/x.jpg'$$, '42501')`

**`050-signup-slug.sql`** — beweist FOUND-08 (sequenziell)
- `make_user('a@x.de','anna')`, `make_user('b@x.de','anna')`, `make_user('c@x.de','anna')`
- `results_eq($$select slug from public.profiles where email like '%@x.de' order by slug$$, array['anna','anna-2','anna-3'])`
- `results_eq($$select count(*) from auth.users where email like '%@x.de'$$, array[3::bigint])` — keine Registrierung ist gescheitert
- `make_user('d@x.de','ADMIN')` → Slug ist `admin-1`, nicht `admin` (Reservierungsliste)
- `make_user('e@x.de','Müller Straße')` → Slug ist `mueller-strasse`
- `results_eq($$select count(*) from public.profiles where slug <> lower(slug)$$, array[0::bigint])

> **Ehrliche Grenze:** pgTAP läuft in **einer** Transaktion und kann echte Nebenläufigkeit nicht abbilden. Erfolgskriterium 1 („zwei *gleichzeitige* Registrierungen") braucht deshalb zusätzlich das Node-Smoke-Skript aus §12.

**`060-hygiene.sql`** — beweist FOUND-05 und schützt §2.3
- ```sql
  select results_eq($$
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where p.prosecdef and p.proconfig is null and n.nspname in ('public','private')
  $$, array[0::bigint], 'jede SECURITY DEFINER Funktion pinnt search_path');
  ```
- ```sql
  select is_empty($$
    select policyname from pg_policies
    where schemaname='public' and (
      coalesce(qual,'')       ~ '(^|[^.[:alnum:]_])auth\.uid\(\)' and coalesce(qual,'')       !~ 'SELECT auth\.uid\(\)'
      or coalesce(with_check,'') ~ '(^|[^.[:alnum:]_])auth\.uid\(\)' and coalesce(with_check,'') !~ 'SELECT auth\.uid\(\)')
  $$, 'kein nacktes auth.uid() in einer Policy');
  ```
  *(Regex gegen die tatsächliche `pg_get_expr`-Ausgabe beim ersten Lauf verifizieren — Postgres normalisiert `(select auth.uid())` zu `( SELECT auth.uid() AS uid)`.)* `[ASSUMED: exakte Renderform]`
- `is_empty($$select policyname from pg_policies where schemaname='public' and roles = '{public}'$$, 'jede Policy hat eine TO-Klausel')`
- `schema_privs_are('private', 'anon', array[]::text[], 'anon hat keinen Zugriff auf private')`
- `function_privs_are('private','is_admin', array[]::text[], 'anon', array[]::text[])`

---

## §7 Typed Client Wiring (DEPL-05)

### 7.1 Generierung

```bash
# Kanonische Form (CLI 2.111.0). Das alte `gen types typescript` als Positional
# funktioniert weiterhin -- beide Formen verifiziert.
npx supabase gen types --lang typescript --linked --schema public > src/types/database.types.ts
```

`[VERIFIED: lokal ausgeführt, CLI 2.111.0 — beide Formen liefern denselben Fehlerpfad ohne Link]`

**Zielpfad:** `src/types/database.types.ts` (neu, generiert). **`src/types/database.ts` wird gelöscht** — sie ist handgepflegt, driftet bereits und ist die Wurzel der 27 `any`s.

npm-Skript — mit Umleitung über eine Temp-Datei, weil `>` bei einem Fehlschlag die Zieldatei leert und den Build kryptisch bricht:

```json
"db:types": "supabase gen types --lang typescript --linked --schema public > src/types/database.types.tmp && mv src/types/database.types.tmp src/types/database.types.ts"
```

`--linked` läuft über die Management-API (Access-Token), **nicht** über Docker.

### 7.2 Durchreichen des Generics — verifizierte Signaturen

Aus `@supabase/ssr` (getestet gegen 0.9.0 **und** 0.12.4 — `Database` ist in beiden der erste Typparameter):

```ts
export declare function createBrowserClient<Database = any, SchemaName …>(
  supabaseUrl: string, supabaseKey: string, options?: …): SupabaseClient<Database, SchemaName>;

export declare function createServerClient<Database = any, SchemaName …>(
  supabaseUrl: string, supabaseKey: string, options: …): SupabaseClient<Database, SchemaName>;
```
`[VERIFIED: dist/main/createBrowserClient.d.ts, createServerClient.d.ts entpackt aus npm]`

Also in allen drei Factories:

```ts
import type { Database } from "@/types/database.types";
import { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY } from "@/lib/env";

createBrowserClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY)
createServerClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, { cookies: { getAll, setAll } })
```

### 7.3 Was in den 7 Dateien bricht — und was davon Schema-Fallout ist

27 `any`-Vorkommen, exakt verteilt `[VERIFIED: grep, 2026-08-07]`:

| Datei | Anzahl | Art |
|-------|:---:|-----|
| `src/app/dashboard/page.tsx` | 9 | Zeilen 78, 80, 85, 91, 97, 103, 201, 204, 283 — Map/Filter über Query-Ergebnisse |
| `src/app/[slug]/page.tsx` | 9 | Zeilen 64, 66, 71, 73, 90, 94, 145, 158, 161 |
| `src/app/dashboard/restaurant/[id]/edit/page.tsx` | 3 | Zeilen 86, 89, 92 — Join-Tabellen-Mapping |
| `src/app/[slug]/restaurant/[id]/page.tsx` | 3 | Zeilen 59, 63, 67 |
| `src/app/page.tsx` | 1 | Zeile 36 |
| `src/components/search-and-filter.tsx` | 1 | Zeile 13 — `restaurants: any[]` als Prop |
| `src/components/restaurant-form.tsx` | 1 | Zeile 288 — `catch (err: any)` |
| **Summe** | **27** | |

Die meisten davon lösen sich durch Inferenz von selbst. **Vier Stellen brechen dagegen hart**, weil FOUND-03 die Bewertungsspalten auf `number | null` bringt:

| Stelle | Fehler | Minimaler Fix (Phase 1) |
|--------|--------|-------------------------|
| `src/app/[slug]/page.tsx:94` `sum + r.rating_overall` | TS2365, `+` auf `number \| null` | Nulls aus Zähler **und** Nenner filtern: `const rated = filtered.filter(r => r.rating_overall !== null)`. **Niemals `?? 0`** — das verfälscht den Durchschnitt (RATE-05) |
| `src/app/dashboard/page.tsx:97` | dito | dito |
| `src/components/search-and-filter.tsx:136` `Math.round(r.rating_overall)` | dito | `r.rating_overall === null ? null : Math.round(...)`, Nulls aus den Zähler-Buckets nehmen |
| `rating-display.tsx` Props `rating: number` (Aufrufer: `[slug]/page.tsx:152-156`, `[slug]/restaurant/[id]/page.tsx:107,124-127`, `restaurant-card.tsx:102,113`, `dashboard/page.tsx:228`) | TS2322 | Props auf `number \| null` erweitern und bei `null` `–` rendern |

Das ist die **Scope-Grenze zu Phase 2**: Phase 1 macht das Minimum, damit `tsc --noEmit` und `next build` grün sind, und rendert `–` statt 0 Sternen. Phase 2 baut das eigentliche Halbstern-Widget (RATE-01..05). Der Planer muss diese vier Stellen explizit als Tasks führen — sonst ist die Phase „fertig" und der Build rot.

⚠️ **Zusätzlich zu notieren, nicht zu fixen:** `restaurant-form.tsx:116-128` verwendet `restaurant?.rating_overall || 3`. Sobald Bewertungen NULL sein dürfen, würde das Bearbeiten eines importierten Restaurants ohne Bewertung stillschweigend eine **3 erfinden**. In Phase 1 gibt es noch keine Importdaten, also kein akuter Schaden — aber es muss auf die Phase-2-Liste, bevor Phase 4 läuft.

---

## §8 Schlüsselformat & Session-Refresh (DEPL-02)

### 8.1 Der Blocker ist real und primärquellenbelegt

Supabase-Zeitplan, wörtlich, Zeile „November 2025": *„New projects no longer have `anon` and `service_role` available for use."*
`[VERIFIED: github.com/orgs/supabase/discussions/29260, Volltext via gh api]`

| alt | neu |
|-----|-----|
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` (JWT `eyJ…`) | `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_…`) |
| `SUPABASE_SERVICE_ROLE_KEY` | `SUPABASE_SECRET_KEY` (`sb_secret_…`) — **erst Phase 4, nur lokal, nie in Vercel** |

Der Variablenname ist der offizielle: Supabases eigener Next.js-Leitfaden und der „AI Prompt: Bootstrap Next.js v16 app with Supabase Auth" verwenden `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. `[CITED: supabase.com/docs/guides/auth/server-side/nextjs, .../ai-prompts/nextjs-supabase-auth]`

Der Key wird an derselben Argumentposition übergeben — es ist ein Drop-in-Ersatz. Zwei Detailregeln aus der Zeitplan-Diskussion, die man kennen sollte:
- Secret-Keys liefern aus einem Browser-User-Agent **immer 401**. Guter Selbstschutz für Phase 4.
- Publishable/Secret dürfen nicht im `Authorization`-Header stehen (sind keine JWTs) — außer der Wert stimmt exakt mit `apikey` überein, was supabase-js so macht. Kein Handlungsbedarf.

### 8.2 `getClaims()` — Frage aus CONTEXT.md beantwortet

**Verfügbar? Ja, bereits jetzt.** `getClaims(jwt?, options?)` existiert in `@supabase/auth-js` **2.99.1**, also in der aktuell installierten `@supabase/supabase-js ^2.99.1`. `[VERIFIED: grep in node_modules/@supabase/auth-js/dist/module/GoTrueClient.d.ts des Projekts]`

**Bringt es etwas? Nur mit asymmetrischen Signaturschlüsseln.** JSDoc der Methode, wörtlich:

> „Extracts the JWT claims present in the access token by first verifying the JWT against the server's JSON Web Key Set endpoint `/.well-known/jwks.json` which is often cached … **If the project is not using an asymmetric JWT signing key (like ECC or RSA) it always sends a request to the Auth server** (similar to `getUser`)."
`[VERIFIED: auth-js 2.99.1 .d.ts]`

**Empfehlung:**
1. Beim Projekt-Setup (§11 Schritt 2) im Dashboard auf **asymmetrische JWT-Signaturschlüssel** wechseln. Ein Klick, keine Downtime, und Supabase bezeichnet symmetrisches HS256 als *„Not recommended for production applications."* `[CITED: supabase.com/docs/guides/auth/signing-keys]`
2. Dann in `src/lib/supabase/middleware.ts:28` `await supabase.auth.getUser()` → `await supabase.auth.getClaims()` ersetzen. Beide lösen intern `getSession()` aus und damit den Token-Refresh, der der eigentliche Zweck von `updateSession` ist. Supabases Next.js-Leitfaden empfiehlt heute ausdrücklich `getClaims()`.
3. `getUser()` bleibt überall dort, wo der **server-validierte** Nutzerdatensatz gebraucht wird (Pages, Server Actions).

Risiko gering, Nutzen ein eingesparter Netzwerk-Roundtrip pro Request inklusive Prefetches. Wenn der Planer Risikobudget sparen will, ist es legitim, Schritt 2 auf Phase 3 zu vertagen — Schritt 1 sollte trotzdem jetzt passieren.

### 8.3 `@supabase/ssr`-Upgrade: empfohlen, aber gekoppelt

`@supabase/ssr@0.12.4` deklariert `peerDependencies: { "@supabase/supabase-js": "^2.111.0" }`. `[VERIFIED: package.json aus dem npm-Tarball]` Ein Upgrade der einen Bibliothek zwingt also zum Upgrade der anderen: `0.9.0 → 0.12.4` **und** `2.99.1 → 2.112.2`.

Der Gewinn ist konkret und trifft genau diese Phase: `SetAllCookies` bekommt einen zweiten Parameter `headers: Record<string,string>`, dessen JSDoc lautet:

> „Headers that must be set on the HTTP response alongside the cookies. Responses that set auth cookies must not be cached by CDNs or reverse proxies, otherwise one user's session token can be served to a different user."
> Gesetzt werden `Cache-Control: private, no-cache, no-store, must-revalidate, max-age=0`, `Expires: 0`, `Pragma: no-cache`.
`[VERIFIED: @supabase/ssr 0.12.4 dist/main/types.d.ts]`

Das ist auf Vercel (CDN vor jedem Request) ein echtes Sicherheitsargument, kein Kosmetikupdate. Die Doku liefert das Next.js-Beispiel direkt mit:

```ts
setAll(cookiesToSet, headers) {
  cookiesToSet.forEach(({ name, value, options }) =>
    response.cookies.set(name, value, options))
  Object.entries(headers).forEach(([key, value]) =>
    response.headers.set(key, value))
}
```

Nicht breaking: bestehende 2-Parameter-Implementierungen kompilieren weiter (TypeScript erlaubt weniger Parameter). **Empfehlung: upgraden**, aber als eigenen, früh gelegten Task mit `npm run build` als Gate — nicht vermischt mit der Migration.

---

## §9 Env-Var-Validierung (DEPL-04)

### 9.1 Die Regel, die das Design bestimmt

Next.js-Doku, wörtlich:

> „Note that dynamic lookups will *not* be inlined, such as:
> ```js
> const varName = 'NEXT_PUBLIC_ANALYTICS_ID'
> setupAnalyticsService(process.env[varName])
> const env = process.env
> setupAnalyticsService(env.NEXT_PUBLIC_ANALYTICS_ID)
> ```"
`[CITED: nextjs.org/docs/app/guides/environment-variables, Version 16.3.0]`

**Konsequenz:** Ein Validierungsmodul darf `NEXT_PUBLIC_*` **niemals** über eine Schleife, ein Objekt-Literal-Mapping oder Destructuring lesen. Nur der wörtliche Ausdruck `process.env.NEXT_PUBLIC_SUPABASE_URL` wird ersetzt. Ein generisches `validateEnv(["NEXT_PUBLIC_SUPABASE_URL", …])` würde im Client-Bundle **immer** „fehlt" melden — und wäre schlimmer als gar keine Prüfung.

Weiter, wörtlich: *„After being built, your app will no longer respond to changes to these environment variables … all `NEXT_PUBLIC_` variables will be frozen with the value evaluated at build time."* → Nach jeder Änderung in Vercel: **neu deployen**.

### 9.2 Zwei Ebenen

**Ebene 1 — Buildabbruch, `next.config.ts`.** Läuft in Node zu Buildbeginn, wird nicht gebündelt; hier ist dynamischer Zugriff erlaubt und richtig.

```ts
// next.config.ts
import type { NextConfig } from "next";

const REQUIRED = [
  "NEXT_PUBLIC_SUPABASE_URL",
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
] as const;

const missing = REQUIRED.filter((k) => !process.env[k]);
if (missing.length > 0) {
  throw new Error(
    `[tastebook] Fehlende Umgebungsvariablen: ${missing.join(", ")}.\n` +
      `Lokal: in .env.local eintragen (Vorlage: .env.example).\n` +
      `Vercel: Project Settings > Environment Variables fuer Production, Preview UND Development setzen,\n` +
      `danach neu deployen - NEXT_PUBLIC_* wird zur Buildzeit fest eingebettet.`
  );
}

const nextConfig: NextConfig = {};
export default nextConfig;
```

**Ebene 2 — benannter Laufzeitfehler, `src/lib/env.ts`.** Fängt den Fall ab, dass eine Variable zwar gesetzt, aber leer ist, und den Fall eines Bundles, das vor Ebene 1 gebaut wurde.

```ts
// src/lib/env.ts
// KEIN "server-only": dieses Modul wird auch im Browser-Bundle geladen.
function required(name: string, value: string | undefined): string {
  if (!value) {
    throw new Error(
      `[tastebook] Umgebungsvariable ${name} fehlt oder ist leer. ` +
        `Siehe .env.example. NEXT_PUBLIC_*-Werte werden beim Build eingebettet - ` +
        `nach einer Aenderung in Vercel neu deployen.`
    );
  }
  return value;
}

// Woertlicher process.env.X-Zugriff ist Pflicht (siehe Next.js Inlining-Regel).
export const SUPABASE_URL = required(
  "NEXT_PUBLIC_SUPABASE_URL",
  process.env.NEXT_PUBLIC_SUPABASE_URL
);
export const SUPABASE_PUBLISHABLE_KEY = required(
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
);
```

Die drei Factories importieren nur noch `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY` — alle `!`-Assertions verschwinden. Ein Grep auf `process.env` darf danach außerhalb von `src/lib/env.ts` und `next.config.ts` nichts mehr finden; das ist ein prüfbares Verifikationskriterium.

### 9.3 `.env.example`

```dotenv
# Supabase - Dashboard > Project Settings > API Keys
# Neue Projekte (ab Nov 2025) haben KEINEN anon-Key mehr, nur sb_publishable_...
NEXT_PUBLIC_SUPABASE_URL=https://<project-ref>.supabase.co
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxxxxxxxxxxxxxxxxxx

# Nur fuer CLI-Aufgaben, nicht fuer die App:
#   supabase link / db push  -> DB-Passwort aus dem Dashboard
#   supabase login           -> Access Token (oder SUPABASE_ACCESS_TOKEN)
# SUPABASE_DB_PASSWORD=
# SUPABASE_ACCESS_TOKEN=

# NIEMALS in Vercel eintragen. Erst Phase 4 (Import), nur lokal.
# SUPABASE_SECRET_KEY=sb_secret_xxxxxxxxxxxxxxxxxxxx
```

`.gitignore` deckt `.env*` bereits ab — vor dem ersten Commit einmal verifizieren.

---

## §10 Die offenen Entscheidungen + was die Recherche zusätzlich gefunden hat

### 10.1 Offene Entscheidung 1 — Bucket öffentlich oder privat?

**Empfehlung: öffentlich bleiben.** Begründung:
- Tastebook ist explizit ein **öffentliches** Restaurantverzeichnis. Die Bilder *sollen* gesehen werden.
- Öffentlich = Auslieferung über die Supabase-CDN ohne Policy-Auswertung. Privat = signierte URLs mit Ablaufzeit → zusätzlicher API-Call pro Bild, Ablauf-Handling, und `next/image` (DSGN-06, Phase 5) müsste mit rotierenden URLs umgehen. Für 400 Restaurants ist das reiner Verlust.
- Es gibt keine sensiblen Bilder — es sind Restaurantfotos.

**Konsequenzen, die ausdrücklich mitentschieden werden:**
1. Die SELECT-Policy ist für den Lesepfad **wirkungslos**. *„This is not needed for public buckets, as they are already publicly accessible."* `[CITED: Supabase Storage Access Control]` Wer den Pfad kennt, sieht das Bild — auch wenn das zugehörige Restaurant archiviert ist. Das ist akzeptabel (Bildpfade sind UUID/UUID, faktisch nicht ratbar), muss aber bewusst sein.
2. Die SELECT-Policy bleibt trotzdem drin, weil `upsert: true` sie braucht (§5.3).
3. Sollte je ein Bild wirklich privat sein müssen, ist der Wechsel eine Bucket-Zeile plus Umbau aller `getPublicUrl()`-Aufrufe auf `createSignedUrl()`. Kein Einbahnstraßenrisiko.

### 10.2 Offene Entscheidung 2 — Dürfen zwei Restaurants im Tastebook gleich heißen?

**Empfehlung: ja, keine Namens-Eindeutigkeit erzwingen. Stattdessen ein Unique-Index auf die OSM-Referenz plus ein Nicht-Unique-Index für die Dubletten-Erkennung im Import-Trockenlauf.**

Warum nicht der Vorschlag „Name + Adresse":

```sql
-- ABGERATEN
create unique index … on public.restaurants (tastebook_id, lower(btrim(name)), lower(btrim(coalesce(address,''))));
```
- Beim Import haben viele Zeilen **keine Adresse** (die PowerPoint-Extraktion ist lückenhaft). `coalesce(address,'')` macht daraus für alle denselben Wert `''` → **zwei adresslose Filialen derselben Kette blockieren sich gegenseitig** und lassen den 400-Zeilen-Import in einer Transaktion platzen.
- Ohne `coalesce` sind NULLs im Unique-Index paarweise verschieden — der Index greift dann bei genau den Zeilen nicht, bei denen man ihn bräuchte.

**Was stattdessen:**

```sql
-- (a) Präzise und ungefährlich: dasselbe OSM-Objekt zweimal im selben
--     Tastebook ist definitiv eine Dublette. Verschiedene Filialen haben
--     verschiedene OSM-IDs. Adresslose Import-Zeilen (osm_id null) fallen
--     nicht in den partiellen Index.
create unique index restaurants_tastebook_osm_key
  on public.restaurants (tastebook_id, osm_type, osm_id)
  where osm_id is not null;

-- (b) Wenn Adresse vorhanden ist, ist Name+Adresse doppelt ein Tippfehler.
--     Partiell -> blockiert den Import nicht.
create unique index restaurants_tastebook_name_address_key
  on public.restaurants (tastebook_id, lower(btrim(name)), lower(btrim(address)))
  where address is not null and btrim(address) <> '';

-- (c) Kein UNIQUE: nur schnelle Dubletten-Reports im Phase-4-Trockenlauf.
create index restaurants_tastebook_name_norm_idx
  on public.restaurants (tastebook_id, lower(btrim(name)));
```

Falls (b) beim Import doch stört, ist es die einzige Zeile, die man streichen muss — die eigentliche Dubletten-Kontrolle bleibt der Trockenlauf plus `import_ref` (R2).

### 10.3 Zusätzliche Funde — nach Wert sortiert

Alles hier liegt **außerhalb** der LOCKED-Liste. Ich empfehle es, entscheide es aber nicht. Der Planer sollte R1 und R8 dem User vorlegen.

| # | Fund | Schwere | Aufwand | Empfehlung |
|---|------|:---:|:---:|-----------|
| **R8** | **E-Mail-Bestätigung blockiert den Go-Live.** Supabases eingebauter Mailversand *„will refuse to deliver messages to addresses that are not part of the project's team"* und erlaubt **2 Auth-Mails/Stunde**. `[CITED: supabase.com/docs/guides/auth/auth-smtp, .../auth/rate-limits]` Mit aktiver „Confirm email"-Einstellung (Default) bekommt der Kollege **nie** eine Bestätigungsmail und kann sich nicht anmelden — Erfolgskriterium 1 fällt | **BLOCKER** | 1 Klick | „Confirm email" **deaktivieren**. Die Freigabe durch den Admin (`is_approved`) erfüllt dieselbe Schutzfunktion. Dashboard: Auth > Providers > Email. Alternativ als Config-as-Code: `[auth.email] enable_confirmations = false` + `supabase config push` `[VERIFIED: beide Schlüssel in der CLI-Binary vorhanden; `supabase config push` = „Push local config to linked project"]`. **Achtung:** `config push` schiebt die *gesamte* lokale Config hoch — für einen einzelnen Schalter ist das Dashboard sicherer. Und `src/app/signup/page.tsx:44-47` („Bitte bestätige deine E-Mail-Adresse") entsprechend umtexten |
| **R1** | **`profiles` ist inklusive Spalte `email` öffentlich lesbar.** `USING (true)` + Supabase-Default-Grants → `GET /rest/v1/profiles?select=email` liefert jedem anonymen Besucher alle Nutzer-E-Mails. Für ein deutsches Produkt DSGVO-relevant | **HOCH** | mittel | Spalten-GRANTs statt Policy-Akrobatik (RLS ist zeilen-, nicht spaltenbasiert):<br>`revoke select on public.profiles from anon, authenticated;`<br>`grant select (id, display_name, slug, avatar_url, is_approved, role, created_at, updated_at) on public.profiles to anon, authenticated;`<br>Für das Admin-Panel eine `SECURITY DEFINER`-RPC `public.admin_list_profiles()` mit `if not private.is_admin() then raise exception 'forbidden' end if`, und `src/app/admin/page.tsx` + `src/components/admin-user-list.tsx` darauf umstellen (~30 Zeilen). PostgREST respektiert Spalten-Privilegien |
| **R2** | `import_ref text` + `create unique index … on public.restaurants (tastebook_id, import_ref) where import_ref is not null` | mittel | 2 Zeilen | **Jetzt aufnehmen.** Phase 4 braucht genau das für Idempotenz („Ein zweiter Import-Lauf ändert weder Anzahl noch Inhalt", Erfolgskriterium 5 dort). Zwei Zeilen jetzt vs. eine Extra-Migration später |
| **R3** | `phone text` fehlt | mittel | 1 Zeile | **Jetzt aufnehmen.** ADDR-01 (Phase 2) verlangt wörtlich „ggf. Website/Telefon werden vorausgefüllt". `website` existiert, `phone` nicht |
| **R4** | Reservierte Slugs (`/admin`, `/dashboard`, `/login`, `/signup`) | mittel | in §4 enthalten | Statische Next.js-Segmente gewinnen gegen `/[slug]`. Wer sich `admin` als Slug nimmt, hat ein unerreichbares Tastebook. Liste ist bereits im Trigger (§4.3) |
| **R5** | `cuisine_categories`-INSERT für jeden Eingeloggten offen | mittel | 4 Zeilen | In §3.4 bereits eingearbeitet: `is_approved_owner()` + case-insensitive Unique-Indizes |
| **R6** | Bucket ohne `file_size_limit` / `allowed_mime_types` | mittel | in §5.2 enthalten | Serverseitig erzwungen, im Gegensatz zu `accept="image/*"` |
| **R7** | `website` / `google_maps_url` werden ungeprüft in `href` gerendert (`[slug]/restaurant/[id]/page.tsx:159-183`) → `javascript:`-URI | niedrig-mittel | 2 Zeilen | `check (website is null or website ~* '^https?://')`, dito `google_maps_url`. DB-seitig, keine App-Änderung |
| **R9** | `console.log("[LOGIN CLIENT] Result:", …)` in `src/app/login/page.tsx:19` geht mit dem Go-Live live | kosmetisch | 1 Zeile | Löschen |
| **R10** | `package.json` heißt `tastebook-temp`, README ist `create-next-app`-Boilerplate | kosmetisch | klein | Umbenennen; README braucht ohnehin das lokale Setup für DEPL-04 |

---

## §11 Deployment-Runbook

**Zwei getrennte Credentials, die gern verwechselt werden:**
- **Management-API-Access-Token** (`supabase login` oder `SUPABASE_ACCESS_TOKEN`) → `link`, `db query`, `db advisors`, `gen types --linked`
- **Datenbank-Passwort** (bei Projekterstellung gesetzt; `SUPABASE_DB_PASSWORD`) → `db push`, `migration list`

| # | Schritt | Wer | Befehl / Aktion | Verifikation |
|---|---------|-----|-----------------|--------------|
| 1 | Supabase-Konto + Projekt anlegen | **USER** | supabase.com → New Project. **Region `eu-central-1` (Frankfurt)** (deutsches Publikum, DSGVO). DB-Passwort sicher speichern | Projekt-Ref notiert |
| 2 | **Asymmetrische JWT-Signaturschlüssel aktivieren** | **USER** | Dashboard → Auth → JWT Keys → Migrate/Rotate | §8.2. Keine Downtime |
| 3 | **„Confirm email" deaktivieren** (R8) | **USER** | Dashboard → Auth → Providers → Email → Confirm email = off | **Ohne diesen Schritt scheitert Erfolgskriterium 1** |
| 4 | URL + Publishable Key kopieren | **USER** | Dashboard → Project Settings → API Keys | Key beginnt mit `sb_publishable_` |
| 5 | CLI installieren | auto | `npm i -D supabase@^2.111` | `npx supabase --version` → `2.111.0` |
| 6 | Projekt initialisieren | auto | `npx supabase init` | `supabase/config.toml` existiert (heute nicht vorhanden!) |
| 7 | Login + Link | halbautomatisch | `npx supabase login` (Browser); `npx supabase link --project-ref <ref>` | `supabase projects list` zeigt ● beim Projekt |
| 8 | Migration schreiben | auto | `git rm supabase/migrations/001_initial_schema.sql`; neue Datei `supabase/migrations/20260807000000_initial_schema.sql` | Nur **eine** Datei im Verzeichnis |
| 9 | Trockenlauf | auto | `npx supabase db push --linked --dry-run` | Ausgabe listet **genau die neue Datei**. Kein `Skipping migration` |
| 10 | Push | auto | `npx supabase db push --linked` | siehe Verifikationsblock unten |
| 11 | Typen generieren | auto | `npm run db:types` | `src/types/database.types.ts` enthält `rating_overall: number \| null`; `src/types/database.ts` gelöscht |
| 12 | Client-Wiring + Env-Modul + Null-Fixes | auto | §7, §8, §9 | `npm run typecheck` und `npm run lint` grün |
| 13 | Lokaler Build | auto | `.env.local` anlegen; `npm run build` | Build grün. Gegenprobe: eine Variable entfernen → **benannter** Fehler aus §9 |
| 14 | Vercel-Konto | **USER** | vercel.com → Sign up | — |
| 15 | Projekt verknüpfen | halbautomatisch | `vercel login`; `vercel link --project tastebook --yes` | `.vercel/project.json` existiert (ist gitignored) |
| 16 | Env-Vars setzen — **alle drei Umgebungen** | auto | 6 Aufrufe:<br>`vercel env add NEXT_PUBLIC_SUPABASE_URL production --value "<url>" --yes`<br>… `preview`, `development` · dasselbe für `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | `vercel env ls` zeigt 6 Einträge. Nur Production zu setzen bricht jeden Preview-Branch |
| 17 | Deploy | auto | `vercel deploy --prod --yes` | URL wird ausgegeben |
| 18 | Bundle-Check | auto | `grep -ro "supabase\.co" .next/static \| sort -u` | **Nur** die neue Projekt-Ref. Kein `sb_secret_`, kein `service_role` |
| 19 | Smoke-Test | halbautomatisch | §12 | alle Punkte grün |

**Kein `vercel.json`, kein `vercel.ts`** (LOCKED). Vercel erlaubt ohnehin nur eines von beiden, und diese App ist Zero-Config-Next.js.

### Verifikationsblock zu Schritt 10 — „ist die Migration wirklich angewendet?"

Weil der Silent-Skip in dieser CLI-Version nicht existiert (§0 K-1), muss **positiv** geprüft werden. Vier unabhängige Signale:

```bash
# 1) Migrationshistorie: Zeitstempel muss in BEIDEN Spalten stehen
npx supabase migration list --linked
#    -> Local: 20260807000000  |  Remote: 20260807000000

# 2) Seed-Daten (der ehrlichste Beweis, dass SQL wirklich lief)
npx supabase db query --linked \
  "select (select count(*) from public.cuisine_categories) as cuisines,
          (select count(*) from public.style_categories)   as styles,
          (select count(*) from public.tags)               as tags,
          (select count(*) from storage.buckets where id='restaurant-images') as bucket"
#    -> 40 | 6 | 5 | 1

# 3) Struktur: Helper + Grants + RLS
npx supabase db query --linked \
  "select count(*) filter (where prosecdef and proconfig is not null) as pinned_definers
     from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private';
   select count(*) from pg_tables where schemaname='public' and rowsecurity;
   select has_schema_privilege('authenticated','private','usage') as auth_has_private,
          has_schema_privilege('anon','private','usage')          as anon_has_private"
#    -> 5 | 9 | true | false

# 4) Supabase-Advisor als CI-taugliches Gate
npx supabase db advisors --linked --type security --level warn --fail-on error
```

`supabase db advisors` Flags: `--db-url`, `--linked`, `--local`, `--type all|security|performance`, `--level info|warn|error`, `--fail-on none|info|warn|error`. `[VERIFIED: CLI-Binary 2.111.0]`

⚠️ **Erwartete, korrekte WARN-Meldungen** (deshalb `--fail-on error`, nicht `warn`): Der Performance-Advisor meldet `multiple_permissive_policies` für `public.restaurants` (SELECT) — das ist die BROW-08-Konstruktion aus §3.3 und beabsichtigt. Diese Erwartung im Plan festhalten, sonst „repariert" jemand die Lösung weg.

---

## §12 Validation Architecture

> `workflow.nyquist_validation: true` in `.planning/config.json` → dieser Abschnitt ist verbindlich.

### Test Framework

| Property | Value |
|----------|-------|
| Framework (DB) | pgTAP über `supabase test db` (CLI 2.111.0) — **erfordert Docker**, siehe §6.1 |
| Framework (DB, Fallback) | `supabase db query --linked --file <datei>` + Prüfung auf `^not ok` — Docker-frei |
| Config file | keine — pgTAP wird von der CLI selbst an- und wieder abgeschaltet |
| Test dir | `supabase/tests/*.sql` (heute nicht vorhanden → Wave 0) |
| Framework (TypeScript) | **keins, und das ist richtig.** Phase 1 ist SQL + Konfiguration. Ein Vitest-Setup wäre Zeremonie ohne Testobjekt. Statische Gates: `tsc --noEmit`, `eslint`, `next build` |
| Quick run command | `npm run typecheck && npm run lint` |
| Full suite command | `npm run db:test && npm run typecheck && npm run lint && npm run build && npm run db:advisors` |

### Phase Requirements → Test Map

| Req | Verhalten | Typ | Automatisierter Befehl | Datei da? |
|-----|-----------|-----|------------------------|:---:|
| FOUND-01 | Migration ist wirklich angewendet | smoke | `npx supabase migration list --linked` + Seed-Zählung (§11) | ❌ Wave 0 (`scripts/verify-schema.sql`) |
| FOUND-02 | 3,7 abgelehnt, 3,5 angenommen | unit | `supabase test db --linked supabase/tests/010-schema.sql` | ❌ Wave 0 |
| FOUND-03 | NULL-Bewertung erlaubt | unit | dito | ❌ Wave 0 |
| FOUND-04 | Rekursion tot, Admin-CRUD läuft | integration | `… supabase/tests/020-rls-admin.sql` | ❌ Wave 0 |
| FOUND-05 | Kein nacktes `auth.uid()`, jede Policy mit `TO`, jeder Definer mit `search_path` | unit (statisch) | `… supabase/tests/060-hygiene.sql` **+** `npm run db:advisors` | ❌ Wave 0 |
| FOUND-06 | Fremder Ordner ist schreibgeschützt, eigener löschbar | integration | `… supabase/tests/040-storage.sql` | ❌ Wave 0 |
| FOUND-07 | Neue Spalten vorhanden und wertebereichsgeprüft | unit | `… supabase/tests/010-schema.sql` | ❌ Wave 0 |
| FOUND-08 | Drei gleiche Wunsch-Slugs → drei Konten | integration | `… supabase/tests/050-signup-slug.sql` | ❌ Wave 0 |
| FOUND-08 | **Zwei *gleichzeitige* Registrierungen** | e2e | `node --env-file=.env.local scripts/smoke-concurrent-signup.mts` | ❌ Wave 0 — pgTAP kann das prinzipiell nicht (eine Transaktion) |
| FOUND-09 | Join-Indizes existieren | unit | `… supabase/tests/010-schema.sql` | ❌ Wave 0 |
| FOUND-10 | Suite läuft und ist rot, wenn etwas kaputt ist | meta | `npm run db:test` | ❌ Wave 0 |
| DEPL-01 | Schema auf dem neuen Projekt | smoke | §11 Verifikationsblock | ❌ Wave 0 |
| DEPL-02 | App spricht mit Publishable Key | smoke | Deployte URL lädt Daten; `grep -r "ANON_KEY" src/` ist leer | ✅ (grep) |
| DEPL-03 | Öffentlich erreichbar | smoke | `curl -sS -o /dev/null -w '%{http_code}' <vercel-url>` → 200 | ✅ |
| DEPL-04 | Fehlende Variable → benannter Fehler | integration | `env -u NEXT_PUBLIC_SUPABASE_URL npm run build` → Exit ≠ 0, Meldung enthält `[tastebook]` und den Variablennamen | ❌ Wave 0 |
| DEPL-05 | Keine `any` mehr auf Query-Ergebnissen | static | `npm run typecheck` **und** `! grep -rn ": any\|as any\|any\[\]" src/app src/components` (Ausnahme: `catch`) | ✅ |
| BROW-08 | Archiviert: unsichtbar für Fremde, sichtbar für Besitzer | integration | `… supabase/tests/030-rls-archived.sql` | ❌ Wave 0 |
| BROW-08 | Direktlink im anonymen Browser | e2e/manuell | Privates Fenster → Detail-URL eines archivierten Restaurants → 404 | manuell |

### Sampling Rate

- **Pro Task-Commit:** `npm run typecheck && npm run lint` (< 15 s)
- **Pro Wave-Merge:** `npm run db:test && npm run build`
- **Phase-Gate vor `/gsd:verify-work`:** komplette Suite + `npm run db:advisors --fail-on error` + der manuelle End-to-End-Durchlauf unten

### Wave 0 Gaps

- [ ] **Entscheidung Docker ja/nein** (§6.1) — blockiert alle pgTAP-Tasks. `checkpoint:human-verify`, so früh wie möglich
- [ ] `supabase/tests/010-schema.sql` — FOUND-01/02/03/07/09
- [ ] `supabase/tests/020-rls-admin.sql` — FOUND-04
- [ ] `supabase/tests/030-rls-archived.sql` — BROW-08
- [ ] `supabase/tests/040-storage.sql` — FOUND-06
- [ ] `supabase/tests/050-signup-slug.sql` — FOUND-08
- [ ] `supabase/tests/060-hygiene.sql` — FOUND-05
- [ ] `supabase/tests/_helpers.sql` — `pg_temp.act_as` / `act_as_anon` / `make_user` (§6.3), per `\i` oder Copy-Paste in jede Datei (pg_prove teilt keinen Zustand zwischen Dateien)
- [ ] `scripts/verify-schema.sql` — Verifikationsblock aus §11 als Datei
- [ ] `scripts/smoke-concurrent-signup.mts` — zwei parallele `signUp()` mit identischem Slug (Node 24 führt `.mts` nativ aus, `--env-file` inklusive; `.ts` scheitert ohne `"type":"module"`)
- [ ] npm-Skripte: `db:types`, `db:push`, `db:test`, `db:advisors`, `typecheck`, `smoke`
- [ ] `"engines": { "node": ">=22.18" }` + `.nvmrc` (Repo pinnt heute nichts)

### End-to-End-Smoke-Test (Erfolgskriterium 1, auf der deployten URL)

1. Startseite lädt (leere Tastebook-Liste, kein Fehler)
2. `/signup` → Nutzer A → sofort einloggbar (Beweis, dass R8 erledigt ist)
3. `npm run smoke` → zwei parallele Registrierungen mit Wunsch-Slug `kollege` → **beide** Konten existieren, Slugs `kollege` und `kollege-2`
4. A zum Admin machen: `npx supabase db query --linked "update public.profiles set role='admin', is_approved=true where email='…'"`
5. `/admin` lädt **ohne** Rekursionsfehler; Nutzer B freigeben
6. Als B: Tastebook anlegen → Restaurant mit Bewertung **3,5** anlegen → Bild hochladen
7. `/kollege` zeigt das Restaurant, das Bild lädt
8. Restaurant archivieren → Detail-URL im privaten Fenster → **404**; als Besitzer → weiterhin sichtbar
9. Upload in fremden Ordner (per Devtools-Konsole gegen den Browser-Client) → **403**
10. `grep -ro "supabase\.co" .next/static | sort -u` → nur die neue Projekt-Ref

---

## Security Domain

### Applicable ASVS Categories

| ASVS | Gilt | Standardkontrolle in dieser Phase |
|------|------|-----------------------------------|
| V2 Authentication | ja | Supabase GoTrue (E-Mail/Passwort). Asymmetrische JWT-Signaturschlüssel aktivieren (§8.2). Bestätigungsmail bewusst aus, Zugang stattdessen über Admin-Freigabe (R8) |
| V3 Session Management | ja | `@supabase/ssr`-Cookies; `updateSession` in `src/proxy.ts` muss bleiben. Upgrade auf 0.12.4 setzt `Cache-Control: private, no-store` auf Auth-Antworten und verhindert CDN-Cross-User-Caching (§8.3) |
| V4 Access Control | **ja — Schwerpunkt** | Postgres-RLS ist die einzige echte Grenze. `private.*` SECURITY DEFINER + `TO`-Klauseln + `WITH CHECK` auf allen UPDATEs. Pfadgebundenes Storage. §3, §5 |
| V5 Input Validation | teilweise | DB-CHECKs: Bewertungsstufen, lat/lng-Bereiche, `osm_type`, Slug-Format, URL-Schema (R7). Anwendungsseitige zod-Validierung ist bewusst Phase 2 |
| V6 Cryptography | nein (nichts selbstgebaut) | Passwort-Hashing in GoTrue, TLS von Supabase/Vercel |
| V7 Error Handling / Logging | teilweise | Benannte Env-Fehler (§9). `console.log` in `login/page.tsx:19` entfernen (R9) |
| V8 Data Protection | **ja** | `profiles.email` ist heute für jeden anonymen Besucher lesbar (R1). Secret-Key niemals in Vercel, niemals `NEXT_PUBLIC_` |
| V12 Files & Resources | ja | `file_size_limit` + `allowed_mime_types` auf dem Bucket (serverseitig erzwungen), Pfadbindung, DELETE-Policy |

### Known Threat Patterns — Supabase/PostgREST/Next.js

| Muster | STRIDE | Standardgegenmaßnahme |
|--------|--------|----------------------|
| RLS-Rekursion → Denial of Service auf jedem `profiles`-Zugriff | Denial of Service | `SECURITY DEFINER`-Helper im `private`-Schema; statischer pgTAP-Guard gegen `profiles` in Policy-Bodies (§6.4) |
| `search_path`-Hijacking in `SECURITY DEFINER` | Elevation of Privilege | `SET search_path = ''` + vollqualifizierte Bezeichner; `db advisors`-Gate |
| Permissive Policy als vermeintliche Einschränkung („noch eine Policy dazu") | Information Disclosure | Formel `(P1 OR P2) AND R1 …`; die permissive Policy wird **umgeschrieben** (§3.3) |
| Pfadloses Storage-Write → fremde Bilder überschreiben | Tampering | `(storage.foldername(name))[1]` gegen eigene `tastebook_id` |
| PII-Dump über PostgREST (`?select=email`) | Information Disclosure | Spalten-GRANTs; RLS kann Spalten nicht filtern (R1) |
| `javascript:`-URI in `website`/`google_maps_url` → Stored XSS über `href` | Tampering | CHECK auf `^https?://` (R7) |
| Publishable/Secret-Key-Verwechslung im Client-Bundle | Information Disclosure | Nur `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in Vercel; Bundle-Grep als Gate (§11 Schritt 18) |
| Taxonomie-Vandalismus durch unfreigegebene Nutzer | Tampering | INSERT-Policy auf `is_approved_owner()` (R5) |
| Vercel-Preview ohne Env-Vars → kaputte Preview-Deployments | Availability | Env-Vars in **allen drei** Umgebungen (§11 Schritt 16) |
| Migration-Drift durch Dashboard-SQL-Editor | Integrity | LOCKED: nur additive Migrationen. `supabase db diff` als gelegentliche Gegenprobe |

---

## Standard Stack

### Core

| Library | Version | Zweck | Warum Standard |
|---------|---------|-------|----------------|
| `supabase` (CLI) | 2.111.0 | Migrationen, Typgenerierung, pgTAP, Advisors | Einziger unterstützter Weg für `gen types`/`db push`. **Als devDependency**, damit die Version im Lockfile steht — globale/brew-Installationen driften zwischen Maschinen |
| `@supabase/ssr` | 0.12.4 (von 0.9.0) | SSR-Cookie-Brücke | `setAll(cookies, headers)` verhindert CDN-Caching authentifizierter Antworten (§8.3) |
| `@supabase/supabase-js` | 2.112.2 (von 2.99.1) | DB/Auth/Storage-Client | Von `@supabase/ssr@0.12.4` als Peer `^2.111.0` gefordert — nicht optional, wenn ssr steigt |
| PostgreSQL `numeric(2,1)` | — | Halbstern-Speicherung | Exakt dezimal; `postgres-meta` mappt `numeric` → TS `number`. **Keine `CREATE DOMAIN`** (§1.4) |
| pgTAP | von der CLI verwaltet | Datenbanktests | `create extension … with schema extensions` macht die CLI selbst |
| Node.js | ≥ 22.18 (lokal 24.16.0) | Runtime | Repo pinnt heute nichts — `engines` + `.nvmrc` ergänzen |

### Supporting

| Library | Version | Zweck | Wann |
|---------|---------|-------|------|
| `vercel` (CLI) | 58.7.1 (lokal 54.16.0) | `link`, `env add`, `deploy --prod` | Deployment. Die installierte 54.16.0 kann alles Nötige (verifiziert); Update optional |
| OrbStack / Docker Desktop | aktuell | `supabase test db`, `supabase start` | Nur bei Option A in §6.1. **USER-Installation** |

### Alternatives Considered

| Statt | Möglich wäre | Abwägung |
|-------|--------------|----------|
| `numeric(2,1)` + inline CHECK | `CREATE DOMAIN star_rating` | **Abgelehnt.** `gen types` bildet Domains als `unknown` ab → bricht DEPL-05 |
| Zwei permissive SELECT-Policies | `AS RESTRICTIVE`-Policy | **Abgelehnt.** Würde für jede Rolle mit-ausgewertet und müsste die Owner-Ausnahme selbst tragen → `private.*`-Aufrufe auch für anon |
| `private`-Schema | `public.is_admin()` | **Abgelehnt.** `public` ist exposed → `POST /rest/v1/rpc/is_admin` für jeden. Supabase-Doku rät explizit ab |
| Eigene `pg_temp`-Testhelfer | `basejump-supabase_test_helpers` | Basejump braucht `pg_tle` + `http` + `dbdev` für sechs Funktionen. Eigene Helfer sind 30 Zeilen und ohne Zusatzabhängigkeit |
| `db push` + `db query`-Verifikation | Lokaler Stack via `supabase start` | Wäre **besser** — aber Docker fehlt. Deshalb §6.1 Option A als Empfehlung |
| `supabase test db` (Docker) | `supabase db query --file` + `^not ok`-Grep | Funktional gleichwertig, kein pg_prove-Harness. Der dokumentierte Fallback |
| Publishable Key manuell setzen | Vercel↔Supabase-Marketplace-Integration | LOCKED gegen die Integration (Billing/Ownership) |
| `getUser()` im Proxy | `getClaims()` | `getClaims()` ist verfügbar (auch in 2.99.1) und schneller — aber nur mit asymmetrischen Signaturschlüsseln. §8.2 |

**Installation:**

```bash
npm i -D supabase@^2.111
npm i @supabase/ssr@^0.12.4 @supabase/supabase-js@^2.112
```

---

## Package Legitimacy Audit

Ausgeführt mit slopcheck 0.6.1 am 2026-08-07:

| Package | Registry | Alter | Downloads/Woche | Source Repo | slopcheck | Disposition |
|---------|----------|-------|-----------------|-------------|-----------|-------------|
| `supabase` | npm | seit 2020-11-19 (5 J.) | 3.301.750 | github.com/supabase/cli | **[OK]** | Approved |
| `@supabase/ssr` | npm | seit 2023-09-06 (3 J.) | 6.644.209 | github.com/supabase/ssr | **[OK]** | Approved |
| `@supabase/supabase-js` | npm | seit 2020-01-17 (6 J.) | 25.987.053 | github.com/supabase/supabase-js | **[OK]** | Approved |

**Wegen `[SLOP]` entfernt:** keine
**Als `[SUS]` markiert:** keine

Postinstall-Prüfung: `npm view <pkg> scripts` — **keines** der drei Pakete hat ein `postinstall`-Skript. `supabase` liefert die Binary über optionale Plattform-Pakete (`@supabase/cli-darwin-arm64` etc.) statt über einen Download-Hook. `[VERIFIED: npm registry + entpackte Tarballs]`

Alle drei sind bereits (bzw. in älteren Versionen) im Projekt und stammen aus der offiziellen Supabase-Organisation, die in der Supabase-Dokumentation namentlich genannt wird.

---

## Don't Hand-Roll

| Problem | Nicht bauen | Stattdessen | Warum |
|---------|-------------|-------------|-------|
| Rollenprüfung in Policies | Inline-`EXISTS` auf `profiles` | `private.is_admin()` SECURITY DEFINER | Genau dieses Inline-`EXISTS` ist der Rekursionsblocker des Projekts |
| Slug-Eindeutigkeit | Vorprüfung in der Server Action | Trigger mit `EXCEPTION WHEN unique_violation` | Jede Prüfung außerhalb der schreibenden Transaktion ist TOCTOU |
| Bild-Pfadprüfung | Client-seitige Pfadkonstruktion allein | `(storage.foldername(name))[1]` in der Policy | Der Client bestimmt den Pfad; ohne Policy ist die Konvention eine Bitte |
| Datenbanktypen | `src/types/database.ts` von Hand | `supabase gen types` | Die Handversion driftet bereits und ist die Wurzel der 27 `any`s |
| Halbschritt-Validierung | Regex/Parsing in der App | `CHECK (x IN (1,1.5,…,5))` | Import, API und UI schreiben alle in dieselbe Tabelle — nur die DB sieht alle drei |
| Slug-Normalisierung | Nur in TypeScript | `public.slugify()` **und** `src/lib/slug.ts`, wortgleich | Der Trigger normalisiert serverseitig; divergierende Regeln zeigen dem Nutzer etwas anderes, als er bekommt |
| Env-Var-Prüfung | `process.env[name]` in einer Schleife | Wörtliche `process.env.NEXT_PUBLIC_X`-Zugriffe | Next.js inlinet nur wörtliche Zugriffe; die Schleifenvariante meldet im Browser immer „fehlt" |
| RLS-Testrollen | Eigenes JWT-Bastelwerk | `set_config('request.jwt.claims', …, true)` + `set local role` | `auth.uid()` liest genau diesen GUC |
| MIME-/Größenprüfung | `accept="image/*"` | `allowed_mime_types` + `file_size_limit` auf dem Bucket | Das HTML-Attribut ist client-seitig und trivial umgehbar |
| Sicherheits-Lints | Eigene Checkliste | `supabase db advisors --fail-on error` | Kennt `function_search_path_mutable`, `rls_disabled_in_public`, `auth_rls_initplan` |

**Kerneinsicht:** In dieser Architektur ist die Datenbank die einzige Instanz, die *alle* Schreibpfade sieht — Browser-Client (heute), Server Actions (Phase 2) und Import-Skript (Phase 4). Jede Regel, die nicht in der Datenbank steht, gilt nur für den Pfad, für den sie geschrieben wurde.

---

## Common Pitfalls (spezifisch für diese Phase; ergänzt `.planning/research/PITFALLS.md`)

### P-1: `permission denied for schema private` sieht aus wie ein RLS-Bug
**Was passiert:** Policies scheinen zufällig zu scheitern; die Fehlermeldung nennt `42501` und das Schema, nicht die Policy.
**Warum:** Policy-Ausdrücke laufen mit den Rechten des abfragenden Nutzers; ein frisches Schema vergibt `USAGE` an niemanden (§0 K-3).
**Vermeiden:** `grant usage on schema private to authenticated;` + `grant execute on all functions in schema private to authenticated;` **im selben Migrationsabschnitt** wie die Funktionen.
**Frühwarnzeichen:** `select has_schema_privilege('authenticated','private','usage')` → `false`.

### P-2: `upsert: true` bricht, wenn man die Storage-SELECT-Policy „härtet"
**Was passiert:** Bild ersetzen scheitert, Anlegen funktioniert.
**Warum:** *„To allow overwriting files using the `upsert` functionality you will need to additionally grant `SELECT` and `UPDATE` permissions."*
**Vermeiden:** SELECT-Policy breit lassen (§5.3). Bei einem öffentlichen Bucket kostet das ohnehin nichts.
**Frühwarnzeichen:** Erst-Upload ok, zweiter Upload derselben Datei still fehlgeschlagen (`uploadImage` schluckt den Fehler, `restaurant-form.tsx:177`).

### P-3: `(storage.foldername(name))[1]::uuid` wirft 22P02 statt 403 zu liefern
**Was passiert:** Ein Upload nach `foo/bar.jpg` erzeugt einen Datenbankfehler statt einer sauberen Ablehnung.
**Vermeiden:** Textvergleich `t.id::text = p_folder` (§2.2). Der pgTAP-Test in §6.4 prüft explizit auf `42501` statt `22P02`.

### P-4: RLS-Denial bei UPDATE/DELETE wirft keinen Fehler
**Was passiert:** Ein Test mit `throws_ok` bleibt grün, obwohl die Policy nichts blockt.
**Warum:** Eine fehlschlagende `USING`-Klausel bei UPDATE/DELETE lässt die Zeile einfach nicht matchen — **0 betroffene Zeilen, kein Fehler**. Nur `WITH CHECK` wirft `42501`.
**Vermeiden:** Für UPDATE/DELETE die betroffene Zeilenzahl assertieren, nicht auf Exceptions warten. In §6.4 so formuliert.

### P-5: `supabase gen types` mit `>` leert die Datei bei einem Fehlschlag
**Was passiert:** `db:types` scheitert (Token abgelaufen), `src/types/database.types.ts` ist 0 Bytes, der nächste Build wirft hunderte kryptische TS-Fehler.
**Vermeiden:** Temp-Datei + `mv` (§7.1).

### P-6: Vercel-Env nur für Production gesetzt
**Was passiert:** Production läuft, jeder Preview-Branch ist kaputt (oder umgekehrt). `NEXT_PUBLIC_*` ist fest im Build eingebacken — eine Dashboard-Änderung wirkt erst nach einem Redeploy.
**Vermeiden:** Sechs `vercel env add`-Aufrufe (2 Variablen × 3 Umgebungen) **vor** dem ersten Deploy; nach jeder Änderung neu deployen.

### P-7: Die neuen NULL-Bewertungen brechen den Build an vier Stellen
**Was passiert:** `tsc` meldet TS2365/TS2322 in Dateien, die niemand angefasst hat.
**Warum:** FOUND-03 + typisierter Client = `number | null` in Rechen- und Anzeigepfaden.
**Vermeiden:** §7.3 als Task-Liste einplanen. **Niemals `?? 0`** — das ist genau der Durchschnittsfehler, den RATE-05 verbietet.

### P-8: pgTAP-Tests gegen das Produktionsprojekt hinterlassen Testnutzer
**Was passiert:** `auth.users` füllt sich mit `a@x.de`, `b@x.de` …
**Vermeiden:** Jede Testdatei ist `begin; … rollback;` (pgTAP-Konvention und Vorlage von `supabase test new`). Bei Option A (lokaler Docker-Stack) stellt sich die Frage gar nicht.

### P-9: Der Advisor meldet erwartete Warnungen und jemand „repariert" die Lösung weg
**Was passiert:** `multiple_permissive_policies` auf `public.restaurants` (SELECT) ist die BROW-08-Konstruktion, nicht ein Fehler.
**Vermeiden:** Gate auf `--fail-on error`, erwartete WARNs im Plan namentlich festhalten.

---

## Code Examples

### Client-Factory nach dem Umbau

```ts
// src/lib/supabase/client.ts
import { createBrowserClient } from "@supabase/ssr";
import type { Database } from "@/types/database.types";
import { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY } from "@/lib/env";

export function createClient() {
  return createBrowserClient<Database>(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);
}
```

### `updateSession` mit Cache-Header-Weitergabe (nach dem ssr-Upgrade)

```ts
// src/lib/supabase/middleware.ts  — Quelle: @supabase/ssr 0.12.4 types.d.ts JSDoc
import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import type { Database } from "@/types/database.types";
import { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY } from "@/lib/env";

export async function updateSession(request: NextRequest) {
  let supabaseResponse = NextResponse.next({ request });

  const supabase = createServerClient<Database>(
    SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet, headers) {
          cookiesToSet.forEach(({ name, value }) =>
            request.cookies.set(name, value)
          );
          supabaseResponse = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options)
          );
          // Verhindert, dass ein CDN eine Antwort mit fremdem Session-Cookie cacht.
          Object.entries(headers).forEach(([key, value]) =>
            supabaseResponse.headers.set(key, value)
          );
        },
      },
    }
  );

  // getClaims() verifiziert das JWT lokal gegen die gecachte JWKS,
  // sofern das Projekt asymmetrische Signaturschluessel nutzt (§8.2).
  await supabase.auth.getClaims();

  return supabaseResponse;
}
```

⚠️ Zwischen `createServerClient(...)` und dem Auth-Aufruf darf **kein** Code stehen und `supabaseResponse` muss unverändert zurückgegeben werden — Supabase warnt ausdrücklich, dass beides zu zufälligen Logouts führt.

### Null-sicherer Durchschnitt (Phase-1-Minimum, RATE-05-konform)

```ts
// src/app/[slug]/page.tsx  — ersetzt Zeile 92-98
const rated = filtered.filter(
  (r): r is typeof r & { rating_overall: number } => r.rating_overall !== null
);
const filteredAvg =
  rated.length > 0
    ? (rated.reduce((sum, r) => sum + r.rating_overall, 0) / rated.length)
        .toFixed(1)
        .replace(".", ",")
    : "–";
```

### pgTAP: Archiv-Sichtbarkeit (Kern von BROW-08)

```sql
-- supabase/tests/030-rls-archived.sql (Auszug)
begin;
select plan(6);

-- … Helper + Setup (owner, stranger, admin, tastebook, 2 restaurants) …

select pg_temp.act_as_anon();
select results_eq(
  $$select count(*) from public.restaurants$$, array[1::bigint],
  'anonym sieht nur das nicht-archivierte Restaurant');
select lives_ok(
  $$select count(*) from public.restaurants$$,
  'anonym braucht keinen Zugriff auf das private-Schema');

select pg_temp.act_as(pg_temp.uid('stranger'));
select is_empty(
  format($$select 1 from public.restaurants where id = %L$$, pg_temp.rid('archived')),
  'fremder eingeloggter Nutzer sieht das archivierte Restaurant nicht');

select pg_temp.act_as(pg_temp.uid('owner'));
select isnt_empty(
  format($$select 1 from public.restaurants where id = %L$$, pg_temp.rid('archived')),
  'der Besitzer sieht sein archiviertes Restaurant');

select pg_temp.act_as(pg_temp.uid('admin'));
select isnt_empty(
  format($$select 1 from public.restaurants where id = %L$$, pg_temp.rid('archived')),
  'der Admin sieht das archivierte Restaurant');

select results_eq(
  $$select count(*) from pg_policies
    where schemaname='public' and tablename='restaurants' and cmd='SELECT'$$,
  array[2::bigint],
  'genau zwei permissive SELECT-Policies auf restaurants (kein USING(true) mehr)');

select * from finish();
rollback;
```

---

## State of the Art

| Alter Ansatz | Heutiger Ansatz | Seit | Bedeutung hier |
|--------------|-----------------|------|----------------|
| `anon` / `service_role` JWT-Keys | `sb_publishable_…` / `sb_secret_…` | Nov 2025 für neue Projekte, Legacy-Löschung „Late 2026, TBC" | DEPL-02 ist ein harter Blocker, kein Nice-to-have |
| Symmetrisches HS256-JWT | Asymmetrische Signaturschlüssel (ES256/RS256) | 2025 | Macht `getClaims()` erst lokal verifizierbar; Supabase nennt HS256 *„Not recommended for production"* |
| `getUser()` überall | `getClaims()` in Middleware/Proxy, `getUser()` in der DAL | 2025/2026 | Ein Roundtrip weniger pro Request |
| `postgres` besitzt `auth`/`storage`/`realtime` | Nur RLS-Policies und Trigger erlaubt | 21. Apr 2025 | Kein `ALTER TABLE storage.objects`; `INSERT INTO storage.buckets` bleibt erlaubt |
| Buckets nur per SQL/Dashboard | Zusätzlich `[storage.buckets.<name>]` in `config.toml` + `supabase seed buckets` / `config push` | CLI v2 „Config as Code" | Für eine einzelne Migration bleibt SQL einfacher |
| `middleware.ts` | `proxy.ts` (Node.js-Runtime) | Next.js 16 | Bereits korrekt umgesetzt (`src/proxy.ts`) |
| `setAll(cookies)` | `setAll(cookies, headers)` | `@supabase/ssr` 0.12 | Verhindert CDN-Caching von Auth-Antworten |
| `supabase gen types typescript --linked` | `supabase gen types --lang typescript --linked` | CLI 2.x | Positional wird weiterhin akzeptiert (verifiziert) |

**Veraltet / nicht mehr nutzen:**
- `NEXT_PUBLIC_SUPABASE_ANON_KEY` — existiert auf neuen Projekten nicht
- `@supabase/auth-helpers-nextjs` — durch `@supabase/ssr` ersetzt (im Repo nicht vorhanden ✓)
- `get`/`set`/`remove`-Cookie-Methoden — deprecated, nur `getAll`/`setAll`
- `ALTER TABLE storage.objects …` in Migrationen

---

## Assumptions Log

| # | Behauptung | Abschnitt | Risiko, falls falsch |
|---|-----------|-----------|----------------------|
| A1 | Die exakte NOT-NULL-Spaltenmenge für `insert into auth.users` in den pgTAP-Helfern (GoTrue-versionsabhängig) | §6.3 | Erster Testlauf scheitert mit einer eindeutigen NOT-NULL-Meldung; Spalte ergänzen. Minuten, kein Risiko |
| A2 | Die Regex-Form, in der `pg_get_expr` `(select auth.uid())` in `pg_policies.qual` rendert | §6.4 (`060-hygiene.sql`) | Der statische Guard-Test wird falsch-positiv/negativ. Beim ersten Lauf `select qual from pg_policies` lesen und anpassen |
| A3 | `numeric(9,6)` ist die richtige Wahl für lat/lng (statt `double precision` oder PostGIS) | §1.5 | Ein späterer PostGIS-Umstieg (Kartenansicht, v2) braucht eine additive Migration. Beide Typen konvertieren verlustfrei nach `geography` |
| A4 | `supabase db query --linked` verarbeitet mehrteilige `begin; … rollback;`-Skripte (Fallback-Pfad in §6.1 Option B) | §6.1 | Falls nicht: Option A (Docker) oder direkte Verbindung via `--db-url` mit `psql` (`brew install libpq`). Beim ersten Lauf mit einer einzigen Testdatei prüfen |
| A5 | Ein `image/heic`-Ausschluss ist die richtige Voreinstellung für iPhone-Uploads | §5.2 | Nutzer bekommen bei HEIC einen Upload-Fehler statt einer stillen Ablage. Als bewusstes UX-Thema in Phase 2/5 |
| A6 | Die Empfehlung, `google_maps_url` **nicht** umzubenennen | §1.5 | Der Name bleibt bis Phase 2 irreführend. Reine Kosmetik, additiv jederzeit nachholbar |

---

## Open Questions (RESOLVED)

1. **Wird Docker installiert? (blockiert FOUND-10)**
   - Bekannt: `supabase test db` startet in **jedem** Modus `supabase/pg_prove:3.36` per `docker run`; Docker fehlt auf dieser Maschine.
   - Unklar: ob der User Docker installieren will.
   - Empfehlung: **`checkpoint:human-verify` ganz früh in der Phase.** Option A (OrbStack, ~10 min) schaltet zusätzlich `supabase start`/`db reset` frei — also den lokalen Probelauf der Migration *vor* dem einmaligen `db push`. Option B (`supabase db query --file`) ist der belegte Fallback.

2. **Wird `profiles.email` in dieser Phase geschützt? (R1)**
   - Bekannt: `USING (true)` + Supabase-Default-Grants → jeder anonyme Besucher kann alle E-Mail-Adressen auslesen.
   - Unklar: ob der User das jetzt oder später will; der Fix berührt zwei App-Dateien.
   - Empfehlung: **jetzt**, mit Spalten-GRANTs + Admin-RPC. Die Phase heißt „gehärtete Zugriffsregeln" und geht öffentlich live. Aber es ist eine Scope-Entscheidung, keine Recherche-Entscheidung — vorlegen.

3. **Was passiert mit `restaurant-form.tsx:116-128` (`|| 3`)?**
   - Bekannt: Sobald Bewertungen NULL sein dürfen, erfindet das Bearbeiten eine 3.
   - Unklar: ob Phase 1 das schon anfasst oder Phase 2.
   - Empfehlung: **notieren, nicht fixen.** Phase 1 hat keine Importdaten; Phase 2 baut das Formular ohnehin um. Aber es **muss** vor Phase 4 erledigt sein — als Phase-2-Voraussetzung eintragen.

4. **Wird `@supabase/ssr` in dieser Phase auf 0.12.4 gehoben?**
   - Bekannt: Zwingt `supabase-js` auf ≥2.111.0 mit; bringt den Cache-Header-Schutz (§8.3).
   - Unklar: Risikobudget der Go-Live-Phase.
   - Empfehlung: **ja, als eigener früher Task** mit `npm run build` als Gate, nicht vermischt mit der Migration. Wenn nein: `getClaims()` funktioniert trotzdem (bereits in 2.99.1 vorhanden), nur der Header-Schutz fehlt.

---

## Environment Availability

| Dependency | Gebraucht für | Vorhanden | Version | Fallback |
|------------|--------------|:---:|---------|----------|
| Node.js | Alles | ✅ | 24.16.0 | — |
| npm | Alles | ✅ | 11.16.0 | — |
| Supabase CLI | Migration, Typen, Tests | ⚠️ nicht installiert | — | `npm i -D supabase@^2.111` (verifiziert lauffähig, macOS arm64) |
| **Docker** | **`supabase test db`, `supabase start`, `db reset`, `db advisors --local`** | ❌ | — | `supabase db query --linked --file` (§6.1 Option B) |
| Vercel CLI | Deployment | ✅ | 54.16.0 (aktuell wäre 58.7.1) | ausreichend — `env add --value --yes`, `link --project --yes`, `deploy --prod --yes` verifiziert |
| `psql` / `libpq` | optionaler direkter DB-Zugang | ❌ | — | `supabase db query` deckt alles ab; sonst `brew install libpq` |
| Python 3 | — | ✅ | 3.14.5 | erst Phase 4 relevant |
| slopcheck | Paketprüfung | ✅ | 0.6.1 | — |
| gh CLI | Primärquellenzugriff (Recherche) | ✅ | — | — |
| Supabase-Konto/-Projekt | DEPL-01 | ❌ | — | **kein Fallback — USER-Aktion** |
| Vercel-Konto/-Projekt | DEPL-03 | ❌ | — | **kein Fallback — USER-Aktion** |

**Fehlende Abhängigkeiten ohne Fallback (blockieren den Phasenabschluss):**
- Supabase-Konto + Projekt (USER) — bereits in `ROADMAP.md` als externer Blocker geführt
- Vercel-Konto + Projekt (USER) — dito

**Fehlende Abhängigkeiten mit Fallback:**
- Supabase CLI → als devDependency installieren (Teil des Plans)
- Docker → `supabase db query --file`-Pfad für pgTAP; **Empfehlung ist trotzdem, Docker zu installieren** (§6.1)
- `psql` → durch `supabase db query` ersetzt

---

## Sources

### Primary (HIGH confidence)

**Direkt gelesener Quellcode / ausgelieferte Artefakte**
- `node_modules/@supabase/cli-darwin-arm64/bin/supabase` (CLI 2.111.0) — Migrations-Regex `^([0-9]+)_(.*)\.sql$`, `pg_prove:3.36`-Docker-Image, Flags von `db query` / `db advisors`, Config-Schlüssel `[auth.email] enable_confirmations`
- `apps/cli-go/internal/db/test/test.go`, `pkg/migration/file.go`, `pkg/migration/list.go`, `internal/migration/up/up.go`, `internal/db/push/push.go` (github.com/supabase/cli)
- `apps/cli/docs/go-cli-porting-status.md` — *„runs `supabase/pg_prove:3.36` via `docker run`"*
- `@supabase/ssr@0.12.4` — `createBrowserClient.d.ts`, `createServerClient.d.ts`, `types.d.ts` (`SetAllCookies`-Header-Doku), `package.json` (Peer `^2.111.0`)
- `@supabase/auth-js@2.99.1` und `@2.112.2` — `GoTrueClient.d.ts`, `getClaims()`-Signatur und -Verhalten
- github.com/orgs/supabase/discussions/34270 (Volltext via `gh api graphql`) — was `postgres` in `auth`/`storage`/`realtime` darf
- github.com/orgs/supabase/discussions/29260 (Volltext via `gh api graphql`) — API-Key-Zeitplan

**Offizielle Dokumentation**
- postgresql.org/docs/current/sql-createpolicy.html — Rechtekontext von Policy-Ausdrücken, PERMISSIVE/RESTRICTIVE-Formel
- supabase.com/docs/guides/database/postgres/row-level-security — `private`-Schema, `(select auth.uid())`, `TO`-Klauseln
- supabase.com/docs/guides/storage/security/access-control — `storage.foldername()`, Upsert braucht SELECT+UPDATE, öffentliche Buckets
- supabase.com/docs/guides/storage/quickstart — `insert into storage.buckets`
- supabase.com/docs/guides/auth/server-side/nextjs + .../ai-prompts/nextjs-supabase-auth — `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `getClaims()`
- supabase.com/docs/guides/auth/auth-smtp + .../auth/rate-limits — Team-only-Zustellung, 2 Mails/Stunde
- supabase.com/docs/guides/auth/signing-keys — HS256 *„Not recommended for production"*
- supabase.com/docs/reference/cli/supabase-test-db, .../supabase-gen-types
- supabase.com/docs/guides/local-development/testing/pgtap-extended
- supabase.com/docs/guides/troubleshooting/do-i-need-to-expose-security-definer-functions-…
- nextjs.org/docs/app/guides/environment-variables (v16.3.0) — Inlining, „dynamic lookups will not be inlined"

**Lokal ausgeführte Verifikationen (macOS arm64, 2026-08-07)**
- `supabase --version` → 2.111.0; `gen types` in Positional- und Flag-Form; `test db --help`; `db query` (Stdin/`--file`); `db advisors` scheitert ohne Docker
- `docker`/Docker Desktop/OrbStack/Colima/podman → nicht vorhanden
- `vercel --version` → 54.16.0; `env add`/`link`/`deploy`-Flags
- `slopcheck install supabase @supabase/ssr @supabase/supabase-js` → 3× `[OK]`
- Repo-Greps: 27 `any` in 7 Dateien, Rating-Nutzungsstellen, Upload-Pfadkonvention, Top-Level-Routen

### Secondary (MEDIUM confidence)
- github.com/supabase/postgres-meta Issues #833/#581 — Custom Domains → `unknown` in `gen types` (Issue-Berichte, nicht am Live-Schema nachgestellt)
- supabase.com/blog/cli-v2-config-as-code + supabase/cli#2413 — `[storage.buckets]` in `config.toml`

### Tertiary (LOW confidence — im Text nicht als Fakt verwendet)
- Diverse Community-Beiträge zu pgTAP-Impersonation ohne basejump; das Muster ist mit der `auth.uid()`-Definition konsistent, aber nicht gegen eine laufende Instanz geprüft (→ A1/A2)

### Vorrecherche (als gegeben behandelt, wo nicht in §0 korrigiert)
- `.planning/research/PITFALLS.md`, `STACK.md`, `ARCHITECTURE.md`
- `.planning/codebase/CONCERNS.md`, `STACK.md`, `ARCHITECTURE.md`, `CONVENTIONS.md`

---

## Metadata

**Confidence breakdown:**

| Bereich | Level | Grund |
|---------|-------|-------|
| Migrationsstruktur & Spaltentypen | **HIGH** | Bestehende Migration Zeile für Zeile gelesen; Typentscheidungen an Postgres-Doku und `postgres-meta`-Verhalten belegt |
| RLS-Policies & `private`-Grants | **HIGH** | PostgreSQL-Primärdoku beantwortet die zuvor offene Grant-Frage wörtlich; Policy-Kombinationsformel zitiert |
| Storage-Policies | **HIGH** | Supabase-Doku + Volltext der April-2025-Restriktion; Pfadkonvention im Repo verifiziert |
| Slug-Trigger | **HIGH** für die Subtransaktions-Semantik (plpgsql-Standard) · **MEDIUM** für die `constraint_name`-Diagnose bei Unique-**Constraints** (dokumentiert, nicht live nachgestellt) |
| CLI-Verhalten (push/list/query/advisors/test) | **HIGH** | Ausgelieferte Binary und Go-Quellcode gelesen; Befehle lokal ausgeführt |
| Schlüsselformat & `getClaims()` | **HIGH** | Volltext des Zeitplans + `.d.ts` der installierten Version |
| Env-Var-Inlining | **HIGH** | Next.js-16.3.0-Doku wörtlich |
| pgTAP-Testdetails | **MEDIUM** | Muster und Helferfunktionen sind Standard, aber ohne laufende Instanz nicht ausgeführt (→ A1, A2, A4) |
| Deployment-Runbook | **HIGH** für Befehle und Flags (lokal geprüft) · **MEDIUM** für Dashboard-Klickpfade (Supabase-UI ändert sich) |
| E-Mail-Bestätigungs-Blocker | **HIGH** | Zwei offizielle Doku-Seiten, übereinstimmend |

**Research date:** 2026-08-07
**Valid until:** ~2026-09-07 (30 Tage). Kürzer für alles CLI-Bezogene — die Supabase-CLI wechselt gerade von Go auf TypeScript; die Verhaltensdetails in §0 sind an Version **2.111.0** gebunden und vor dem ersten `db push` gegen die dann installierte Version gegenzuprüfen.
</content>
</invoke>
