---
quick_id: 260809-qbn
slug: restaurant-formular-echte-fehlermeldunge
date: 2026-08-09
status: complete
files_modified:
  - src/components/restaurant-form.tsx
  - .planning/phases/01-fundament-go-live/deferred-items.md
---

# Summary — Restaurant-Formular: Fehler sichtbar, URLs tolerant, Felder optional

## Die zwei echten Bugs

**1. Jede Datenbankmeldung wurde verworfen.**

```ts
err instanceof Error && err.message ? err.message : "Ein Fehler ist aufgetreten."
```

Supabase wirft einen `PostgrestError` — ein einfaches Objekt `{ message, details, hint,
code }`, **kein `Error`-Exemplar**. Die Bedingung war damit ausnahmslos falsch. Ersetzt
durch `describeError()`, das auf die **Form** prüft statt auf den Typ und
`message — details — hint (code)` zusammensetzt. Deckt `PostgrestError` und
`StorageError` gleichermaßen ab.

**2. Die URL-Constraint hatte keine Entsprechung im Formular.**

Die DB verlangt `website ~* '^https?://'`. Das Feld war ein reines Textfeld ohne
Prüfung. `www.pizzeria.de` → Constraint-Fehler, und wegen Bug 1 ohne jeden Hinweis
worauf. `normalizeUrl()` ergänzt jetzt beim Absenden `https://`, wenn kein Schema da ist.

Ein **fremdes** Schema (`mailto:`, `javascript:`, `ftp:`) wird bewusst **nicht** zu
`https://` umgebogen — das würde die Absicht verfälschen. Es geht unverändert an die DB,
die es sichtbar ablehnt. Die Regel bleibt, wo sie hingehört.

Am Feld steht `inputMode="url"`, **nicht** `type="url"`: letzteres würde
`www.beispiel.de` schon im Browser abweisen, bevor die Normalisierung überhaupt läuft —
also genau das Gegenteil des Ziels.

## Optionale Felder (Anweisung des Users)

| Feld | vorher | jetzt |
|------|--------|-------|
| Küchenkategorie | harte Pflicht, Abbruch mit Meldung | optional |
| Alle 5 Bewertungen | mit `3` vorbelegt → **erfundene Werte** | leer, zweiter Klick auf denselben Stern entfernt sie wieder |
| Adresse, Website, Maps, Notizen | optional | optional, jetzt zusätzlich `.trim()` |

Pflicht bleibt allein der **Name** (`not null` in der DB).

## D-5 erledigt — aus Phase 2 vorgezogen

`|| 3` → `?? null`, `RatingInput` nimmt `number | null`, Anzeige `–` statt `{value}.0`.
Damit erfindet das Formular keine Bewertungen mehr — laut STATE.md die Bedingung dafür,
dass der Import in Phase 4 keine 400 falschen Bewertungen erbt.

Geprüft: **alle** Verbraucher waren bereits null-sicher (Plan 01-08) — `dashboard/page.tsx:99`
und `[slug]/page.tsx:96` filtern vor der Mittelwertbildung, `search-and-filter.tsx:152`
guardet, `rating-display.tsx` zeigt `–`. Das Formular war die letzte Stelle. Die Anzeigeseite
musste nicht angefasst werden.

## Weitere stille Fehler geschlossen

- Bild-Upload: gab bei Fehlschlag die alte URL zurück und sah aus wie Erfolg. Meldet jetzt
  „Bild konnte nicht hochgeladen werden — Das Restaurant selbst wurde gespeichert." und
  rollt das bereits angelegte Restaurant bewusst **nicht** zurück.
- `restaurant_cuisines/_styles/_tags`: delete und insert prüften ihr `error` nie.
- `handleAddCuisine`: schluckte den Fehler beim Anlegen einer neuen Kategorie.

Die drei Join-Tabellen sind bewusst **ausgeschrieben statt in einer Schleife**:
`supabase.from()` erwartet ein Literal aus der Tabellen-Union, eine generische Schleife
hätte `any` erzwungen und die Typisierung aus Plan 01-07 wieder aufgegeben. Erster Versuch
mit Schleife scheiterte im Typecheck — korrekt so.

## Verifikation

```
npm run typecheck  -> Exit 0
npm run lint       -> Exit 0, 10 Warnungen (vorher 11; die ungenutzte
                      error-Variable ist weg, weil sie jetzt ausgewertet wird)
npm run build      -> Exit 0
```

Offen für den User am lebenden System: Restaurant mit `www.xyz.de` anlegen (muss als
`https://www.xyz.de` landen), sowie eines ganz ohne Bewertungen und ohne Küche.

## Nicht angefasst

Halbe Sterne, Server-Schreibpfad und die OpenStreetMap-Hilfe bleiben Phase 2. Die
DB-Constraints wurden nicht verändert.
