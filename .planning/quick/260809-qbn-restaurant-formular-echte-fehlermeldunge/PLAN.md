---
quick_id: 260809-qbn
slug: restaurant-formular-echte-fehlermeldunge
date: 2026-08-09
type: quick
---

# Restaurant-Formular: echte Fehlermeldungen, URL-Normalisierung, optionale Felder

## Auslöser

Der User kann kein Restaurant anlegen. Die Oberfläche meldet nur „Ein Fehler ist
aufgetreten." Beweislage: `select count(*) from restaurants` = 0 auf dem Live-Projekt.

## Befund 1 — die Fehlermeldung wird verschluckt (Ursache der Blindheit)

`src/components/restaurant-form.tsx:291-296`

```ts
catch (err) {
  const message =
    err instanceof Error && err.message ? err.message : "Ein Fehler ist aufgetreten.";
```

Supabase-js wirft bei `throw error` einen **`PostgrestError`** — ein einfaches Objekt
mit `{ message, details, hint, code }`, **kein `Error`-Exemplar**. `err instanceof Error`
ist damit immer `false`, der echte Text wird jedes Mal verworfen. Jeder DB-Fehler sieht
gleich aus.

## Befund 2 — URL-Constraint ohne Entsprechung im Formular (Ursache des Fehlschlags)

Die DB verlangt bei `website` und `google_maps_url` zwingend ein Schema:

```sql
check (website is null or website ~* '^https?://')
```

Gegen die Live-DB geprüft: `www.pizzeria.de` → abgelehnt, `pizzeria.de` → abgelehnt,
`https://pizzeria.de` → ok. Das Formular hat dort ein reines Textfeld ohne `type="url"`,
ohne Prüfung, ohne Präfix-Ergänzung (`restaurant-form.tsx:487-491`). Die DB-Regel bleibt
wie sie ist — sie schützt gegen `javascript:`-URIs auf allen drei Schreibpfaden. Das
Formular muss den Nutzer dorthin führen.

## Befund 3 — Pflichtfelder, die keine sein sollten

Anweisung des Users: „alles was nicht wichtig ist oder nicht definiert, einfach auch
optional."

- Bewertungen sind mit `3` vorbelegt (`restaurant-form.tsx:118-132`) → das Formular
  **erfindet** Bewertungen. Das ist der aufgeschobene Punkt **D-5**, offiziell Phase 2,
  laut STATE.md „muss zwingend vor dem Import in Phase 4 gefixt sein".
- Mindestens eine Küchenkategorie ist harte Pflicht (`restaurant-form.tsx:194-197`).

Die Datenbank erlaubt bei beidem NULL bzw. keine Zeile. `rating-display.tsx` ist bereits
vollständig null-sicher (Plan 01-08, zeigt „–") — die Anzeigeseite muss **nicht**
angefasst werden.

## Aufgaben

- [ ] T1 — Fehler-Normalisierung: `PostgrestError` erkennen, `message` + `details` +
      `hint` + `code` anzeigen. Gilt für alle Schreibpfade des Formulars.
- [ ] T2 — URL-Normalisierung für `website` und `google_maps_url`: fehlendes Schema
      beim Absenden mit `https://` ergänzen, `type="url"` + `inputMode="url"` am Feld.
- [ ] T3 — Bewertungen optional: Vorbelegung `3` → `null`, `RatingInput` bekommt eine
      Möglichkeit zum Zurücksetzen. Keine erfundenen Werte mehr (D-5).
- [ ] T4 — Küchenkategorie nicht mehr Pflicht.
- [ ] T5 — Stille Fehler bei Bild-Upload und Join-Tabellen sichtbar machen, soweit ohne
      Umbau möglich.

## Nicht-Ziele

- Kein Umbau auf halbe Sterne — das ist Phase 2 mit eigener Recherche.
- Keine Änderung an den DB-Constraints.
- Kein Umbau auf einen Server-Schreibpfad (ebenfalls Phase 2).

## Verifikation

1. `npm run typecheck` und `npm run lint` → Exit 0
2. `npm run build` → Exit 0
3. Restaurant anlegen mit `www.xyz.de` im Website-Feld → wird als `https://www.xyz.de`
   gespeichert statt abgelehnt
4. Restaurant anlegen ganz ohne Bewertungen und ohne Küche → gelingt, Anzeige zeigt „–"
5. Ein bewusst provozierter DB-Fehler zeigt den echten Constraint-Namen
