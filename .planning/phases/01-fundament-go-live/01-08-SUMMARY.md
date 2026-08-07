---
phase: 01-fundament-go-live
plan: 08
subsystem: ui
tags: [typescript, react, nullable-ratings, postgrest, type-inference]

requires:
  - phase: 01-07
    provides: Database-Generic in den Client-Factories, generierte Schematypen
provides:
  - "npm run lint exit 0 — alle 27 any-Stellen aufgeloest (DEPL-05)"
  - "Null-sichere Durchschnitte: Nulls fallen aus Zaehler UND Nenner"
  - "rating-display.tsx mit number|null-Prop-Vertrag und en-dash-Darstellung"
  - "Deutsche Zahlenformatierung der Bewertungswerte (eine Nachkommastelle, Komma)"
  - "Dashboard laedt trotz Spalten-GRANTs auf profiles"
  - "Tastebook-Seite findet ein Profil auch bei grossgeschriebener URL"
affects: [01-09, 01-10, phase-02, phase-04]

tech-stack:
  added: []
  patterns:
    - "Type-Predicate-Filter statt Null-Koaleszenz beim Aggregieren"
    - "Prop-Typen aus Database[…][\"Row\"] ableiten statt any[]"

key-files:
  modified:
    - src/components/rating-display.tsx
    - src/components/restaurant-card.tsx
    - src/app/[slug]/page.tsx
    - src/app/dashboard/page.tsx
    - src/components/search-and-filter.tsx
    - src/app/page.tsx
    - src/app/[slug]/restaurant/[id]/page.tsx
    - src/app/dashboard/restaurant/[id]/edit/page.tsx
    - src/components/restaurant-form.tsx

key-decisions:
  - "Deutsche Zahlenformatierung (toFixed(1).replace('.', ',')) JETZT eingefuehrt statt in Phase 2 — Anweisung des Auftraggebers, deckt sich mit dem RESEARCH-Codebeispiel"
  - "RestaurantData-Rating-Felder in restaurant-form.tsx auf number|null verbreitert (blockierend), aber `|| 3` unangetastet gelassen"
  - "prefer-const-Fehler in dashboard/page.tsx:46 mitbehoben — er blockierte das Lint-Gate des Plans"
  - "`?? 0` in src/app/page.tsx:37 bleibt: es ist ein Restaurant-ZAEHLER, keine Bewertung"

patterns-established:
  - "Fehlende Bewertung = en-dash '–', niemals 0, niemals fuenf leere Sterne"
  - "Aggregation: const rated = xs.filter((r): r is typeof r & { rating_overall: number } => r.rating_overall !== null)"

requirements-completed: [DEPL-05, FOUND-03, DEPL-04]

duration: ~30min
completed: 2026-08-07
---

# Phase 01 Plan 08: Typ-Fallout und ehrliche Durchschnitte — Summary

**Alle 27 `any`-Annotationen sind weg, `npm run lint` faellt von 28 Fehlern auf 0, und eine fehlende Bewertung erscheint als „–" statt als erfundene Null — in Zaehler und Nenner.**

## Accomplishments

- **`npm run lint` → Exit 0** (vorher 28 Fehler). Das ist das Acceptance-Gate dieses Plans.
- **`npm run typecheck` → Exit 0** (die 10 TS2322 aus 01-07 sind geschlossen).
- **`{rating}.0` beseitigt.** Der Wert wird jetzt deutsch formatiert: `3.5` → **`3,5`**, `4` → **`4,0`**. Ohne den Fix haette eine `numeric(2,1)`-Bewertung als `3.5.0` gerendert.
- **`?? 0` existiert nirgends auf einer Bewertung.** Beide Durchschnitte filtern Nulls per Type-Predicate aus **Zaehler und Nenner**; der Rueckfall bleibt `"–"`.
- **`select("*")` auf `profiles` im Dashboard ersetzt** durch die explizite Liste `id, display_name, slug, is_approved` — ohne `email`.
- **`/Anna` findet jetzt Annas Tastebook** (`.eq("slug", slug.toLowerCase())`).

## Files Modified

