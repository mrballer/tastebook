---
quick_id: 260809-n3n
slug: infrastruktur-auflage-korrigieren-besteh
date: 2026-08-09
status: complete
scope: docs-only
files_modified:
  - .planning/PROJECT.md
  - .planning/STATE.md
  - .planning/phases/01-fundament-go-live/01-10-PLAN.md
  - .planning/phases/01-fundament-go-live/01-VALIDATION.md
  - CLAUDE.md
---

# Summary — Infrastruktur-Auflage korrigiert

## Entscheidung

**Bestehende Accounts, neue Projekte. Keine neuen Accounts.**

Die Isolationsgrenze ist das Projekt, nicht der Account. Supabase war bereits so
umgesetzt; Vercel folgt jetzt demselben Muster.

| Dienst | Account / Org | Projekt |
|--------|---------------|---------|
| Supabase | Org `HNLabs` (`mriyehlbgnmzjhmpblgk`) — bestehend | `tastebook` (`rlakdlswmtvukvzzotry`) — neu, neben `socialboard` |
| Vercel | Team `hnl-abs` / HNLabs, User `hnkelbs-9595` — bestehend | `tastebook` (`prj_OUAqT0P3HDNqCHFRsGvHwN70XEP4`) — neu |

## Was geändert wurde

| Datei | Änderung |
|-------|----------|
| `01-10-PLAN.md` | `user_setup.why` + `dashboard_config` auf CLI-Autorisierung statt Kontoerstellung. Task 2 umbenannt, als erledigt markiert, Akzeptanzkriterien mit den Ist-Werten belegt. **`<done>` stellt jetzt klar: `vercel link`, nicht Projektanlage.** |
| `PROJECT.md` | Zeile 54 (Context) und 60 (Constraints) von „Accounts" auf „Projekte" präzisiert; Key-Decisions-Zeile mit Rationale und Isolationsmodell ergänzt |
| `CLAUDE.md` | Constraints-Zeile analog, plus Regel für die Zukunft |
| `01-VALIDATION.md` | Manual-Only-Zeile „Vercel-Konto anlegen" → „Vercel-CLI autorisieren" |
| `STATE.md` | Live-Infrastruktur um Vercel ergänzt; Blocker „Vercel-Konto fehlt" aufgelöst; fehlgeschlagener Erst-Deploy mit beiden Ursachen dokumentiert; Quick-Tasks-Tabelle angelegt; Session Continuity fortgeschrieben |

## Warum die ursprüngliche Auflage falsch war

`PROJECT.md:54` gab eine Aussage aus dem Kickoff-Interview wörtlich wieder. Eine
technische Begründung war nirgends festgehalten. Gemeint waren die alten *Projekte*.
Aus der Formulierung „Accounts" wurde an fünf Stellen eine harte Auflage — darunter
`01-10-PLAN.md:103` („das alte Konto … darf nicht verwendet werden"), die die
Ausführung von Plan 01-10 aktiv blockiert hätte, weil der Ist-Zustand ihr widerspricht.

## Nebenbefund (nicht Teil dieses Tasks)

Der erste Deploy-Versuch vom 2026-08-07 schlug aus zwei unabhängigen Gründen fehl:

- **(a)** Env-Vars im Vercel-Projekt fehlen — offen, Task 3 von Plan 01-10
- **(b)** `origin/main` war 24 Commits hinterher, Vercel klonte den Stand vor Phase 1 —
  behoben am 2026-08-09 (`5cd1db0..a4a3a1a`, Fast-Forward)

Beleg für (b): der Build meldete `tastebook-temp@0.1.0`; die Umbenennung auf
`tastebook` erfolgte in `36e9fb0` (Plan 01-01).

## Verifikation

```
grep -rn "neues Konto|neuer Vercel-Account|neuen Account|Konto anlegen|darf nicht verwendet werden" \
  .planning/ CLAUDE.md | grep -v 260809-n3n
→ keine Treffer

git diff --stat
→ ausschließlich .md-Dateien, keine Quelldatei berührt
```

## Nicht angefasst

`AGENTS.md` (unversioniert) und `.claude/settings.local.json` (geändert) waren beim
Sessionstart bereits im Arbeitsbaum und gehören nicht zu diesem Task.
