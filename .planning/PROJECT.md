# Tastebook

## What This Is

Tastebook ist eine Web-Plattform, auf der Menschen ihr persönliches Restaurant-Bewertungsbuch führen — ihr eigenes "Tastebook" anlegen, selbst getestete Restaurants hinzufügen und mit eigenen Bewertungen versehen (ein bisschen wie "MySpace für Foodies"). Startpunkt und Aushängeschild ist das Tastebook eines privaten Restaurant-Testers mit über 400 getesteten Restaurants, das prominent auf der Startseite verlinkt ist.

## Core Value

Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz. Wenn alles andere scheitert, muss das funktionieren.

## Requirements

### Validated

<!-- Aus bestehendem Code übernommen (gebaut, aber noch nie produktiv deployed — Validierung steht mit dem Go-Live aus). -->

- ✓ Multi-User-Grundgerüst: Accounts (E-Mail + Passwort), Rollen (viewer/owner/admin), Admin-Freigabe-Workflow — existing
- ✓ Öffentliche Startseite mit Tastebook-Grid — existing
- ✓ Öffentliche Tastebook-Seite `/[slug]` mit Suche (deutsche Volltextsuche), Filtern (Bewertung, Küche, Stil, Favoriten) und KPI-Kacheln — existing
- ✓ Restaurant-Detailseite mit allen 5 Bewertungskriterien — existing
- ✓ Dashboard mit Restaurant-CRUD (anlegen, bearbeiten, archivieren, Bild-Upload) — existing
- ✓ Admin-Panel zur User-Freigabe — existing
- ✓ Bewertungssystem über 5 Kriterien (Gesamt, Küche, Service, Ambiente, Preis), aktuell ganzzahlig 1–5 — existing
- ✓ Kategoriesystem: 40 Küchen-Kategorien, Stile, Tags (m:n) — existing

### Active

<!-- Aktueller Scope. Hypothesen bis geliefert und validiert. -->

- [ ] Halbe-Sterne-Bewertungen: alle 5 Kriterien in 0,5er-Schritten (1,0–5,0) — Datenbank (`numeric(2,1)`), Eingabeformular und Darstellung. Erfordert Ersatz der Emoji-Symbole durch SVG-Icons (Emojis lassen sich nicht halb füllen). **Muss vor dem großen Datenimport live sein.**
- [ ] Sicherheits- und Stabilitäts-Fundament: RLS-Rekursions-Bug behoben (SECURITY DEFINER `is_admin()`), Storage-Policies mit Pfad-Scoping, Slug-Kollision beim Signup abgefangen, Unique-Constraint auf Tastebook-Besitzer, typisierter Supabase-Client
- [ ] Neues Supabase-Projekt aufgesetzt (Migration angewendet) und neues Vercel-Projekt deployed — App live unter Vercel-URL
- [ ] Datenimport-Pipeline: PowerPoint-Extraktion (erneuter Versuch, Bewertungen teils als Bilder) → Spreadsheet-Vorlage zur Nachpflege durch den Kollegen → einmaliger CSV/Spreadsheet-Import der 400+ Restaurants
- [ ] Featured-Tastebook: das Tastebook des Kollegen prominent auf der Startseite mit Verlinkung
- [ ] Design-Politur: 2–3 klickbare Design-Mockup-Richtungen zur gemeinsamen Auswahl, dann konsequente Umsetzung ("viel schöner und schicker")
- [ ] Performance bei 400+ Restaurants: Pagination bzw. serverseitige Filterung statt Alles-Laden
- [ ] Feature-Exploration: strukturiertes Brainstorming für weitere Features (Social, Feeds, Follows) als Ideenspeicher für die nächste Milestone

### Out of Scope

- Social Features (Follows, Feeds, Kommentare, Vernetzung) — bewusst auf spätere Milestone verschoben; erst muss das Kern-Erlebnis stehen. Ideen werden aber in der Explorations-Phase gesammelt.
- Mehrere Tastebooks pro User — v1 = genau ein Tastebook pro User; das Schema lässt Mehrfach-Tastebooks bereits zu, UI folgt später
- Google/OAuth-Login — E-Mail + Passwort reicht für v1, ist bereits gebaut
- Eigene Domain — Vercel-URL reicht für v1, Domain jederzeit nachrüstbar
- Wiederholbarer/synchronisierender Import — der Import ist ein Einmal-Vorgang; danach pflegt der Kollege alles online im Tastebook
- Kompletter Rewrite — geprüft und verworfen: bestehender Stack ist bereits state-of-the-art

## Context

- **Brownfield:** Bestehendes Repo (github.com/mrballer/tastebook), ~4.700 Zeilen, 2 Commits, baut fehlerfrei. Stack: Next.js 16.1.6 (App Router, `src/proxy.ts`), React 19.2.3, Tailwind CSS v4 (CSS-first), shadcn auf Base-UI-Basis, Supabase (Postgres + Auth + Storage) via `@supabase/ssr`. Codebase-Map liegt unter `.planning/codebase/` (7 Dokumente).
- **Kritischer Blocker:** Die Admin-RLS-Policies in `supabase/migrations/001_initial_schema.sql:210-221` referenzieren `profiles` innerhalb von Policies auf `profiles` → Postgres-Endlos-Rekursion zur Laufzeit. Muss vor jedem Deployment gefixt sein.
- **Weitere bekannte Baustellen** (Details in `.planning/codebase/CONCERNS.md`): untypisierte Supabase-Clients (27× `any`), keine Pagination, Signup-Slug-Race, offene Storage-Policies, archivierte Restaurants per Direktlink öffentlich, keine Tests, Auth-Checks pro Seite dupliziert statt zentral.
- **Datenquelle:** PowerPoint-Präsentation des Kollegen; Bewertungen teilweise als Bilder eingebettet, frühere Extraktionsversuche funktionierten nur teilweise. Die Datei muss noch vom Kollegen besorgt werden — Extraktion startet, sobald sie vorliegt.
- **Infrastruktur:** Die bisherigen Supabase-/Vercel-*Projekte* sind anderweitig belegt und nicht mehr nutzbar → frische Projekte. Die **Accounts bleiben die bestehenden** (Supabase-Org HNLabs, Vercel-Team `hnl-abs`/HNLabs) — korrigiert am 2026-08-09, ursprünglich war hier pauschal von „Accounts" die Rede, ohne dass eine technische Begründung festgehalten war. Die Isolationsgrenze ist das Projekt, nicht der Account. Gesamte Kopplung: 2 Env-Vars (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`) + Migrationsdateien.
- **Beteiligte:** Der User baut die Plattform; der Kollege (privater Restaurant-Tester) ist Erst-Nutzer und Content-Owner, pflegt nach dem Import alles selbst online.