| Datei | Was |
|-------|-----|
| `src/components/rating-display.tsx` | `rating: number \| null` in `RatingDisplayProps`, `OverallRating` und allen vier `SubRatings`-Props. Bei `null`: en-dash statt Sternenreihe (kein „0 von 5"-Eindruck), `label`-Zeile bleibt, damit das 2×2-Raster nicht springt. `formatRating()` ersetzt das hartcodierte `.0`. Emoji-Glyphen, Groessenklassen und die Labels „Küche/Service/Ambiente/Preis" wortgleich erhalten |
| `src/components/restaurant-card.tsx` | fuenf Rating-Props auf `number \| null`; sonst nichts |
| `src/app/[slug]/page.tsx` | Slug-Lowercase, null-sicherer `filteredAvg`, 9× `any` entfernt |
| `src/app/dashboard/page.tsx` | explizite `profiles`-Spaltenliste, null-sicherer `avgRating`, 9× `any` entfernt, `let tastebook` → `const` |
| `src/components/search-and-filter.tsx` | `restaurants: any[]` → `FilterableRestaurant[]` (aus `Database` abgeleitet); Null-Guard vor `Math.round` |
| `src/app/page.tsx` | 1× `any` entfernt |
| `src/app/[slug]/restaurant/[id]/page.tsx` | 3× `any` entfernt |
| `src/app/dashboard/restaurant/[id]/edit/page.tsx` | 3× `any` entfernt |
| `src/components/restaurant-form.tsx` | `catch (err: any)` → `catch (err)` mit `instanceof Error`-Pruefung; `RestaurantData`-Rating-Felder auf `number \| null` |

### Die beiden KPI-Bloecke — strukturell identisch geblieben

```ts
const rated = <liste>.filter(
  (r): r is typeof r & { rating_overall: number } => r.rating_overall !== null
);
const <avg> =
  rated.length > 0
    ? (rated.reduce((sum, r) => sum + r.rating_overall, 0) / rated.length)
        .toFixed(1)
        .replace(".", ",")
    : "–";
```

`filteredCount` / `totalRestaurants` / `filteredFavorites` / `favoriteCount` zaehlen weiterhin **alle** Restaurants — nur der Durchschnitt zaehlt anders.

## Verifikation

| Gate | Ergebnis |
|------|----------|
| `npm run lint` | **Exit 0** — 11 Probleme, 0 Fehler, 11 Warnungen ✅ |
| `npm run typecheck` | **Exit 0**, 0 Fehler ✅ |
| `npm run db:test:local` | Files=7, Tests=126, **Result: PASS** ✅ |
| `grep -rnE ': any\|as any\|any\[\]' src/app src/components` | **leer** ✅ |
| `grep -c '{rating}.0' src/components/rating-display.tsx` | 0 ✅ |
| `grep -c '?? 0'` in `[slug]/page.tsx` und `dashboard/page.tsx` | 0 / 0 ✅ |
| `grep -rn '?? 0' src/` | **1 Treffer**, `src/app/page.tsx:37` — Restaurant-**Zaehler**, keine Bewertung (Begruendung unten) ✅ |
| en-dash vorhanden, kein `n/a`, kein em-dash `—` in `rating-display.tsx` | ✅ |
| `rating_overall !== null` in beiden KPI-Bloecken | ✅ |
| `slug.toLowerCase()` in `[slug]/page.tsx` | ✅ |
| `select("*")` auf `profiles` in `dashboard/page.tsx` | nicht mehr vorhanden ✅ |
| `eslint-disable-next-line` in `search-and-filter.tsx` erhalten | ✅ (1 Stueck, siehe Abweichung 4) |
| `rating_overall || 3` in `restaurant-form.tsx` unveraendert | ✅ |

### Laufzeitbeleg fuer den Spalten-GRANT-Fallout

Gegen den lokalen PostgREST mit dem Publishable Key (`anon`):

| Anfrage | Antwort |
|---------|---------|
| `GET /rest/v1/profiles?select=*` | **42501** `permission denied for table profiles` |
| `GET /rest/v1/profiles?select=email` | **42501** `permission denied for table profiles` |
| `GET /rest/v1/profiles?select=id,display_name,slug,is_approved` | **HTTP 200** |

Der Wechsel auf die explizite Spaltenliste war also keine Vorsichtsmassnahme, sondern die Reparatur eines sicheren Ausfalls.

## Deviations from Plan

### 1. [Anweisung des Auftraggebers] Deutsche Zahlenformatierung jetzt statt in Phase 2

Der Plan sagt: *„die deutsche Zahlenformatierung … ist RATE-04 in Phase 2 — hier nur den offensichtlich falschen Suffix beseitigen, keine Formatierungslogik einfuehren."* Der Auftraggeber hat ausdruecklich verlangt: *„Fix the number formatting (German: one decimal, comma)."*

Umgesetzt als sechs Zeilen in `rating-display.tsx`:

```ts
function formatRating(value: number) {
  return value.toFixed(1).replace(".", ",");
}
```

und dieselbe Kette in beiden Durchschnitten. Das deckt sich mit dem Codebeispiel in RESEARCH (Zeilen 1679–1692), das `.toFixed(1).replace(".", ",")` bereits so zeigt. **Kein Halbstern-SVG, keine 0,5-Eingabe, keine Tastaturbedienung** — die Scope-Grenze zu Phase 2 haelt.

### 2. [Rule 3 — blockierend] `RestaurantData` in `restaurant-form.tsx` verbreitert

`src/app/dashboard/restaurant/[id]/edit/page.tsx` reicht `restaurant.rating_overall` (jetzt `number | null`) an `RestaurantForm` weiter. Die fuenf Rating-Felder in `RestaurantData` waren `number` → **5× TS2322**, ohne Fix kein gruener Typecheck. Verbreitert auf `number | null`.

**`restaurant?.rating_overall || 3` (Zeilen 116–128) ist unangetastet** — siehe Phase-2-Uebertrag.

### 3. [Rule 3 — blockierend] `prefer-const` in `dashboard/page.tsx:46`

`let { data: tastebook }` wird nie neu zugewiesen. ESLint meldete `prefer-const` als **Fehler** — einer der 28. Ohne den Fix waere `npm run lint` nicht auf Exit 0 gekommen, also war es Teil des Acceptance-Gates. Auf `const` umgestellt.

### 4. Planangabe korrigiert: eine, nicht zwei `eslint-disable`-Stellen

Der Plan spricht von *„die beiden `eslint-disable-next-line react-hooks/exhaustive-deps`-Stellen"* in `search-and-filter.tsx`. Tatsaechlich existiert in `HEAD` **genau eine** (`git show HEAD:… | grep -c` → 1). Sie ist erhalten.

### 5. Kommentartexte umformuliert, damit die literalen Grep-Gates greifen

Zwei Kommentare enthielten zunaechst wortwoertlich `?? 0` bzw. einen em-dash `—` und haetten die Gates `grep -c '?? 0'` und `! grep -q '—'` faelschlich ausgeloest. Inhalt identisch, Formulierung angepasst.

### 6. `?? 0` in `src/app/page.tsx:37` bleibt bewusst stehen

```ts
const restaurantCount = tb.restaurants?.[0]?.count ?? 0;
```

Das ist eine **Aggregatzaehlung** von PostgREST (`restaurants(count)`), keine Bewertung. „Kein Eintrag" bedeutet hier tatsaechlich „null Restaurants" — die Koaleszenz erfindet nichts. Das Verbot aus dem Scope-Fence zielt ausschliesslich auf Bewertungen.

## Typisierung: keine Stelle mit Umstrukturierungsbedarf

Der Plan verlangt, jede Stelle namentlich zu nennen, die sich nicht ohne echte Umstrukturierung typisieren liess. **Es gab keine.** Alle 26 inferierten Callback-Annotationen liessen sich ersatzlos loeschen; die defensiven `?.` / `?.some()` / `.filter(Boolean)`-Ketten bleiben unter den generierten Typen korrekt und liefern `string[]`. Die 27. Stelle (`search-and-filter.tsx:13`) ist eine Prop und bekam den benannten Typ:

```ts
type FilterableRestaurant = Pick<RestaurantRow, "is_favorite" | "rating_overall"> & {
  restaurant_cuisines?: { cuisine_categories: { name: string } | null }[];
  restaurant_styles?: { style_categories: { name: string } | null }[];
};
```

**Kein `as any`, kein `@ts-expect-error`, kein `@ts-ignore` wurde eingefuehrt.**

## Phase-2-Uebertrag (verbindlich, vor Phase 4 zu erledigen)

### P2-A — `restaurant-form.tsx:119–131`: `|| 3` erfindet eine Bewertung

```ts
const [ratingOverall, setRatingOverall] = useState(restaurant?.rating_overall || 3);
```

Beim Bearbeiten eines **importierten** Restaurants ohne Bewertung setzt das Formular stillschweigend eine **3** — und speichert sie beim naechsten Absenden fest. In Phase 1 gibt es keine Importdaten, also kein akuter Schaden. **Muss vor Phase 4 (Import) behoben sein.** Ein Warnkommentar steht jetzt direkt ueber den Feldern in `RestaurantData`.

Zusatzhinweis: `|| 3` schluckt ausserdem eine echte `0`. Bei `numeric(2,1)`-Bewertungen mit erlaubtem Minimum 0,5 ist das derzeit folgenlos, gehoert aber in dieselbe Reparatur.

### P2-B — `restaurant-form.tsx:82`: `RatingInput` rendert `{value}.0`

Derselbe Bug wie der in `rating-display.tsx` behobene. **Bewusst nicht angefasst**, weil der Scope-Fence das Eingabe-Widget ausdruecklich Phase 2 (RATE-01..05) zuweist. Heute harmlos, weil das Widget nur ganzzahlige Werte 1–5 erzeugt — sobald ein Restaurant mit 3,5 bearbeitet wird, zeigt das Formular **`3.5.0`**. Mit dem Halbstern-Widget zwingend mitzuerledigen.

## Migrationsaenderungen

**Keine.** pgTAP durchgehend 126 Tests / PASS.

## Threat Model — Umsetzungsstand

| Threat ID | Status | Nachweis |
|-----------|--------|----------|
| T-08-01 Erfundene Bewertungen durch `?? 0` | mitigiert | Type-Predicate-Filter in beiden KPI-Bloecken; Grep-Gate leer auf allen Bewertungspfaden |
| T-08-02 Dashboard bricht durch `select("*")` | mitigiert | Explizite Spaltenliste; 42501-Verhalten empirisch gegen PostgREST belegt |
| T-08-03 `email` schleicht sich in die Spaltenliste | mitigiert | Selektiert werden nur `id, display_name, slug, is_approved`; datenbankseitig wuerde der Spalten-GRANT `email` ohnehin ablehnen (belegt) |
| T-08-04 Tastebook unter grossgeschriebener URL | mitigiert | `.eq("slug", slug.toLowerCase())` |
| T-08-05 Typ-Umgehung per `as any` | mitigiert | Grep-Gate leer; keine Stelle brauchte eine Umgehung |

## Offene Punkte / unbelegt

- **Die en-dash-Darstellung ist statisch, nicht visuell belegt.** Dass eine unbewertete Zeile im Browser als „–" erscheint, braucht ein Restaurant mit `rating_overall = null` in der lokalen DB und einen Blick auf die Seite. Kandidat fuer einen Checkpoint in 01-10.
- **`i < rating` fuellt bei 3,5 vier Sterne.** Die Sternenreihe rundet weiterhin auf. Das ist genau RATE-01..03 (Halbstern-Darstellung) und **ausdruecklich Phase 2** — hier nicht angefasst.

## Self-Check: PASSED

Alle neun in `files_modified` genannten Dateien sind geaendert und im Arbeitsbaum vorhanden; `npm run typecheck`, `npm run lint` und `npm run db:test:local` wurden nach der letzten Aenderung erneut ausgefuehrt.

_Commits werden vom Orchestrator erstellt; dieser Lauf hat auftragsgemaess nicht committet._
