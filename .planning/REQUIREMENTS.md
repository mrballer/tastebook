# Requirements: Tastebook

**Defined:** 2026-08-07
**Core Value:** Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz.

## v1 Requirements

Anforderungen für den Go-Live. Jede ist genau einer Roadmap-Phase zugeordnet.

### Fundament (Schema & Sicherheit)

- [ ] **FOUND-01**: Die Migration ist als einzelne, saubere Baseline-Datei mit gültigem Supabase-Zeitstempel-Präfix (`YYYYMMDDHHMMSS_`) neu geschrieben, sodass `supabase db push` sie tatsächlich anwendet
- [ ] **FOUND-02**: Bewertungen sind als `numeric(2,1)` mit Wertebereich 1,0–5,0 in 0,5er-Schritten modelliert (alle fünf Kriterien)
- [ ] **FOUND-03**: Bewertungsspalten erlauben Leerwerte in der Datenbank (für Import-Lücken), das Anlege-Formular verlangt sie aber
- [ ] **FOUND-04**: Admin-Rechteprüfung läuft über eine `SECURITY DEFINER`-Funktion mit gepinntem `search_path`, sodass keine RLS-Rekursion mehr auftreten kann (alle drei betroffenen Tabellen)
- [ ] **FOUND-05**: Alle RLS-Policies sind performant formuliert (`(select auth.uid())`, `TO authenticated`-Klauseln) und vermeiden Joins in Policy-Ausdrücken
- [ ] **FOUND-06**: Bild-Uploads sind pfad-gebunden — ein eingeloggter Nutzer kann nur eigene Bilder schreiben und löschen, nicht fremde überschreiben
- [ ] **FOUND-07**: Das Schema erfasst zusätzlich Stadt, Koordinaten, Besuchsdatum, „würde wieder hingehen" und eine OpenStreetMap-Referenz
- [ ] **FOUND-08**: Doppelte Tastebook-Slugs und doppelte Tastebooks pro Besitzer sind durch Datenbank-Constraints ausgeschlossen; die Registrierung schlägt bei Slug-Kollision nicht mehr fehl
- [ ] **FOUND-09**: Join-Tabellen haben Indizes für Filterabfragen nach Küche, Stil und Tag
- [ ] **FOUND-10**: Ein automatisierter Datenbanktest weist nach, dass die RLS-Rekursion behoben ist und Zugriffsregeln greifen

### Deployment (Neue Infrastruktur)

- [ ] **DEPL-01**: Ein neues, eigenständiges Supabase-Projekt ist aufgesetzt und die Baseline-Migration ist erfolgreich angewendet
- [ ] **DEPL-02**: Die App authentifiziert sich mit dem aktuellen Supabase-Publishable-Key-Format (neue Projekte vergeben keine `anon`-Keys mehr)
- [ ] **DEPL-03**: Die App ist auf einem neuen Vercel-Projekt deployed und unter einer Vercel-URL öffentlich erreichbar
- [ ] **DEPL-04**: Lokale Entwicklung läuft gegen das neue Supabase-Projekt (dokumentiertes Setup, `.env.example` im Repo)
- [ ] **DEPL-05**: TypeScript-Typen werden aus dem Datenbankschema generiert und der Supabase-Client ist typisiert (keine `any`-Zugriffe mehr auf Abfrageergebnisse)

### Bewertungen (Halbe Sterne)

- [ ] **RATE-01**: Nutzer kann beim Anlegen und Bearbeiten für alle fünf Kriterien halbe Stufen vergeben (1,0 / 1,5 / … / 5,0)
- [ ] **RATE-02**: Die Sterne-Darstellung zeigt halbe Sterne korrekt an (SVG-basiert, kein Emoji) — auf Karten, Detailseite und Dashboard
- [ ] **RATE-03**: Die Eingabe ist auf dem Handy bedienbar (ausreichend große Treffflächen) und per Tastatur nutzbar
- [ ] **RATE-04**: Zahlenwerte werden konsistent in deutscher Schreibweise mit einer Nachkommastelle angezeigt (4,5 statt 4.5.0)
- [ ] **RATE-05**: Fehlende Bewertungen (aus dem Import) werden als „–" dargestellt statt als 0 Sterne und verfälschen keine Durchschnitte

### Browsen & Suchen (400+ Restaurants)

- [ ] **BROW-01**: Die öffentliche Tastebook-Seite lädt bei 400+ Restaurants schnell (serverseitige Begrenzung statt Alles-Laden)
- [ ] **BROW-02**: Filter nach Küche und Stil laufen in der Datenbank statt im Anwendungscode
- [ ] **BROW-03**: Die Zähler an den Filtern und die Kennzahl-Kacheln zeigen korrekte Gesamtwerte, nicht nur die der aktuell sichtbaren Seite
- [ ] **BROW-04**: Bewertungsfilter arbeitet mit „ab N Sternen" (fünf Stufen), passend zu halben Sternen
- [ ] **BROW-05**: Nutzer kann die Liste sortieren (z.B. Bewertung, Name, zuletzt besucht)
- [ ] **BROW-06**: Nutzer kann nach Stadt filtern
- [ ] **BROW-07**: Suche und Filter bleiben beim Blättern erhalten und sind per URL teilbar
- [ ] **BROW-08**: Archivierte Restaurants sind nicht mehr über einen Direktlink öffentlich einsehbar

