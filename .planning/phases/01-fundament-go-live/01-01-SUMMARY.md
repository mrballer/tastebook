# Plan 01-01 — Summary

**Status:** Tasks 2 und 3 abgeschlossen · Task 1 (Docker-Gate) offen
**Datum:** 2026-08-07

## Task 1 — Docker-Umgebung: OFFEN (blockiert)

**Antwort auf die Gate-Frage: noch nicht beantwortet.**

OrbStack 2.2.2 wurde per `brew install --cask orbstack` installiert und gestartet (`/Applications/OrbStack.app`, Binaries `orb` und `orbctl` unter `/opt/homebrew/bin` verlinkt). Der Erststart hat die Einrichtung jedoch **nicht abgeschlossen**:

- `~/.orbstack/` existiert nicht (keine Binaries, kein `docker.sock`)
- `/Library/PrivilegedHelperTools/` enthält keinen OrbStack-Helper
- `docker` ist nicht auf dem PATH, `docker info` schlägt fehl
- Der OrbStack-Prozess läuft (`OrbStack Helper vmgr`), wartet aber auf die interaktive Ersteinrichtung

**Ursache:** OrbStack installiert beim Erststart einen privilegierten Helper und verlangt dafür das Admin-Passwort in einem GUI-Dialog. Das ist nicht automatisierbar.

**Nötige Nutzeraktion:** OrbStack im Dock öffnen, Einrichtung bestätigen, Admin-Passwort eingeben. Danach `docker info` prüfen (Exit 0, Zeile `Server Version:`).

**Konsequenz für die Folgepläne:** 01-03, 01-04, 01-05 und 01-06 bleiben blockiert, bis das Gate beantwortet ist — sie brauchen `supabase start` / `db reset` (lokale Generalprobe der One-Shot-Migration) bzw. `supabase test db` (pgTAP im Container). Der Fallback-Pfad (`npx supabase db query --linked --file` + Prüfung auf `^not ok`) ist **nicht** aktiviert worden, weil die LOCKED-Entscheidung in CONTEXT.md Docker vorsieht und die Installation nur einen Klick vom Ziel entfernt ist.

## Task 2 — Werkzeugkette: ABGESCHLOSSEN

### Installierte Versionen

| Paket | Version |
|-------|---------|
| `supabase` (devDependency) | `^2.111.0` → `npx supabase --version` meldet **2.111.0** |
| `@supabase/ssr` | `^0.12.4` |
| `@supabase/supabase-js` | `^2.112.2` |
| Node (lokal) | 24.16.0 |

### Tatsächliche CLI-Flags (geprüft, nicht geraten)

`npx supabase test db --help` meldet: `--db-url`, `--linked`, **`--local`**. Ein `--local`-Flag existiert also — die npm-Skripte nutzen es:

- `db:test` → `supabase test db --linked supabase/tests`
- `db:test:local` → `supabase test db --local supabase/tests`

`npx supabase gen types --help` bestätigt `--local`, `--linked`, `--db-url`, `--lang`, `--schema`.

### package.json

- `name`: `tastebook-temp` → `tastebook`
- `engines.node`: `>=22.18` ergänzt
- Die vier Bestandsskripte `dev`/`build`/`start`/`lint` unverändert; `"lint": "eslint"` bleibt ohne Pfad (beabsichtigtes Flat-Config-Verhalten)
- Ergänzt: `typecheck`, `db:types`, `db:types:local`, `db:push`, `db:test`, `db:test:local`, `db:advisors`, `smoke`
- `db:types` läuft über Temp-Datei + `mv` (bei `>` würde ein Fehlschlag die Zieldatei leeren)

### supabase init

`npx supabase init` erfolgreich. Erzeugt: `supabase/config.toml` (mit `project_id`) und `supabase/.gitignore`. **`supabase/migrations/001_initial_schema.sql` ist unverändert vorhanden** — die Löschung erfolgt planmäßig erst in 01-03.

### `.nvmrc`

Inhalt: `24`

## Task 3 — Repo-Setup: ABGESCHLOSSEN

- **`.gitignore`:** Zeile `!.env.example` direkt nach `.env*` eingefügt. Verifiziert: `git check-ignore -q .env.example` liefert Exit 1 (Datei wird **nicht** ignoriert), `git status --porcelain` zeigt sie als neu.
- **`.env.example`:** Nach RESEARCH §9.3 angelegt. Enthält `NEXT_PUBLIC_SUPABASE_URL` und `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, **kein** `NEXT_PUBLIC_SUPABASE_ANON_KEY`. `SUPABASE_DB_PASSWORD`, `SUPABASE_ACCESS_TOKEN` und `SUPABASE_SECRET_KEY` sind auskommentiert, letzterer mit „NIEMALS in Vercel"-Warnung.
- **`README.md`:** Vollständig ersetzt (kein `create-next-app`-Boilerplate mehr). Deutsch, mit Voraussetzungen, lokalem Setup, Datenbank- und lokalem-Stack-Abschnitt, Prüfbefehlen und den Regeln (nur additive Migrationen, keine Dashboard-Schema-Änderungen).
- Weder `vercel.json` noch `vercel.ts` angelegt (LOCKED).

## Planabweichung — festhalten

**Das Akzeptanzkriterium „`npm run lint` beendet sich mit Exit-Code 0" ist in diesem Plan nicht erfüllbar.**

`npm run lint` liefert Exit 1 mit 28 Fehlern (`@typescript-eslint/no-explicit-any`). Gegenprobe per `git stash`: **Der Lint-Lauf war schon vor allen Änderungen dieses Plans rot** (Exit 1). Es handelt sich um die 27 bekannten `any`-Stellen aus `.planning/codebase/CONCERNS.md`, deren Beseitigung planmäßig **Plan 01-08** zugeordnet ist.

- `npm run typecheck` ist **grün** (Exit 0) — das ist das aussagekräftige Signal für diesen Plan: das `@supabase/ssr`-Upgrade von 0.9 auf 0.12.4 ist nicht breaking, die bestehenden 2-Parameter-`setAll`-Implementierungen kompilieren unverändert.
- **Carry-forward:** Das Lint-Gate wird erst nach 01-08 grün. Wer 01-08 abschließt, muss `npm run lint` → Exit 0 als Abnahmekriterium prüfen.

## Verifikation

| Kriterium | Ergebnis |
|-----------|----------|
| `npx supabase --version` → 2.111.x | ✅ 2.111.0 |
| `package.json`: alle 12 Skripte, `name`, `engines`, `lint` unverändert | ✅ |
| `supabase/config.toml` mit `project_id` | ✅ |
| `supabase/migrations/001_initial_schema.sql` unverändert | ✅ |
| `.nvmrc` enthält `24` | ✅ |
| `npm run typecheck` | ✅ Exit 0 |
| `npm run lint` | ❌ Exit 1 — vorbestehend, siehe Planabweichung |
| `git check-ignore -q .env.example` → Exit 1 | ✅ |
| `.env.example` ohne `ANON_KEY`, mit `PUBLISHABLE_KEY` | ✅ |
| README ohne `create-next-app`, mit Setup/DB/Regeln | ✅ |
| kein `vercel.json` / `vercel.ts` | ✅ |
| `docker info` → Exit 0 | ⏸ blockiert auf Nutzeraktion |
