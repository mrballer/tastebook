# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-08-07)

**Core value:** Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz.
**Current focus:** Phase 1 — Fundament & Go-Live

## Current Position

Phase: 1 of 6 (Fundament & Go-Live)
Plan: **10 von 11 abgeschlossen** (01-01 … 01-10). Offen: 01-11 (End-to-End-Abnahme im Browser)
Status: **App ist live und öffentlich** unter https://tastebook-hnl-abs.vercel.app — es fehlt nur noch die manuelle Abnahme
Last activity: 2026-08-09 — Vercel verlinkt, 6 Env-Vars gesetzt und gegengeprüft, Deployment-Protection abgeschaltet, Production-Deploy READY, Smoke-Test bestanden

Progress: [█████████░] 91% (Phase 1)

## Live-Infrastruktur (Stand 2026-08-07)

**Grundregel:** Bestehende Accounts, neue **Projekte**. Die Isolationsgrenze ist das Projekt, nicht der Account (Entscheidung 2026-08-09, siehe PROJECT.md Key Decisions).

**Supabase:** Org `HNLabs` (`mriyehlbgnmzjhmpblgk`) · Projekt `rlakdlswmtvukvzzotry` / `tastebook` · Region `eu-central-1` (Frankfurt) · verknüpft. Daneben liegt `socialboard` — unberührt.
**Vercel:** Account `hnkelbs-9595` · Team `hnl-abs` (HNLabs) · Projekt `tastebook` (`prj_OUAqT0P3HDNqCHFRsGvHwN70XEP4`, angelegt 2026-08-07) · CLI seit 2026-08-09 autorisiert · per Git-Integration an `github.com/mrballer/tastebook` gebunden. **Repo ist noch nicht verlinkt** (`.vercel/` fehlt) — Task 3 von Plan 01-10.

### Fehlgeschlagener Erst-Deploy vom 2026-08-07 — Ursachen

`https://tastebook-qfgcryt14-hnl-abs.vercel.app` · Status Error nach 36s:

```
Error: @supabase/ssr: Your project's URL and API key are required
Export encountered an error on /_not-found/page — exiting the build
```

| # | Ursache | Stand |
|---|---------|-------|
| a | Env-Vars im Vercel-Projekt fehlen vollständig | **offen** → Task 3 von 01-10 (6 Aufrufe) |
| b | `origin/main` war 24 Commits hinterher — Vercel klonte den Stand vor der gesamten Phase-1-Arbeit | **behoben 2026-08-09** (`5cd1db0..a4a3a1a` gepusht) |

Beweis für (b): der Build meldete `tastebook-temp@0.1.0`; auf `tastebook` umbenannt wurde in Commit `36e9fb0` (Plan 01-01). Der rohe `@supabase/ssr`-Fehler statt der benannten Meldung aus `src/lib/env.ts` bestätigt es — die Env-Validierung war im deployten Stand noch nicht enthalten. Kein Mangel an Erfolgskriterium 5.

### Verbindung zur Datenbank — WICHTIG

Der direkte Host `db.rlakdlswmtvukvzzotry.supabase.co` hat **nur einen AAAA-Record (IPv6)**. Der Docker-Container (colima) hat kein IPv6 → `supabase db push` und `supabase test db` scheitern im Direktmodus. Immer den Session-Mode-Pooler verwenden:

```
postgresql://postgres.rlakdlswmtvukvzzotry:<pw>@aws-0-eu-central-1.pooler.supabase.com:5432/postgres
```

- **`aws-0`**, nicht `aws-1` (letzterer löst auf, meldet aber `tenant/user not found`)
- **Port 5432** (Session Mode) — pgTAP braucht Sitzungszustand für `pg_temp` und `set_config`
- Passwort steht in `.env.local` als `SUPABASE_DB_PASSWORD` (dort in einfachen Anführungszeichen, weil es ein `$` enthält). **Literal parsen, nicht `source`** — sonst expandiert die Shell `$VvVrK6q` und aus 15 Zeichen werden 7.

### Beweislage auf dem echten Projekt

```
supabase migration list --linked        -> local = remote (4 Migrationen)
verify-schema.sql --linked              -> 12/12 Sollwerte
pgTAP via Pooler                        -> Files=7, Tests=126, PASS
db advisors --fail-on error             -> Exit 0
db:types --linked vs --local            -> identisch bis auf Plattform-Metadaten
npm run typecheck / lint / build        -> alle Exit 0
```

### Migrationen auf dem Projekt

