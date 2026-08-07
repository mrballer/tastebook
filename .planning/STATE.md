# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-08-07)

**Core value:** Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz.
**Current focus:** Phase 1 — Fundament & Go-Live

## Current Position

Phase: 1 of 6 (Fundament & Go-Live)
Plan: 8 von 11 abgeschlossen (01-01…01-05, 01-07…01-09)
Status: **Blockiert auf externe Voraussetzung** — die verbleibenden drei Pläne brauchen die Konten des Users
Last activity: 2026-08-07 — Migration lokal bewiesen, pgTAP-Suite grün, Code-Härtung fertig

Progress: [███████░░░] 73% (Phase 1)

### Blockiert — was der User liefern muss

| Was | Blockiert | Details |
|-----|-----------|---------|
| Supabase-Projekt (Region eu-central-1), JWT-Schlüssel migriert, „Confirm email" **aus**, URL + Publishable Key, DB-Passwort | 01-06 (Push), 01-10, 01-11 | RESEARCH §11 Schritte 1–4 |
| Vercel-Konto | 01-10, 01-11 | RESEARCH §11 Schritt 14 |
| `supabase login` / `vercel login` (Browser-Anmeldung) | 01-06, 01-10 | Vom User im Terminal auszulösen |

### Beweislage zum jetzigen Stand

```
npx supabase db reset --local                                   -> fehlerfrei, wiederholbar
npx supabase db query --local --file scripts/verify-schema.sql  -> 12/12 Sollwerte
npm run db:test:local                                           -> Files=7, Tests=126, PASS
npm run typecheck                                               -> exit 0
npm run lint                                                    -> exit 0 (vorher 28 Fehler)
npm run build (mit Env)                                         -> exit 0
npm run build (ohne Env)                                        -> exit 1, benannte Meldung
```

### Laufzeitumgebung

Docker läuft über **colima** (MIT-Lizenz, quelloffen, kein Account). OrbStack wurde installiert, wegen seiner Lizenz für nicht-private Nutzung wieder entfernt — siehe `01-01-SUMMARY.md`.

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

- **Extern, Phase 1:** Neues Supabase-Konto/Projekt und neues Vercel-Konto/Projekt müssen vom User angelegt werden — Phase 1 ist ohne beides nicht abschließbar.
- **Extern, Phase 4:** Die PowerPoint-Datei des Kollegen liegt noch nicht vor. Nur die Extraktionsstufe ist blockiert; Vorlage/Validierung/Ladeprogramm sind vorab baubar.
- **Phase 1, still:** Neue Supabase-Projekte vergeben keine `anon`-Keys mehr; drei Dateien lesen `NEXT_PUBLIC_SUPABASE_ANON_KEY` und werfen gegen das frische Projekt.
- **Phase 1, still:** `001_initial_schema.sql` fehlt das `YYYYMMDDHHMMSS_`-Präfix — `db push` überspringt sie kommentarlos und meldet Erfolg.
- **Phase 4, offen:** DATA-07 verlangt automatisches Anlegen von Küchen/Stilen/Tags, die Recherche rät davon ab (Taxonomie-Verschmutzung). Bei der Planung zu klären.
- **Doku-Korrektur:** REQUIREMENTS.md nannte 44 v1-Anforderungen; tatsächlich sind es 47 (FOUND-10 war nicht mitgezählt). Zähler wurde korrigiert.

## Deferred Items

Items acknowledged and carried forward from previous milestone close:

| Category | Item | Status | Deferred At |
|----------|------|--------|-------------|
| *(none)* | | | |

## Session Continuity

Last session: 2026-08-07
Stopped at: ROADMAP.md und STATE.md erstellt, Traceability in REQUIREMENTS.md befüllt
Resume file: None
