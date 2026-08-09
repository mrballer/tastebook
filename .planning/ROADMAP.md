# Roadmap: Tastebook

## Overview

Der Weg zum Ziel führt über genau eine unteilbare Weichenstellung am Anfang: das Schema. Die App existiert, ist aber nie deployed worden — es gibt nirgends eine Datenbank mit diesem Schema und damit nirgends Daten. Das ist das letzte Fenster, in dem die Migration kostenlos umgeschrieben werden kann; nach dem ersten `supabase db push` wird jede Korrektur dauerhaft teuer. Phase 1 nutzt dieses Fenster: eine saubere, korrekt benannte Baseline-Migration mit halben Sternen als `numeric(2,1)`, rekursionsfreien Admin-Regeln, pfadgebundenen Bild-Rechten und allen Importfeldern (Stadt, Koordinaten, Besuchsdatum, „würde wieder hingehen", OSM-Referenz) — angewendet auf ein frisches Supabase-Projekt und live deployed auf Vercel.

Darauf bauen die restlichen fünf Phasen auf. Phase 2 baut das Bewertungs-Primitiv genau einmal (die heutigen Emoji-Symbole lassen sich physisch nicht halb füllen) und bringt Restaurant-Schreibvorgänge auf einen sicheren Server-Pfad, inklusive optionaler OpenStreetMap-Hilfe beim Anlegen. Phase 3 verlagert Suchen, Filtern, Sortieren und Blättern in die Datenbank — Pagination und serverseitige Filterzähler zusammen, weil das eine ohne das andere die Zahlen auf der Seite still verfälscht. Phase 4 importiert die 400+ Restaurants des Kollegen. Phase 5 macht die Sache schön — bewusst zuletzt, weil sie ein stabiles Sternchen-Bauteil (Phase 2) und echte 400 Datensätze (Phase 4) zum Gegen-Designen braucht. Phase 6 sammelt die Ideen für die nächste Ausbaustufe.

Kernwert der gesamten Roadmap: Am Ende ist das Tastebook des Kollegen öffentlich, schön und durchsuchbar im Netz.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [ ] **Phase 1: Fundament & Go-Live** - Sauberes Schema, gehärtete Zugriffsregeln, frisches Supabase-Projekt, App live unter Vercel-URL
- [ ] **Phase 2: Halbe Sterne & Restaurant-Erfassung** - Bewertungs-Primitiv einmal richtig gebaut, sicherer Schreibpfad, optionale OpenStreetMap-Hilfe
- [ ] **Phase 3: Browsen bei 400+ Restaurants** - Serverseitiges Suchen, Filtern, Sortieren, Blättern mit korrekten Gesamtzahlen
- [ ] **Phase 4: Datenimport der 400+ Restaurants** - PowerPoint → Vorlage → Nachpflege durch den Kollegen → einmaliger Import
- [ ] **Phase 5: Design & Aushängeschild** - Entwürfe zur Auswahl, konsequente Umsetzung, Featured-Tastebook auf der Startseite
- [ ] **Phase 6: Feature-Exploration** - Dokumentierter Ideenspeicher für die nächste Ausbaustufe

## Phase Details

### Phase 1: Fundament & Go-Live
**Goal**: Die App läuft öffentlich unter einer Vercel-URL gegen ein frisches, eigenständiges Supabase-Projekt — mit einem Schema, das halbe Sterne und alle Importfelder bereits kennt und dessen Zugriffsregeln geprüft sind.
**Depends on**: Nothing (first phase)
**Requirements**: FOUND-01, FOUND-02, FOUND-03, FOUND-04, FOUND-05, FOUND-06, FOUND-07, FOUND-08, FOUND-09, FOUND-10, DEPL-01, DEPL-02, DEPL-03, DEPL-04, DEPL-05, BROW-08
**Success Criteria** (what must be TRUE):
  1. Die App ist unter einer öffentlichen Vercel-URL erreichbar, und dort funktioniert der komplette Weg end-to-end: Registrierung → Admin-Freigabe → Tastebook anlegen → Restaurant anlegen → Bild hochladen → öffentliche Tastebook-Seite. Auch zwei gleichzeitige Registrierungen mit identischem Wunsch-Slug führen beide zu einem funktionierenden Konto.
  2. Das Schema kennt halbe Sterne und alle Importfelder: Die Datenbank lehnt eine Bewertung von 3,7 ab und nimmt 3,5 an, Bewertungen dürfen leer bleiben, und Stadt, Koordinaten, Besuchsdatum, „würde wieder hingehen" sowie eine OpenStreetMap-Referenz sind speicherbar.
  3. Ein Admin kann Profile, Tastebooks und Restaurants bearbeiten, ohne dass ein Rekursionsfehler auftritt, und ein archiviertes Restaurant ist über seinen Direktlink für Fremde nicht mehr sichtbar, für seinen Besitzer weiterhin schon — beides durch einen automatisierten Datenbanktest belegt.
  4. Ein eingeloggter Nutzer kann Bilder ausschließlich im Ordner seines eigenen Tastebooks anlegen, ersetzen und löschen — fremde Ordner sind für ihn schreibgeschützt.
  5. Ein Entwickler bringt die App lokal gegen das neue Projekt zum Laufen (dokumentiertes Setup, `.env.example` im Repo); eine fehlende Umgebungsvariable erzeugt eine benannte Fehlermeldung statt eines undurchsichtigen Laufzeitfehlers, und Abfrageergebnisse sind typisiert statt `any`.
**Plans**: 11 Plaene in 8 Wellen

Plans:
- [x] 01-01-PLAN.md - Werkzeugkette, Abhaengigkeiten und Repo-Setup (Docker-Gate, Supabase-CLI, npm-Skripte, .env.example, README)
- [x] 01-02-PLAN.md - Verifikations- und Smoke-Skripte (scripts/verify-schema.sql, scripts/smoke-concurrent-signup.mts)
- [x] 01-03-PLAN.md - Baseline-Migration (One-Shot-Schema) inkl. lokaler Generalprobe
- [x] 01-04-PLAN.md - pgTAP-Fundament: Helfer, Schema-, Slug- und Hygiene-Beweise
- [x] 01-05-PLAN.md - pgTAP: Admin-Rekursion, Archiv-Sichtbarkeit, Storage-Pfadbindung
- [x] 01-06-PLAN.md - Supabase-Projekt anlegen und One-Shot-Push mit positiver Verifikation
- [x] 01-07-PLAN.md - Typgenerierung, Env-Modul und Client-Verdrahtung
- [x] 01-08-PLAN.md - Null-sichere Bewertungen und any-Bereinigung
- [x] 01-09-PLAN.md - Slug-Modul, Signup-Pfad und Admin-RPC
- [x] 01-10-PLAN.md - Build-Gate, Typ-Gegenprobe und Vercel-Projekt
- [ ] 01-11-PLAN.md - Deployment und End-to-End-Abnahme *(Deployment live, manuelle Abnahme offen)*
**Blocked by (extern)**: Der User muss ein neues Supabase-Konto/Projekt und ein neues Vercel-Konto/Projekt anlegen. Ohne beides kann die Phase geplant, aber nicht abgeschlossen werden.
**Notes**:
- Zwei stille Blocker liegen hier und müssen vor dem ersten echten `db push` erledigt sein: (a) neue Supabase-Projekte vergeben keine `anon`-Keys mehr, nur noch `sb_publishable_…` — drei Dateien (`src/lib/supabase/client.ts`, `server.ts`, `middleware.ts`) lesen aber `NEXT_PUBLIC_SUPABASE_ANON_KEY` mit Non-Null-Assertion und werfen gegen das frische Projekt; (b) `supabase/migrations/001_initial_schema.sql` fehlt das vorgeschriebene 14-stellige `YYYYMMDDHHMMSS_`-Präfix — `db push` überspringt die Datei stillschweigend, meldet Erfolg und deployt gegen eine leere Datenbank.
- Das Schema-Squash-Fenster ist **jetzt**. Nach dem ersten `db push` ist es dauerhaft geschlossen. Ab dann gilt: nur noch additive Migrationen, keine Schema-Änderungen über den Dashboard-SQL-Editor.
- `supabase gen types` läuft nach jeder schema-berührenden Phase erneut, nicht nur hier.
- Vorab zu entscheiden (bestimmt die Migration): öffentlicher vs. privater Storage-Bucket; ob zwei Restaurants im selben Tastebook denselben Namen tragen dürfen (Ketten-Filialen) — davon hängt die Form der Eindeutigkeits-Prüfung ab.
- BROW-08 (archivierte Restaurants) liegt hier statt in Phase 3, weil es eine reine Policy-Frage ist: eine zweite, strengere Policy neben `USING (true)` bewirkt nichts (permissive Policies werden ODER-verknüpft) — die Regel muss beim Neuschreiben direkt richtig formuliert werden.

### Phase 2: Halbe Sterne & Restaurant-Erfassung
**Goal**: Halbe Sterne sind überall eingebbar, sichtbar und korrekt formatiert, und ein Restaurant anzulegen läuft über einen sicheren Server-Pfad — mit optionaler OpenStreetMap-Hilfe, die nie zur Voraussetzung wird.
**Depends on**: Phase 1
**Requirements**: RATE-01, RATE-02, RATE-03, RATE-04, RATE-05, ADDR-01, ADDR-02, ADDR-03
**Success Criteria** (what must be TRUE):
  1. Nutzer vergibt beim Anlegen und Bearbeiten für alle fünf Kriterien halbe Stufen (1,0 / 1,5 / … / 5,0) und sieht sie danach auf Karte, Detailseite und Dashboard als halb gefüllte Sterne wieder — 4,5 ist von 5,0 auf einen Blick unterscheidbar.
  2. Die Bewertungseingabe ist auf dem Handy mit dem Daumen treffsicher bedienbar und per Tastatur in 0,5er-Schritten steuerbar.
  3. Zahlenwerte erscheinen überall in deutscher Schreibweise mit genau einer Nachkommastelle (4,5), und fehlende Bewertungen werden als „–" dargestellt statt als 0 Sterne — sie verfälschen keinen Durchschnitt.
  4. Beim Anlegen kann der Nutzer nach dem Restaurantnamen suchen, einen Vorschlag übernehmen und danach jedes vorausgefüllte Feld noch ändern; das Anlegen funktioniert genauso vollständig ohne die Suche (rein manuelle Eingabe).
  5. Die Herkunft der übernommenen Daten (OpenStreetMap) ist auf der Seite genannt, wo sie erscheinen.
**Plans**: TBD
**Research at plan time**: Ja — für die Halbe-Sterne-Eingabe existiert keine brauchbare Fertigkomponente (drei untersuchte Bibliotheken sind entweder nur lesend-fraktional oder beim Klick ganzzahlig). Klickzonen, Tastatursteuerung und Trefferflächengrößen sind offen.
**Notes**:
- Das Bewertungs-Bauteil wird hier **einmal** gebaut, mit stabilem Prop-Vertrag. Die heutige Darstellung nutzt Emoji-Glyphen (⭐🍽️💁🕯️💶 in `src/components/rating-display.tsx`), die sich nicht halb füllen lassen — Ersatz durch zwei gestapelte, per Breite beschnittene SVGs. Phase 5 gestaltet dieses Bauteil um, baut es nicht neu.
- Drei latente Bugs im Bestand werden hier scharf: `{rating}.0` rendert „4.5.0", `i < rating` zeigt 4,5 als fünf volle Sterne, und die Filter-Zähler runden anders als der Filter selbst filtert.
- Die 0,5er-Arithmetik und die Validierung gehören in je ein gemeinsam genutztes Modul — die Import-Pipeline (Phase 4) muss dieselben Regeln importieren können, sonst importiert sie 400 Zeilen, die die Oberfläche danach nicht bearbeiten kann.
- OpenStreetMap ist bewusst eine Bequemlichkeit, nie eine Abhängigkeit. Google Places ist raus: die Nutzungsbedingungen verbieten das dauerhafte Speichern von Namen und Adressen (siehe `.planning/research/GOOGLE-MAPS.md`).
**UI hint**: yes

### Phase 3: Browsen bei 400+ Restaurants
**Goal**: Die öffentliche Tastebook-Seite bleibt bei 400+ Restaurants schnell und ehrlich: Suche, Filter, Sortierung und Blättern laufen in der Datenbank, und jede angezeigte Zahl stimmt.
**Depends on**: Phase 2
**Requirements**: BROW-01, BROW-02, BROW-03, BROW-04, BROW-05, BROW-06, BROW-07
**Success Criteria** (what must be TRUE):
  1. Die öffentliche Tastebook-Seite lädt bei 400+ Restaurants zügig und zeigt eine begrenzte Seite statt aller Einträge; beim Blättern erscheint kein Restaurant doppelt und keines fällt heraus.
  2. Die Zahl an jedem Filter zeigt die Gesamttreffer und stimmt exakt mit der Trefferzahl nach dem Klick überein; die Kennzahl-Kacheln zählen über alle Treffer, nicht nur über die sichtbare Seite.
  3. Der Bewertungsfilter arbeitet in fünf Stufen „ab N Sternen" und passt zu halben Sternen — „ab 4 Sternen" liefert auch die 4,5er-Restaurants.
  4. Nutzer kann nach Stadt filtern und die Liste sortieren (u.a. Bewertung, Name, zuletzt besucht).
  5. Suche, Filter, Sortierung und Seitenzahl stehen in der URL: Ein geteilter Link zeigt beim Empfänger dieselbe Ansicht, und der Zurück-Button führt mit einem Klick zur vorherigen Seite zurück statt einmal pro getipptem Buchstaben.
**Plans**: TBD
**Research at plan time**: Ja — Signaturen und Rückgabeform der Datenbank-Funktionen (`search_restaurants`, `tastebook_facets`), ihr Zusammenspiel mit `supabase gen types` sowie die genaue Zähl-Logik der Filterstufen sind Umsetzungsentscheidungen ohne eine einzige richtige Antwort.
**Notes**:
- Pagination und serverseitige Filterzählung müssen **zusammen** kommen. `src/components/search-and-filter.tsx` berechnet Filterzähler und Kennzahl-Kacheln heute aus der vollständig geladenen Liste; sobald nur `.range()` dazukommt, werden daraus stillschweigend „Zähler dieser Seite" — mit falschen Zahlen auf der Aushängeschild-Seite.
- Sortierung braucht immer einen eindeutigen Zweitschlüssel: Beim Massenimport teilen sich hunderte Zeilen denselben `created_at` auf die Mikrosekunde — der klassische Auslöser für doppelte und fehlende Zeilen beim Blättern.
- PostgREST kappt Antworten still bei 1000 Zeilen, ohne Fehler. Ein Filter auf eine eingebettete Tabelle filtert ohne `!inner` außerdem nur die Kind-Einträge, nicht die Restaurants.
**UI hint**: yes

### Phase 4: Datenimport der 400+ Restaurants
**Goal**: Die 400+ Restaurants des Kollegen sind vollständig, unverfälscht und korrekt bewertet in seinem Tastebook — über eine gestufte Pipeline mit menschlicher Kontrollstufe in der Mitte.
**Depends on**: Phase 2 (gemeinsame Validierung und Schreibpfad); Phase 1 (endgültiges Schema)
**Requirements**: DATA-01, DATA-02, DATA-03, DATA-04, DATA-05, DATA-06, DATA-07, DATA-08, ADDR-04
**Success Criteria** (what must be TRUE):
  1. Die Extraktionsgenauigkeit aus der PowerPoint ist an einer Stichprobe von ~30 zufälligen Einträgen von Hand geprüft und dokumentiert, **bevor** die Pipeline darauf aufbaut — das Ergebnis entscheidet, ob Bewertungen übernommen werden oder von Hand nachgetragen werden müssen.
  2. Der Kollege hat eine verständliche Spreadsheet-Vorlage mit Ausfüllhinweisen, in der er Lücken schließen und Fehler korrigieren kann; Adressen und Städte sind darin, wo eindeutig zuordenbar, bereits ergänzt.
  3. Ein Trockenlauf meldet vor jedem Schreibvorgang Dubletten, unbekannte Küchen/Stile/Tags, fehlende Pflichtfelder und Kodierungsprobleme — geschrieben wird erst nach einem sauberen Durchlauf.
  4. Nach dem Import sind alle 400+ Restaurants im Tastebook des Kollegen sichtbar und korrekt bewertet: Umlaute stehen richtig da („Café Grün" heißt danach „Café Grün"), Bewertungen mit ,5 sind auch danach ,5, und jedes Restaurant hat mindestens eine Küche.
  5. Ein zweiter Import-Lauf ändert weder Anzahl noch Inhalt — er erzeugt keine Dubletten.
**Plans**: TBD
**Blocked by (extern)**: Die PowerPoint-Datei des Kollegen liegt noch nicht vor. **Nur die Extraktionsstufe ist davon blockiert** — Vorlage, Validierung und Ladeprogramm hängen allein am Spaltenvertrag aus Phase 1 und können parallel zu Phase 2/3 gebaut werden. Danach folgt eine zweite, unbestimmt lange Wartezeit: der Kollege füllt die Vorlage aus.
**Research at plan time**: Ja — frühere Extraktionsversuche haben nur teilweise funktioniert (Bewertungen teils als Bilder eingebettet). Die Abwägung OCR vs. Bilderkennung vs. manuelle Eingabe ist erst nach der 30er-Stichprobe entscheidbar; das Pipeline-Design darf vorher nicht festgezurrt werden.
**Notes**:
- **Genauigkeits-Schranke:** Liegt die Fehlerquote der extrahierten Bewertungen über ~5 %, ist die Extraktion nur noch eine Layout-Hilfe und alle 400 Bewertungen brauchen menschliche Eingabe. Besser in Woche 1 wissen als in Woche 4.
- Bewertungen werden **nie** erfunden. Fehlende Werte bleiben leer (das Schema erlaubt es seit Phase 1) und erscheinen als „–".
- `.xlsx` direkt einlesen, kein CSV: Deutsches Excel schreibt `;` als Trenner und `,` als Dezimalzeichen — `parseFloat("4,5")` ergibt `4` und vernichtet jeden halben Stern still über den gesamten Datensatz. Achtung: `npm i xlsx` installiert die bekannt verwundbare Version 0.18.5; die Recherche empfiehlt Alternativen.
- Offene Entscheidung zu DATA-07: Die Anforderung sagt „legt Küchen, Stile und Tags automatisch an bzw. ordnet sie zu" — die Recherche rät beim automatischen **Anlegen** ausdrücklich ab (`Italienisch` / `italienisch` / `Italien` verschmutzen die globale Taxonomie für alle künftigen Nutzer). Vorschlag zur Klärung bei der Planung: Zuordnung automatisch, Neuanlage nur über eine vorher freigegebene Zuordnungsliste.
- Der Import läuft einmalig lokal vom Entwicklerrechner. Der Geheimschlüssel gehört niemals in die Vercel-Umgebung.

### Phase 5: Design & Aushängeschild
**Goal**: Tastebook sieht deutlich schöner und schicker aus, und das Tastebook des Kollegen steht als Aushängeschild auf der Startseite — gestaltet gegen 400 echte Restaurants, nicht gegen fünf Testeinträge.
**Depends on**: Phase 4 (echtes Datenvolumen), Phase 2 (stabiler Prop-Vertrag des Bewertungs-Bauteils)
**Requirements**: DSGN-01, DSGN-02, DSGN-03, DSGN-04, DSGN-05, DSGN-06
**Success Criteria** (what must be TRUE):
  1. User und Kollege können 2–3 Entwürfe im Browser durchklicken und sich auf dieser sichtbaren Grundlage gemeinsam für eine Richtung entscheiden.
  2. Die gewählte Richtung ist auf Startseite, Tastebook-Seite, Detailseite und Dashboard durchgängig umgesetzt — kein sichtbarer Bruch zwischen den Bereichen.
  3. Das Tastebook des Kollegen ist auf der Startseite prominent als Aushängeschild dargestellt und von dort direkt erreichbar.
  4. Restaurant-Karten ohne Foto sehen bewusst gut aus — der Regelfall nach dem Import, nicht die Ausnahme, und nicht wie ein Ladefehler.
  5. Die Seite ist auf dem Handy vollwertig bedienbar, und Bilder werden optimiert ausgeliefert (kein spürbarer Layout-Sprung beim Laden, keine Originaldateien über die Leitung).
**Plans**: TBD
**Notes**:
- Das Bewertungs-Bauteil aus Phase 2 wird **umgestaltet, nicht neu gebaut**. Wird es zweimal gebaut, driften die Füllmathematik und die deutsche Zahlenformatierung auseinander.
- Die OpenStreetMap-Nennung aus Phase 2 muss die Design-Umstellung überleben — sie ist eine Auflage, keine Fußnote.
**UI hint**: yes

### Phase 6: Feature-Exploration
**Goal**: Die nächste Ausbaustufe ist vorbereitet: ein strukturierter Ideenspeicher, aus dem die nächste Milestone-Planung ohne erneutes Brainstorming starten kann.
**Depends on**: Phase 5 (kann bei Kapazität auch parallel dazu laufen — reine Dokumentationsarbeit ohne Code-Abhängigkeit)
**Requirements**: EXPL-01
**Success Criteria** (what must be TRUE):
  1. Es existiert ein dokumentierter Ideenspeicher für die nächste Ausbaustufe (Social, Feeds, Folgen, mehrere Tastebooks pro Nutzer, abgeleitete Bestenlisten) mit grober Aufwands- und Nutzeneinschätzung je Idee.
  2. Die Ideen sind nach Kosten und Risiko geordnet, sodass die nächste Milestone-Planung direkt an der Liste ansetzen kann, statt neu zu sammeln.
**Plans**: TBD
**Notes**: Kommentare stehen bewusst am Ende jeder Social-Reihenfolge — sie tragen dauerhafte Moderationskosten.

## Parallelisierung

Die Konfiguration erlaubt Parallelarbeit. Sinnvoll parallelisierbar ist:

- **Phase 4, Stufen 2–4** (Vorlage bauen, Validierung, Ladeprogramm) können während Phase 2/3 entstehen — sie hängen nur am Spaltenvertrag aus Phase 1. Nur die Extraktionsstufe wartet auf die Datei. So folgt auf „PowerPoint ist da" Stundenarbeit statt Wochenarbeit.
- **Phase 6** ist reine Dokumentation und kann jederzeit neben Phase 5 laufen.
- **Nicht parallelisierbar:** Phase 1 blockiert alles. Innerhalb von Phase 2 sollte der Umbau des Formulars auf den Server-Pfad vor der Bewertungseingabe landen, sonst wird die Eingabe zweimal geschrieben.

## Externe Abhängigkeiten

| Was | Blockiert | Von wem |
|-----|-----------|---------|
| Neues Supabase-Konto + Projekt | Phase 1 (Abschluss) | User |
| Neues Vercel-Konto + Projekt | Phase 1 (Abschluss) | User |
| PowerPoint-Datei | Phase 4, nur Extraktionsstufe | Kollege |
| Ausgefüllte Spreadsheet-Vorlage | Phase 4, Ladestufe | Kollege |
| Design-Entscheidung aus 2–3 Entwürfen | Phase 5 (Umsetzung) | User + Kollege |

## Progress

**Execution Order:**
Phasen laufen in numerischer Reihenfolge: 1 → 2 → 3 → 4 → 5 → 6

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Fundament & Go-Live | 10/11 | In progress — live unter https://tastebook-hnl-abs.vercel.app, manuelle Abnahme offen | - |
| 2. Halbe Sterne & Restaurant-Erfassung | 0/TBD | Not started | - |
| 3. Browsen bei 400+ Restaurants | 0/TBD | Not started | - |
| 4. Datenimport der 400+ Restaurants | 0/TBD | Not started | - |
| 5. Design & Aushängeschild | 0/TBD | Not started | - |
| 6. Feature-Exploration | 0/TBD | Not started | - |

---
*Roadmap erstellt: 2026-08-07*
*Granularität: standard · 6 Phasen · 47 von 47 v1-Anforderungen zugeordnet*