| Datei | Zweck |
|-------|-------|
| `20260807000000_initial_schema.sql` | Baseline (857 Zeilen) |
| `20260807120000_revoke_anon_write_grants.sql` | anon hatte INSERT/UPDATE/DELETE/TRUNCATE auf allen Tabellen |
| `20260807130000_revoke_execute_on_trigger_functions.sql` | wirkungslos (revoke von anon/authenticated greift nicht bei PUBLIC-Grant) |
| `20260807140000_revoke_trigger_function_execute_from_public.sql` | Korrektur, hat gegriffen |

**Ab jetzt nur noch additive Migrationen.** Keine Schema-Änderungen über den Dashboard-SQL-Editor.

## Nächste Schritte (nur noch 01-11)

Erledigt am 2026-08-09: `vercel login`, `vercel link`, 6 Env-Vars, Typ-Gegenprobe,
Build-Gate, Bundle-Check, Production-Deploy, Deployment-Protection aus, `npm run smoke`.

Abnahme nach `01-RESEARCH.md` §12 auf https://tastebook-hnl-abs.vercel.app:

| Schritt | Stand |
|---|---|
| „Confirm email" ausgeschaltet | ✅ 2026-08-09 |
| Registrierung | ✅ `nedim.ferchichi@gmail.com`, Slug `nedim` |
| Erster Admin | ✅ einmalig per SQL gesetzt (`role='admin'`, `is_approved=true`) — Henne-Ei, es gab noch keinen Admin zum Freigeben |
| Tastebook anlegen | ✅ `bac01252-e6a8-4f81-b085-e321bed0b283` |
| Restaurant anlegen | ✅ 2026-08-09 nach Quick-Task 260809-qbn — vorher blockiert, siehe dort |
| Gleichzeitige Registrierungen | ✅ `npm run smoke` |
| **Bild hochladen** | offen |
| **Admin-Freigabe eines zweiten Nutzers** | offen — bisher nur der per SQL gesetzte Admin |
| **Archivierter Direktlink im privaten Fenster** (muss 404 sein) | offen |
| **Upload in einen fremden Bildordner** (muss abgewiesen werden) | offen |

**Henne-Ei für die Zukunft:** Der allererste Admin eines frischen Projekts muss per SQL
gesetzt werden — die Freigabe-Oberfläche setzt einen bestehenden Admin voraus. Bei einem
erneuten Aufsetzen ist das der erste Schritt nach der ersten Registrierung.

## Laufzeitumgebung

Docker über **colima** (`colima start --cpu 4 --memory 6 --disk 40`). OrbStack wurde installiert und wieder entfernt — nur für private, nicht-kommerzielle Nutzung kostenlos. Lokaler Supabase-Stack läuft (`npx supabase start`).

## Offene Punkte für spätere Phasen

Siehe `.planning/phases/01-fundament-go-live/deferred-items.md`.

**D-5 ist am 2026-08-09 erledigt** (Quick-Task 260809-qbn, aus Phase 2 vorgezogen): Das Formular belegt Bewertungen nicht mehr mit einer erfundenen 3 vor, `RatingInput` nimmt `number | null` und zeigt `–`. Damit kann der Import in Phase 4 keine falschen Bewertungen erben. Halbe Sterne bleiben Phase 2.

## Performance Metrics

**Velocity:**
- Total plans completed: 0
- Average duration: —
- Total execution time: —

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| - | - | - | - |

**Recent Trend:**
- Last 5 plans: —
- Trend: —

*Updated after each plan completion*

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- [Roadmap]: Migration 001 wird gesquasht statt gepatcht — das Fenster schließt beim ersten `db push` dauerhaft
- [Roadmap]: Bewertungen als `numeric(2,1)`, in der DB leer erlaubt, im Anlege-Formular Pflicht
- [Roadmap]: Google Places ist raus (ToS verbieten das Speichern von Namen/Adressen), OpenStreetMap ist drin — als optionale Hilfe, nie als Voraussetzung
- [Roadmap]: Bewertungsfilter als „ab N Sternen" (5 Stufen), nicht 9 exakte Halbschritte
- [Roadmap]: Eigenständiges Supabase-Projekt statt Vercel-Marketplace-Integration

### Pending Todos

[From .planning/todos/pending/ — ideas captured during sessions]

None yet.

### Blockers/Concerns

**Offen:**