## Constraints

- **Tech stack**: Bestehenden Stack behalten (Next.js 16 / React 19 / Tailwind 4 / shadcn / Supabase) — Analyse vom 2026-08-06 ergab: Rewrite bringt keinen Mehrwert
- **Infrastruktur**: Neues Supabase-**Projekt** + neues Vercel-**Projekt** zwingend — die alten Projekte sind anderweitig belegt. Die Accounts sind die bestehenden: Supabase-Org HNLabs, Vercel-Team `hnl-abs` (HNLabs)
- **Sequenzierung**: Halbe-Sterne-Umbau muss vor dem großen Import abgeschlossen sein — sonst doppelte Datenmigration der 400+ Datensätze
- **Import**: Einmaliger Vorgang über Spreadsheet/CSV — danach ausschließlich Online-Pflege durch den Kollegen
- **Abhängigkeit**: PowerPoint-Datei liegt noch nicht vor — Import-Phase kann geplant, aber erst nach Erhalt ausgeführt werden

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Bestehendes Repo modernisieren statt Neuaufbau | Stack bereits state-of-the-art, ~4.700 LOC solide Basis, Rewrite ohne Mehrwert | — Pending |
| Halbe Sterne vor dem Import umsetzen | Vermeidet Re-Import/Migration der 400+ Datensätze | — Pending |
| Migration 001 sauber neu schreiben (Squash) statt Fix-Migration nachschieben | App war nie deployed, es existieren nirgends Daten → jetzt kostenlos, nach dem ersten `db push` dauerhaft teuer | — Pending |
| Bewertungen als `numeric(2,1)` statt verdoppelter Ganzzahl | Direkte Halb-Schritt-Darstellung, `gen types` liefert sauberen `number`-Typ, keine Umrechnung im App-Code | — Pending |
| Bewertungen dürfen leer sein (DB), sind aber beim Neuanlegen Pflicht (Formular) | Import aus der PowerPoint hat Lücken; neue Einträge sollen vollständig sein | — Pending |
| Bewertungsfilter als „ab N Sternen" (5 Buttons) statt 9 exakter Stufen | Übersichtlich auf dem Handy, 9 Buttons wären Kleinkram | — Pending |
| Eigenständiges Supabase-Projekt statt Vercel-Marketplace-Integration | Volle Kontrolle, getrennte Abrechnung, jederzeit von Vercel lösbar | — Pending |
| Bestehende Accounts (Vercel + Supabase), neue **Projekte** statt neuer Accounts | Die Isolationsgrenze ist das Projekt, nicht der Account: Env-Vars, DB, Storage und Domain sind pro Projekt getrennt; das Login-Token liegt pro Maschine, die Projektbindung pro Repo-Verzeichnis (`supabase/.temp/project-ref`, `.vercel/project.json`, beide gitignored). Supabase war bereits so umgesetzt (`tastebook` + `socialboard` in der Org HNLabs) — Vercel folgt demselben Muster im Team `hnl-abs`. Für die ursprüngliche Auflage „neuer Account" war keine technische Begründung festgehalten. | Decided 2026-08-09 |
| Import-Vorlage erfasst zusätzlich: Besuchsdatum, „würde wieder hingehen" | Jetzt praktisch kostenlos, nach dem Import ~400 manuelle Nachträge | — Pending |
| Import einmalig (Spreadsheet → Import), danach Online-Pflege | Kollege arbeitet nach Go-Live direkt im Tastebook | — Pending |
| Design-Entscheidung über 2–3 klickbare Mockup-Richtungen | User + Kollege entscheiden gemeinsam auf sichtbarer Grundlage | — Pending |
| E-Mail + Passwort als einzige Login-Methode (v1) | Bereits gebaut inkl. Admin-Freigabe-Workflow | — Pending |
| Vercel-URL statt eigener Domain (v1) | Schneller live, Domain jederzeit nachrüstbar | — Pending |
| Google-Maps-Autofill: offen, hängt an Nutzungsbedingungen/Kosten | Recherche läuft — entscheidend ist, welche Felder wir dauerhaft speichern dürfen | — Pending |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**After each phase transition** (via `/gsd-transition`):
1. Requirements invalidated? → Move to Out of Scope with reason
2. Requirements validated? → Move to Validated with phase reference
3. New requirements emerged? → Add to Active
4. Decisions to log? → Add to Key Decisions
5. "What This Is" still accurate? → Update if drifted

**After each milestone** (via `/gsd:complete-milestone`):
1. Full review of all sections
2. Core Value check — still the right priority?
3. Audit Out of Scope — reasons still valid?
4. Update Context with current state

---
*Last updated: 2026-08-07 after initialization*
