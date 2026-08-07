# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-08-07)

**Core value:** Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz.
**Current focus:** Phase 1 — Fundament & Go-Live

## Current Position

Phase: 1 of 6 (Fundament & Go-Live)
Plan: **10 von 11 abgeschlossen** (01-01 … 01-09 + 01-06). Offen: 01-10 (Vercel) und 01-11 (Deployment + Abnahme)
Status: Wartet auf Vercel-Konto des Users
Last activity: 2026-08-07 — Schema auf das echte Supabase-Projekt gepusht und mit fünf Signalen verifiziert

Progress: [█████████░] 91% (Phase 1)

## Live-Infrastruktur (Stand 2026-08-07)

**Supabase-Projekt:** `rlakdlswmtvukvzzotry` · Name `tastebook` · Region `eu-central-1` (Frankfurt) · verknüpft
**Vercel:** noch nicht angelegt — der User macht das Konto, danach `vercel login`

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

## Nächste Schritte (01-10, 01-11)

1. `vercel login` (User-Aktion, ggf. in echter Terminal-App wegen fehlendem TTY)
2. `vercel link --project tastebook --yes`
3. Env-Vars für **alle drei** Umgebungen setzen — 6 Aufrufe (`production`, `preview`, `development`) für `NEXT_PUBLIC_SUPABASE_URL` und `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Nur Production zu setzen bricht jeden Vorschau-Branch.
4. `vercel deploy --prod --yes`
5. Bundle-Check: `grep -ro "supabase\.co" .next/static | sort -u` → nur die neue Projekt-Ref, kein `sb_secret`
6. End-to-End-Abnahme nach `01-RESEARCH.md` §12 (10 Schritte), inkl. `npm run smoke` für die gleichzeitigen Registrierungen

**Vor der Abnahme prüfen:** Hat der User im Dashboard „Confirm email" wirklich ausgeschaltet und die JWT-Schlüssel migriert? Ohne ersteres scheitert Erfolgskriterium 1.

## Laufzeitumgebung

Docker über **colima** (`colima start --cpu 4 --memory 6 --disk 40`). OrbStack wurde installiert und wieder entfernt — nur für private, nicht-kommerzielle Nutzung kostenlos. Lokaler Supabase-Stack läuft (`npx supabase start`).

## Offene Punkte für spätere Phasen

Siehe `.planning/phases/01-fundament-go-live/deferred-items.md`. Besonders **D-5**: `restaurant-form.tsx` setzt bei fehlender Bewertung stillschweigend eine 3 (`|| 3`) und `RatingInput` rendert `{value}.0`. Gehört zu Phase 2 — **muss aber zwingend vor dem Import in Phase 4 gefixt sein**, sonst erfindet der Import Bewertungen.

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

- **Extern, Phase 1:** Vercel-Konto fehlt noch. Supabase ist erledigt (Projekt `rlakdlswmtvukvzzotry`, Frankfurt, Schema gepusht und verifiziert).
- **Extern, Phase 1, ungeprüft:** Ob der User im Supabase-Dashboard „Confirm email" ausgeschaltet und die JWT-Schlüssel migriert hat, ist **nicht verifiziert**. Ohne ersteres bekommt der Kollege nie eine Bestätigungsmail (Supabase liefert nur an Teammitglieder, 2 Mails/Stunde) und Erfolgskriterium 1 scheitert. Vor der Abnahme prüfen.
- **Extern, Phase 4:** Die PowerPoint-Datei des Kollegen liegt noch nicht vor. Nur die Extraktionsstufe ist blockiert; Vorlage/Validierung/Ladeprogramm sind vorab baubar.
- **Phase 4, offen:** DATA-07 verlangt automatisches Anlegen von Küchen/Stilen/Tags, die Recherche rät davon ab (Taxonomie-Verschmutzung). Bei der Planung zu klären.

**Erledigt (zur Nachvollziehbarkeit):**

- ~~Neue Supabase-Projekte vergeben keine `anon`-Keys mehr~~ → auf `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` umgestellt, kein `ANON_KEY` mehr in `src/`.
- ~~`001_initial_schema.sql` fehlt das Zeitstempel-Präfix~~ → durch die Baseline `20260807000000_initial_schema.sql` ersetzt. Nachtrag: Der befürchtete „Silent Skip" existiert in CLI 2.111.0 gar nicht (RESEARCH §0 K-1); die Umbenennung war trotzdem richtig, und die Verifikation prüft jetzt positiv statt auf einen Skip zu warten.
- ~~REQUIREMENTS.md nannte 44 v1-Anforderungen~~ → auf 47 korrigiert (FOUND-10 fehlte in der Zählung).

## Deferred Items

Items acknowledged and carried forward from previous milestone close:

| Category | Item | Status | Deferred At |
|----------|------|--------|-------------|
| *(none)* | | | |

## Session Continuity

Last session: 2026-08-07
Stopped at: Plan 01-06 abgeschlossen — Schema auf dem echten Supabase-Projekt, mit fünf Signalen verifiziert, zwei Sicherheitslücken geschlossen. Arbeitsbaum sauber, alles committet.
Resume: Der User legt das Vercel-Konto an und liefert den Login. Danach Plan 01-10 (verknüpfen, 6 Env-Var-Aufrufe, Build-Gate) und 01-11 (Deployment + End-to-End-Abnahme).
Erste Handlung nach dem Kontextwechsel: `.planning/STATE.md` und `.planning/phases/01-fundament-go-live/01-06-SUMMARY.md` lesen — dort stehen die Pooler-Verbindung, die Passwort-Falle und die Beweislage.