- **Extern, Phase 1, ungeprüft:** Ob „Confirm email" im Supabase-Dashboard ausgeschaltet ist, ist weiterhin **nicht verifiziert**. Der Smoke-Test beweist nur, dass die Registrierung selbst durchläuft — nicht, dass der Kollege eine Bestätigungsmail bekäme. Vor der Abnahme prüfen: https://supabase.com/dashboard/project/rlakdlswmtvukvzzotry/auth/providers
- **Phase 1, offen:** Manuelle End-to-End-Abnahme (01-11) — Registrierung, Admin-Freigabe, Tastebook, Restaurant, Bild-Upload, archivierter Direktlink im privaten Fenster, Fremdordner-Upload. Nicht sinnvoll automatisierbar.
- **Hygiene:** Zwei Testkonten aus dem Smoke-Lauf vom 2026-08-09 liegen in der Auth-Tabelle (`smoke-1786287935085-a@example.invalid`, `-b@…`). Können im Dashboard gelöscht werden.
- **Extern, Phase 1, ungeprüft:** Ob der User im Supabase-Dashboard „Confirm email" ausgeschaltet und die JWT-Schlüssel migriert hat, ist **nicht verifiziert**. Ohne ersteres bekommt der Kollege nie eine Bestätigungsmail (Supabase liefert nur an Teammitglieder, 2 Mails/Stunde) und Erfolgskriterium 1 scheitert. Vor der Abnahme prüfen.
- **Extern, Phase 4:** Die PowerPoint-Datei des Kollegen liegt noch nicht vor. Nur die Extraktionsstufe ist blockiert; Vorlage/Validierung/Ladeprogramm sind vorab baubar.
- **Phase 4, offen:** DATA-07 verlangt automatisches Anlegen von Küchen/Stilen/Tags, die Recherche rät davon ab (Taxonomie-Verschmutzung). Bei der Planung zu klären.

**Erledigt (zur Nachvollziehbarkeit):**

- ~~Neue Supabase-Projekte vergeben keine `anon`-Keys mehr~~ → auf `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` umgestellt, kein `ANON_KEY` mehr in `src/`.
- ~~`001_initial_schema.sql` fehlt das Zeitstempel-Präfix~~ → durch die Baseline `20260807000000_initial_schema.sql` ersetzt. Nachtrag: Der befürchtete „Silent Skip" existiert in CLI 2.111.0 gar nicht (RESEARCH §0 K-1); die Umbenennung war trotzdem richtig, und die Verifikation prüft jetzt positiv statt auf einen Skip zu warten.
- ~~REQUIREMENTS.md nannte 44 v1-Anforderungen~~ → auf 47 korrigiert (FOUND-10 fehlte in der Zählung).
- ~~Vercel-Konto fehlt~~ → aufgelöst 2026-08-09. Die Auflage „neuer Account" war eine wörtlich aus dem Kickoff übernommene Aussage ohne festgehaltene technische Begründung und meinte die alten *Projekte*. Supabase war bereits so gelöst. Neue Regel: bestehende Accounts, neue Projekte.
- ~~`origin/main` 24 Commits hinter lokal~~ → gepusht am 2026-08-09 (`5cd1db0..a4a3a1a`), Fast-Forward.

## Quick Tasks Completed

| ID | Task | Datum | Umfang |
|----|------|-------|--------|
| 260809-n3n | Infrastruktur-Auflage korrigiert: bestehende Accounts, neue Projekte | 2026-08-09 | Doku (5 Dateien) |
| 260809-qbn | Restaurant-Formular: echte Fehlermeldungen, URL-Normalisierung, optionale Felder, **D-5 erledigt** | 2026-08-09 | Code (`restaurant-form.tsx`) |

## Deferred Items

Items acknowledged and carried forward from previous milestone close:

| Category | Item | Status | Deferred At |
|----------|------|--------|-------------|
| *(none)* | | | |

## Session Continuity

Last session: 2026-08-09
Stopped at: **Die App läuft.** Live und öffentlich unter https://tastebook-hnl-abs.vercel.app, Registrierung, Tastebook und Restaurant-Anlage vom User durchgespielt und bestätigt. Ein Restaurant („Test") liegt in der DB.
Resume: Rest der Abnahme (01-11) — Bild-Upload, Admin-Freigabe eines zweiten Nutzers, archivierter Direktlink im privaten Fenster, Fremdordner-Upload. Danach Phase 1 abschließen und Phase 2 (halbe Sterne) planen.
Erste Handlung nach dem Kontextwechsel: `.planning/STATE.md` und `.planning/phases/01-fundament-go-live/01-06-SUMMARY.md` lesen — dort stehen die Pooler-Verbindung, die Passwort-Falle und die Beweislage. Für Vercel: `01-10-SUMMARY.md`.

**Zugriff auf die Live-DB ohne lokales psql:** Der lokale Supabase-Container dient als Client —
`docker exec -e PGPASSWORD="$PW" -i supabase_db_tastebook psql -h aws-0-eu-central-1.pooler.supabase.com -p 5432 -U postgres.rlakdlswmtvukvzzotry -d postgres`.
Passwort literal aus `.env.local` parsen, niemals `source` (das `$` im Passwort).