### Datenimport (400+ Restaurants)

- [ ] **DATA-01**: Aus der PowerPoint des Kollegen sind Restaurantdaten extrahiert und in eine Spreadsheet-Vorlage überführt
- [ ] **DATA-02**: Die Extraktionsgenauigkeit ist an einer Stichprobe von ~30 Einträgen von Hand geprüft und dokumentiert, bevor die Import-Pipeline gebaut wird
- [ ] **DATA-03**: Der Kollege erhält eine verständliche Spreadsheet-Vorlage mit Ausfüllhinweisen, in der er Lücken nachpflegen und Fehler korrigieren kann
- [ ] **DATA-04**: Das Import-Werkzeug liest die Tabelle direkt ein, ohne dass deutsche Umlaute oder Komma-Dezimalzahlen (4,5) beschädigt werden
- [ ] **DATA-05**: Der Import prüft alle Zeilen vor dem Schreiben und zeigt einen Trockenlauf mit Fehlerbericht, bevor Daten geschrieben werden
- [ ] **DATA-06**: Der Import ist wiederholbar, ohne Duplikate zu erzeugen (erneuter Lauf aktualisiert statt zu verdoppeln)
- [ ] **DATA-07**: Der Import legt Küchen, Stile und Tags automatisch an bzw. ordnet sie bestehenden zu
- [ ] **DATA-08**: Nach dem Import sind alle 400+ Restaurants im Tastebook des Kollegen sichtbar und korrekt bewertet

### Restaurant-Erfassung (OpenStreetMap-Unterstützung)

- [ ] **ADDR-01**: Beim Anlegen eines Restaurants kann der Nutzer nach dem Namen suchen und einen Vorschlag übernehmen — Adresse, Stadt, Koordinaten und ggf. Website/Telefon werden vorausgefüllt
- [ ] **ADDR-02**: Alle automatisch befüllten Felder bleiben frei editierbar, und das Anlegen funktioniert vollständig ohne die Suche (manuelle Eingabe wie bisher)
- [ ] **ADDR-03**: Die Datenquelle wird wie vorgeschrieben auf der Seite genannt
- [ ] **ADDR-04**: Beim Import werden fehlende Adressen und Städte, wo eindeutig zuordenbar, automatisch ergänzt

### Design & Startseite

- [ ] **DSGN-01**: Es gibt 2–3 klickbare Design-Entwürfe als Entscheidungsgrundlage für User und Kollege
- [ ] **DSGN-02**: Die gewählte Richtung ist durchgängig auf Startseite, Tastebook-Seite, Detailseite und Dashboard umgesetzt
- [ ] **DSGN-03**: Das Tastebook des Kollegen ist auf der Startseite prominent als Aushängeschild dargestellt und verlinkt
- [ ] **DSGN-04**: Restaurant-Karten sehen auch ohne Foto gut aus (der Großteil der importierten Einträge wird keins haben)
- [ ] **DSGN-05**: Die Seite ist auf dem Handy vollwertig bedienbar
- [ ] **DSGN-06**: Bilder werden performant ausgeliefert (optimierte Bildkomponente statt roher Bild-Tags)

### Exploration

- [ ] **EXPL-01**: Es existiert ein dokumentierter Ideenspeicher für die nächste Ausbaustufe (Social, Feeds, Folgen, mehrere Tastebooks) mit grober Aufwands- und Nutzeneinschätzung

## v2 Requirements

Anerkannt, aber bewusst zurückgestellt — nicht Teil der aktuellen Roadmap.

### Social

- **SOCL-01**: Nutzer kann anderen Tastebooks folgen
- **SOCL-02**: Nutzer sieht einen Feed der Tastebooks, denen er folgt
- **SOCL-03**: Nutzer kann Restaurants aus fremden Tastebooks merken/speichern
- **SOCL-04**: Öffentliche Profilseite mit Statistiken des Kurators

### Erweiterte Inhalte

- **CONT-01**: Nutzer kann mehrere Tastebooks anlegen (z.B. nach Stadt oder Thema)
- **CONT-02**: Mehrere Bilder pro Restaurant
- **CONT-03**: Kartenansicht aller Restaurants eines Tastebooks
- **CONT-04**: Abgeleitete Bestenlisten („Top 25", „Beste je Küche") als teilbare Seiten
- **CONT-05**: Nutzer kann Restaurants endgültig löschen (heute nur archivieren)

### Komfort

- **CONV-01**: Anmeldung über Google
- **CONV-02**: Eigene Domain
- **CONV-03**: Passwort-Zurücksetzen per E-Mail-Link

