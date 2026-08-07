# Plan 01-01 — Summary

**Status:** Abgeschlossen (alle drei Tasks)
**Datum:** 2026-08-07

## Task 1 — Docker-Umgebung: ABGESCHLOSSEN

**Antwort auf die Gate-Frage: Docker läuft.**

```
docker --version                 -> Docker version 29.7.2, build a7dcaa6fdb
docker info (Server Version)     -> 29.5.2
docker info Exit-Code            -> 0
```

Die pgTAP-Tests und die lokale Generalprobe der One-Shot-Migration sind damit möglich. Der Fallback-Pfad (`supabase db query --linked --file` + Prüfung auf `^not ok`) wird **nicht** benötigt; die Pläne 01-03 bis 01-05 bleiben auf dem Docker-Pfad.

### Abweichung von der Laufzeitumgebung: colima statt OrbStack

**CONTEXT.md nennt OrbStack. Umgesetzt wurde colima — aus Lizenzgründen, auf ausdrückliche Nachfrage des Users.**

OrbStack wurde zunächst installiert (`brew install --cask orbstack`, Version 2.2.2). Zwei Probleme:

1. **Lizenz.** OrbStack ist ausschließlich für *private, nicht-kommerzielle* Nutzung kostenlos. Laut Lizenzbedingungen ist eine Pro-Lizenz (8 $/Nutzer/Monat) erforderlich bei freiberuflicher Nutzung, Nutzung für ein kommerzielles oder gemeinnütziges Unternehmen, oder wenn im Zusammenhang mit der Nutzung mehr als 10.000 $/Jahr entstehen. Tastebook ist ein Graufall: heute Hobbyprojekt, aber ausdrücklich zur Verteilung an andere gedacht. Der User hat vor der Anmeldung nachgefragt — die Umstellung erfolgte, bevor ein Account angelegt wurde.
2. **Einrichtung nicht automatisierbar.** Der Erststart verlangt für den privilegierten Helper das Admin-Passwort in einem GUI-Dialog. `~/.orbstack/bin` und der Docker-Socket wurden nie angelegt.

**Ersatz: colima + docker-CLI**, beide per Homebrew, beide quelloffen (colima: MIT), **keine Nutzungsbeschränkung, kein Account, kein GUI-Dialog**.

```
brew install colima docker
colima start --cpu 4 --memory 6 --disk 40
```

OrbStack wurde per `brew uninstall --cask orbstack --zap` samt `~/.orbstack` rückstandsfrei entfernt.

**Funktionale Gleichwertigkeit für diese Phase:** Supabase benötigt lediglich einen erreichbaren Docker-Socket, um Postgres und `supabase/pg_prove:3.36` zu starten. colima stellt genau das bereit. Der Unterschied ist Startzeit und Dateisystem-Durchsatz, nicht Funktionsumfang.

**Nachtrag für Mitentwickler:** Das README nennt „Docker (OrbStack empfohlen)". Das sollte auf colima als lizenzfreie Empfehlung geändert werden — siehe Nacharbeit unten.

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
| `docker info` → Exit 0 | ✅ Server Version 29.5.2 (colima) |
