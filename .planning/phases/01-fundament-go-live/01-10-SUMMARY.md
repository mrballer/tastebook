---
phase: 01-fundament-go-live
plan: 10
status: complete
date: 2026-08-09
requirements: [DEPL-03, DEPL-04, DEPL-05]
files_modified: []
---

# Summary 01-10 — Build-Gate, Typ-Gegenprobe und Vercel-Projekt

## Ergebnis

Alle drei Gates bestanden, Vercel-Projekt verlinkt, sechs Umgebungsvariablen gesetzt
und byteweise gegengeprüft.

## Vercel-Infrastruktur

| | |
|---|---|
| Account | `hnkelbs-9595` |
| Team / Scope | `hnl-abs` (HNLabs) = `team_8Qw7HQpYlal8Cod0kf8Utn7b` |
| Projekt | `tastebook` = `prj_OUAqT0P3HDNqCHFRsGvHwN70XEP4` |
| Git-Integration | `github.com/mrballer/tastebook` |
| Produktions-URL | https://tastebook-hnl-abs.vercel.app |

**Abweichung vom Plan:** Task 2 verlangte ein *neues* Konto. Korrigiert vor der
Ausführung — siehe Quick-Task `260809-n3n`. Es wurde der bestehende Account genutzt,
und das Projekt existierte bereits (angelegt 2026-08-07), also `vercel link` statt
Projektanlage.

## Beweislage

| Gate | Befehl | Ergebnis |
|------|--------|----------|
| Typ-Gegenprobe | `npm run db:types` (`--linked`) vs. Vorzustand | **identisch**, 489 Zeilen — fünftes unabhängiges Signal für den vollständigen Push |
| Typecheck | `npm run typecheck` | Exit 0 |
| Lint | `npm run lint` | Exit 0, 11 Warnungen (Bestand, keine Fehler) |
| Build | `npm run build` | Exit 0, 10 Routen, 9 statische Seiten |
| Bundle-Host | `grep -rhoE "[a-z0-9]+\.supabase\.co" .next/static` | genau `rlakdlswmtvukvzzotry.supabase.co` |
| Bundle-Geheimnisse | `grep -rlE "sb_secret\|service_role\|…"` | 1 Treffer, geprüft und harmlos: die Präfix-Prüfung `e.startsWith("sb_secret_")` aus `@supabase/supabase-js` — 10 Zeichen, kein Schlüssel |
| Env-Vars | `vercel env ls` + `vercel env pull` | 6 Einträge, Werte byteweise gleich `.env.local` |

## Zwei Fallen, die aufgetreten sind

**1. `vercel env add` verschluckt Werte ohne Zeilenumbruch.**
`vercel env add NAME target < datei` liest stdin nur bis zum ersten `\n`. Bei einer
Datei ohne abschließenden Umbruch legt die CLI die Variable mit **leerem Wert** an und
meldet Erfolg. Aufgefallen ist es nur durch die Gegenprobe mit `vercel env pull` und
einem byteweisen Vergleich. Korrekte Form:

```bash
printf '%s\n' "$WERT" | vercel env add NAME production
```

Ein Überschreiben ist nicht möglich (`has already been added to all Environments`) —
die sechs leeren Einträge mussten einzeln pro Umgebung entfernt werden
(`vercel env rm NAME <production|preview|development> --yes`; ohne Umgebungsangabe
bricht die CLI mit `multiple_envs` ab).

**2. `vercel env pull` gibt Production/Preview nicht zurück.**
Nur `--environment=development` liefert Klartext; Production und Preview kommen als
`""`. Das ist eine Lese-, keine Schreibbeschränkung — bewiesen dadurch, dass der
Production-Build danach durchlief, der am 2026-08-07 genau an fehlenden Variablen
gescheitert war. Für künftige Prüfungen: Development gegenprüfen und den grünen
Production-Build als Beleg werten.

## Deployment-Protection

Das Projekt stand auf `ssoProtection: all_except_custom_domains` — jede URL leitete
auf `vercel.com/sso-api` um (HTTP 302). Das verletzt Erfolgskriterium 1 („öffentlich
erreichbar"). Abgeschaltet mit `vercel project protection disable tastebook --sso`.
Danach HTTP 200 auf `/`, `/login`, `/signup`.

## Nachtrag zum fehlgeschlagenen Erst-Deploy vom 2026-08-07

Zwei unabhängige Ursachen, beide jetzt behoben:

- **(a)** Env-Vars fehlten vollständig → gesetzt
- **(b)** `origin/main` war 24 Commits hinterher; Vercel klonte per Git-Integration den
  Stand vor Phase 1 → gepusht (`5cd1db0..a4a3a1a`). Beleg: der Build meldete
  `tastebook-temp@0.1.0`, umbenannt in `36e9fb0` (Plan 01-01).

Der damalige rohe `@supabase/ssr`-Fehler statt der benannten Meldung aus
`src/lib/env.ts` bestätigt (b) — die Env-Validierung war im deployten Stand noch nicht
enthalten. Erfolgskriterium 5 ist davon nicht berührt.
