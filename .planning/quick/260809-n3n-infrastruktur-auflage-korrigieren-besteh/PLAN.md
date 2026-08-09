---
quick_id: 260809-n3n
slug: infrastruktur-auflage-korrigieren-besteh
date: 2026-08-09
type: quick
scope: docs-only
---

# Infrastruktur-Auflage korrigieren: bestehende Accounts, neue Projekte

## Problem

`.planning/PROJECT.md:54` hält aus dem Kickoff-Interview wörtlich fest, die bisherigen
Supabase-/Vercel-Accounts seien „anderweitig belegt und nicht mehr nutzbar → komplett
frisches Setup". Daraus wurde in `PROJECT.md:60`, `CLAUDE.md:66` und
`01-10-PLAN.md:13,103,113` die harte Auflage **neuer Account**.

Für diese Auflage ist nirgends eine technische Begründung festgehalten. Gemeint waren
die alten *Projekte*, nicht die Accounts — bei Supabase wurde es faktisch längst so
umgesetzt.

`01-10-PLAN.md:103` verlangt wörtlich „ein **neues** Konto anlegen. Das alte Konto ist
anderweitig belegt und darf nicht verwendet werden." Das blockiert die Ausführung von
Plan 01-10 aktiv, weil der Ist-Zustand dieser Anweisung widerspricht.

## Belege (erhoben 2026-08-09)

| Prüfung | Ergebnis |
|---------|----------|
| `supabase projects list` | `tastebook` (rlakdlswmtvukvzzotry) **und** `socialboard` (fktzoliwjznqzlqyrfjo) beide in Org `mriyehlbgnmzjhmpblgk` = HNLabs |
| `vercel teams ls` | ein Team: `hnl-abs` / HNLabs |
| `vercel whoami` | `hnkelbs-9595` |
| `vercel project ls` | Projekt `tastebook` existiert bereits, angelegt 07.08.2026 14:48 |
| `vercel project inspect tastebook` | `prj_OUAqT0P3HDNqCHFRsGvHwN70XEP4`, Owner HNLabs, Framework Next.js, Node 24.x |

Supabase wurde also bereits nach dem Muster **bestehender Account + neues Projekt**
gelöst. Vercel bekommt dasselbe Muster — das ist Herstellung von Symmetrie, keine
Aufweichung.

## Entscheidung

**Bestehende Accounts, neue Projekte. Keine neuen Accounts.**

Rationale: Die Isolationsgrenze ist das Projekt, nicht der Account.

| Ebene | Ort | geteilt / getrennt |
|-------|-----|--------------------|
| Login-Token | `~/.supabase`, `~/.vercel/auth.json` | geteilt pro Maschine — so vorgesehen |
| Projekt-Bindung | `supabase/.temp/project-ref`, `.vercel/project.json` | pro Repo, beide gitignored |
| Env-Vars | `.env.local` / Vercel-Dashboard | pro Projekt × Umgebung |
| DB, Storage, Domain | — | pro Projekt, keine Überlappung |

## Aufgaben

- [ ] T1 — `01-10-PLAN.md`: `user_setup.why` + `dashboard_config` auf bestehenden Account umstellen
- [ ] T2 — `01-10-PLAN.md` Task 2: Kontoerstellung → Scope-Bestätigung; `vercel link` statt Projektanlage
- [ ] T3 — `PROJECT.md:54` (Context) + `:60` (Constraints) umformulieren
- [ ] T4 — `PROJECT.md` Key Decisions: Zeile für die Entscheidung vom 2026-08-09
- [ ] T5 — `CLAUDE.md:66` analog
- [ ] T6 — `STATE.md`: Blocker „Vercel-Konto fehlt" auflösen, Ist-Zustand + fehlgeschlagenen Deploy dokumentieren

## Nicht-Ziele

- Kein Code. Kein `vercel link`, keine Env-Vars, kein Deploy — das ist Plan 01-10/01-11.
- Keine Änderung an der Supabase-Seite; die ist fertig und korrekt.

## Verifikation

1. `grep -rn "neues Konto\|neuer Vercel-Account\|neuen Account" .planning/ CLAUDE.md` → keine Treffer mehr
2. `npm run lint` unberührt (reine Doku-Änderung, keine Quelldateien angefasst)
3. `git diff --stat` betrifft ausschließlich `.md`-Dateien
