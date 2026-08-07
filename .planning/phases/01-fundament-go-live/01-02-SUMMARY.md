# Plan 01-02 — Summary

**Status:** Abgeschlossen
**Datum:** 2026-08-07

## Task 1 — `scripts/verify-schema.sql`

Positiver Schema-Nachweis als **genau ein** `select`-Statement mit zwölf skalaren Unterabfragen. Ein einziges Statement, weil RESEARCH-Annahme A4 (verarbeitet `supabase db query --file` mehrteilige Skripte?) unverifiziert ist — so wird das Risiko vollständig umgangen und die Ausgabe bleibt maschinell auswertbar.

| Spalte | Sollwert | Belegt |
|--------|---------:|--------|
| `cuisines` | 40 | Seeds wirklich eingespielt |
| `styles` | 6 | Seeds |
| `tags` | 5 | Seeds |
| `bucket` | 1 | Storage-Bucket angelegt |
| `pinned_definers` | 5 | alle `private.*`-Helfer haben gepinnten `search_path` |
| `unpinned_definers` | 0 | kein `SECURITY DEFINER` ohne `search_path` |
| `rls_tables` | 9 | RLS auf allen Tabellen aktiv |
| `auth_has_private` | true | `authenticated` darf `private.is_admin()` aufrufen |
| `anon_has_private` | false | `anon` bewusst nicht — Grant bleibt eng |
| `restaurants_select_policies` | 2 | BROW-08-Konstruktion; **1** hieße, `USING (true)` lebt noch |
| `policies_without_to` | 0 | FOUND-05: jede Policy hat eine `TO`-Klausel |
| `profiles_email_grants` | 0 | R1: das E-Mail-Leck ist zu |

Kommentarblock über dem Statement nennt alle Sollwerte in Spaltenreihenfolge, damit ein Mensch die Ausgabe ohne Nachschlagen prüfen kann. Keine DML, kein `begin`/`rollback` — reine Leseabfrage.

Verwendung später: `--local` in Plan 01-03 (Generalprobe), `--linked` in Plan 01-06 (nach dem einmaligen Push).

## Task 2 — `scripts/smoke-concurrent-signup.mts`

Beweist Erfolgskriterium 1 für den Teil, den pgTAP prinzipiell nicht abdecken kann: pgTAP läuft in **einer** Transaktion, echte Nebenläufigkeit ist dort nicht darstellbar. `050-signup-slug.sql` deckt nur den sequenziellen Fall ab.

**Der entscheidende Punkt der Umsetzung:** Die beiden `signUp()`-Promises werden angelegt und erst danach gemeinsam an `Promise.all` übergeben. Kein `await` pro Aufruf — sonst wäre der Test sequenziell und damit wertlos.

Ablauf:
1. Env-Variablen über eine `required()`-Hilfsfunktion — fehlt eine, benannter Fehler mit Variablenname und Exit 1
2. Lauf-Präfix aus `Date.now()`, damit wiederholte Läufe kollisionsfrei sind
3. Zwei Konten, **identischer** Wunsch-Slug, verschiedene `@example.invalid`-Adressen (RFC 6761, nicht zustellbar)
4. Beide Ergebnisse geprüft auf `error === null` und vorhandene `data.user.id`; bei Fehlschlag expliziter Hinweis, dass genau das der alte Slug-Kollisions-Bug ist
5. Profile nachgelesen mit `select("id, slug")` — **ohne** `email`, das ist ab dieser Phase per Spalten-GRANT gesperrt
6. Erwartung: zwei verschiedene Slugs, `<wunsch>` und `<wunsch>-2`; jede Abweichung → Exit 1 mit Ausgabe der tatsächlichen Werte
7. Zum Schluss Ausgabe beider Testkonto-Adressen zum manuellen Entfernen — das Skript löscht bewusst nicht selbst, das bräuchte den Secret-Key

Ohne TypeScript-Annotationen geschrieben, damit `node --check` als Syntax-Gate nutzbar bleibt. Die Endung `.mts` ist nur wegen ESM nötig (`.ts` scheitert ohne `"type": "module"`).

## Verifikation

| Kriterium | Ergebnis |
|-----------|----------|
| `scripts/verify-schema.sql`: genau ein Semikolon außerhalb von Kommentaren | ✅ 1 |
| Alle zwölf Spaltennamen vorhanden | ✅ |
| Kein `begin`/`rollback` | ✅ 0 |
| `node --check scripts/smoke-concurrent-signup.mts` | ✅ Exit 0 |
| `Promise.all` vorhanden, keine sequenziellen `await` | ✅ |
| Kein `ANON_KEY` | ✅ |
| Kein `SECRET_KEY` / `service_role` | ✅ |
| Kein `email` in der `profiles`-Abfrage | ✅ |
| `npx eslint scripts/smoke-concurrent-signup.mts` | ✅ Exit 0, keine Befunde |
| `npm run lint` (gesamtes Projekt) | ❌ Exit 1 — vorbestehend, siehe unten |

## Planabweichung — carry-forward

Das Akzeptanzkriterium „`npm run lint` endet mit Exit-Code 0" ist auch hier nicht erfüllbar, aus demselben Grund wie in Plan 01-01: Der projektweite Lint-Lauf war **bereits vor Beginn der Phase** rot (28 Fehler, alle `@typescript-eslint/no-explicit-any`, die bekannten 27 `any`-Stellen aus `CONCERNS.md`). Deren Beseitigung ist **Plan 01-08** zugeordnet.

Für die in diesem Plan neu entstandenen Dateien wurde Lint deshalb gezielt geprüft: `npx eslint scripts/smoke-concurrent-signup.mts` → Exit 0, keine Befunde. Die neuen Dateien tragen nichts zum roten Gesamtergebnis bei.

**Nach Plan 01-08 muss `npm run lint` → Exit 0 als Abnahmekriterium geprüft werden.**

## Noch nicht gelaufen

Beide Skripte sind bewusst noch **nicht** gegen eine Datenbank ausgeführt worden — das passiert planmäßig in 01-03 (lokal gegen `supabase start`) bzw. 01-06 und 01-11 (gegen das verknüpfte Projekt).