## Out of Scope

| Feature | Reason |
|---------|--------|
| Google-Maps-Datenübernahme | Nutzungsbedingungen verbieten das dauerhafte Speichern von Namen, Adressen und Bewertungen; nur `place_id` wäre erlaubt. Compliant umgesetzt wäre es zudem unbezahlbar. OpenStreetMap ersetzt es vollwertig. |
| Fremde Bewertungen / Crowd-Ratings | Tastebook ist bewusst die Stimme *eines* Kurators — Durchschnittswerte anderer würden den Kern verwässern |
| Kommentare, Likes, Gamification | Verwässert das Kuratoren-Konzept, hoher Moderationsaufwand |
| Kartenansicht (v1) | Koordinaten kommen ins Schema, die Kartendarstellung selbst ist Aufwand ohne Kernnutzen — v2 |
| Wiederkehrender Self-Service-Import-Assistent | Der Import ist ein einmaliger, von uns durchgeführter Vorgang; danach pflegt der Kollege online |
| Mobile App | Web-first; die Seite ist mobil vollwertig bedienbar |
| Kompletter Rewrite | Geprüft und verworfen — bestehender Stack ist bereits aktuell |
| Endgültiges Löschen von Restaurants | Archivieren genügt für v1, verhindert versehentlichen Datenverlust |

## Traceability

| Requirement | Phase | Status |
|-------------|-------|--------|
| FOUND-01 | Phase 1 | Pending |
| FOUND-02 | Phase 1 | Pending |
| FOUND-03 | Phase 1 | Pending |
| FOUND-04 | Phase 1 | Pending |
| FOUND-05 | Phase 1 | Pending |
| FOUND-06 | Phase 1 | Pending |
| FOUND-07 | Phase 1 | Pending |
| FOUND-08 | Phase 1 | Pending |
| FOUND-09 | Phase 1 | Pending |
| FOUND-10 | Phase 1 | Pending |
| DEPL-01 | Phase 1 | Pending |
| DEPL-02 | Phase 1 | Pending |
| DEPL-03 | Phase 1 | Pending |
| DEPL-04 | Phase 1 | Pending |
| DEPL-05 | Phase 1 | Pending |
| BROW-08 | Phase 1 | Pending |
| RATE-01 | Phase 2 | Pending |
| RATE-02 | Phase 2 | Pending |
| RATE-03 | Phase 2 | Pending |
| RATE-04 | Phase 2 | Pending |
| RATE-05 | Phase 2 | Pending |
| ADDR-01 | Phase 2 | Pending |
| ADDR-02 | Phase 2 | Pending |
| ADDR-03 | Phase 2 | Pending |
| BROW-01 | Phase 3 | Pending |
| BROW-02 | Phase 3 | Pending |
| BROW-03 | Phase 3 | Pending |
| BROW-04 | Phase 3 | Pending |
| BROW-05 | Phase 3 | Pending |
| BROW-06 | Phase 3 | Pending |
| BROW-07 | Phase 3 | Pending |
| DATA-01 | Phase 4 | Pending |
| DATA-02 | Phase 4 | Pending |
| DATA-03 | Phase 4 | Pending |
| DATA-04 | Phase 4 | Pending |
| DATA-05 | Phase 4 | Pending |
| DATA-06 | Phase 4 | Pending |
| DATA-07 | Phase 4 | Pending |
| DATA-08 | Phase 4 | Pending |
| ADDR-04 | Phase 4 | Pending |
| DSGN-01 | Phase 5 | Pending |
| DSGN-02 | Phase 5 | Pending |
| DSGN-03 | Phase 5 | Pending |
| DSGN-04 | Phase 5 | Pending |
| DSGN-05 | Phase 5 | Pending |
| DSGN-06 | Phase 5 | Pending |
| EXPL-01 | Phase 6 | Pending |

**Coverage:**
- v1 requirements: 47 total (Korrektur: die frühere Angabe „44" hatte sich verzählt)
- Mapped to phases: 47 ✓
- Unmapped: 0

**Zuordnungen mit Begründung** (dort, wo die Phase nicht der Kategorie folgt):
- **BROW-08 → Phase 1** statt Phase 3: Rein eine RLS-Policy-Frage. Eine zweite, strengere Policy neben `USING (true)` bewirkt nichts, weil permissive Policies ODER-verknüpft werden — die Regel muss beim Neuschreiben der Baseline-Migration direkt richtig formuliert sein.
- **ADDR-01/02/03 → Phase 2**, **ADDR-04 → Phase 4**: Die OpenStreetMap-Suche im Anlege-Formular gehört zur Formular-Arbeit in Phase 2; das Nachfüllen fehlender Adressen und Städte ist dagegen eine Stufe der Import-Pipeline.

---
*Requirements defined: 2026-08-07*
*Last updated: 2026-08-07 nach Roadmap-Erstellung (Traceability befüllt, Gesamtzahl von 44 auf 47 korrigiert)*
