# Phase 1: Fundament & Go-Live - Context

**Gathered:** 2026-08-07
**Status:** Ready for planning
**Source:** Projekt-Initialisierungsgespräch + Research (STACK / ARCHITECTURE / PITFALLS / GOOGLE-MAPS)

<domain>
## Phase Boundary

Diese Phase liefert: ein sauberes, einmalig neu geschriebenes Datenbankschema, gehärtete Zugriffsregeln, ein frisches eigenständiges Supabase-Projekt, ein neues Vercel-Projekt und die öffentlich erreichbare, funktionierende App.

Diese Phase liefert **nicht**: Halbe-Sterne-Eingabe/-Darstellung in der Oberfläche (Phase 2 — hier wird nur das *Schema* dafür vorbereitet), serverseitiges Filtern/Blättern (Phase 3), Datenimport (Phase 4), Design-Überarbeitung (Phase 5).

Warum diese Phase unteilbar ist: Das Schema-Fenster und der erste `db push` sind dasselbe Ereignis. Die App war nie deployed, es existieren nirgends Daten — das ist die letzte Gelegenheit, die Migration kostenlos umzuschreiben. Ein halb fertiges Schema zu pushen schließt das Fenster.

</domain>

<decisions>
## Implementation Decisions

### Migration & Schema

- **LOCKED**: Die bestehende `supabase/migrations/001_initial_schema.sql` wird durch **eine** neue Baseline-Migration ersetzt (Squash), nicht durch eine zusätzliche Fix-Migration ergänzt. Begründung: App nie deployed, null Daten, Fenster schließt beim ersten Push.
- **LOCKED**: Der Dateiname bekommt das von der Supabase-CLI geforderte 14-stellige `YYYYMMDDHHMMSS_`-Präfix. Ohne das überspringt `supabase db push` die Datei stillschweigend und meldet Erfolg.
- **LOCKED**: Bewertungen sind `numeric(2,1)`, nicht verdoppelte Ganzzahlen. Wertebereich 1,0–5,0, nur 0,5er-Schritte (Check-Constraint gegen 3,7).
- **LOCKED**: Alle fünf Bewertungsspalten sind in der Datenbank **nullable**. Der Import aus der PowerPoint hat sicher Lücken; Werte werden niemals erfunden. Die Pflicht zur Vollständigkeit gehört ins Anlege-Formular (Phase 2), nicht in die Datenbank.
- **LOCKED**: Zusätzliche Spalten in dieser Migration: Stadt, Koordinaten (Breite/Länge), Besuchsdatum (existiert bereits als `last_visited_at`), „würde wieder hingehen" (Ja/Nein), OpenStreetMap-Referenz. Begründung: Nach dem Import kostet jede vergessene Spalte ~400 manuelle Nachträge.
- **LOCKED**: Ab dieser Phase gilt: nur noch additive Migrationen. Keine Schema-Änderungen über den Supabase-Dashboard-SQL-Editor (erzeugt Drift zwischen Migrationsdateien und echtem Schema).

### Zugriffsregeln (RLS)

- **LOCKED**: Admin-Prüfung läuft über eine `SECURITY DEFINER`-Funktion mit gepinntem `search_path`. Die heutigen Admin-Policies fragen `profiles` innerhalb von Policies **auf** `profiles` ab → Postgres-Endlos-Rekursion. Alle drei betroffenen Tabellen (`profiles`, `tastebooks`, `restaurants`) müssen umgestellt werden — nur eine zu fixen lässt die Rekursion über die anderen erreichbar.
- **LOCKED**: `LANGUAGE sql` ist für diese Funktion zulässig. Die verbreitete Behauptung, SQL-Funktionen würden inline expandiert und verlören den Definer-Kontext, wurde gegen den PostgreSQL-Quellcode widerlegt (`inline_function()` bricht bei `prosecdef` ab).
- **LOCKED**: Alle Policies werden performant formuliert: `(select auth.uid())` statt nacktem `auth.uid()`, explizite `TO authenticated`-Klauseln, keine Joins in Policy-Ausdrücken. Belegte Effekte laut Supabase-Benchmarks: 179ms→9ms, 170ms→<0,1ms, 178.000ms→12ms.
- **LOCKED**: Archivierte Restaurants dürfen über einen Direktlink für Fremde nicht mehr sichtbar sein, für den Besitzer weiterhin schon. Wichtig: Eine zweite, strengere Policy **neben** `USING (true)` bewirkt nichts — permissive Policies werden ODER-verknüpft. Die Regel muss direkt richtig formuliert werden.
- **LOCKED**: Bild-Uploads sind pfad-gebunden — ein Nutzer schreibt, ersetzt und löscht nur im Ordner seines eigenen Tastebooks. Heute darf jeder eingeloggte Nutzer jede Datei im gemeinsamen Bucket überschreiben.
- **LOCKED**: Es muss auch eine DELETE-Regel für Bilder geben (fehlt heute komplett → verwaiste Dateien für immer).
- **NOTE**: `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY` schlägt seit Supabases Schema-Restriktionen (April 2025) mit Fehler 42501 fehl — nicht versuchen.

### Registrierung & Eindeutigkeit

- **LOCKED**: Doppelte Slugs dürfen die Registrierung nicht mehr scheitern lassen. Heute leitet der Trigger den Slug aus dem E-Mail-Präfix ab → Kollision → Unique-Verletzung → Registrierung schlägt fehl. Zwei gleichzeitige Registrierungen mit gleichem Wunsch-Slug müssen beide zu einem funktionierenden Konto führen.
- **LOCKED**: `tastebooks.owner_id` bekommt eine Eindeutigkeitsprüfung. Ohne sie können zwei Tastebooks pro Besitzer entstehen, was die `.single()`-Abfragen an drei Stellen zum Fehler bringt.
- **LOCKED**: Eindeutigkeitsprüfungen auf Slugs sind case-insensitiv.
- **LOCKED**: `handle_new_user()` bekommt einen gepinnten `search_path`.

### Deployment

- **LOCKED**: Eigenständiges Supabase-Projekt, **nicht** die Vercel-Marketplace-Integration. Grund: volle Kontrolle, getrennte Abrechnung, jederzeit von Vercel lösbar.
- **LOCKED**: Die App muss auf das aktuelle Supabase-Schlüsselformat umgestellt werden. Neue Projekte vergeben seit November 2025 **keine** `anon`-Keys mehr, nur noch `sb_publishable_…`. Drei Dateien lesen heute `NEXT_PUBLIC_SUPABASE_ANON_KEY` mit Non-Null-Assertion: `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, `src/lib/supabase/middleware.ts`. Gegen das frische Projekt würden sie zur Laufzeit werfen.
- **LOCKED**: Fehlende Umgebungsvariablen müssen eine benannte Fehlermeldung erzeugen statt eines undurchsichtigen Laufzeitfehlers (heute: `!`-Assertion).
- **LOCKED**: `.env.example` gehört ins Repo, lokales Setup wird dokumentiert.
- **LOCKED**: Kein `vercel.json` und kein `vercel.ts` anlegen — die App braucht beides nicht (Zero-Config), und Vercel erlaubt ohnehin nur eines von beiden.
- **LOCKED**: Deployment auf eine Vercel-URL. Keine eigene Domain in v1.

### Typisierung

- **LOCKED**: TypeScript-Typen werden aus dem Schema generiert (`supabase gen types`) und die Supabase-Client-Factories werden generisch typisiert. Heute existiert `src/types/database.ts` von Hand gepflegt, wird aber nie an den Client übergeben → 27 `any`-Stellen in 7 Dateien.
- **LOCKED**: Die Typgenerierung läuft nach **jeder** schema-berührenden Phase erneut, nicht nur hier. Ein npm-Skript dafür einrichten.

### Test

- **LOCKED**: Ein automatisierter Datenbanktest weist nach, dass (a) die Rekursion tot ist, (b) Admin-Zugriff funktioniert, (c) archivierte Restaurants für Fremde unsichtbar sind, (d) Bild-Pfad-Bindung greift. Das Projekt hat heute keinerlei Tests; dies ist der höchstwertige erste Testinvest, weil die Rekursion der kritische Blocker des Projekts ist.

### Claude's Discretion

- Konkrete Benennung der neuen Spalten und der Helper-Funktion (Schema/Namensraum)
- Struktur und Testframework des Datenbanktests (pgTAP wurde in der Recherche empfohlen)
- Aufteilung in Pläne und Wellen
- Ob die Env-Var-Validierung als eigenes Modul oder inline erfolgt
- Reihenfolge innerhalb der Migration
- Ob `getClaims()` statt `getUser()` im Session-Refresh genutzt wird (Recherche empfahl es zur Vermeidung eines Auth-Server-Roundtrips pro Anfrage — Verfügbarkeit auf `@supabase/ssr ^0.9.0` prüfen)

</decisions>

<resolved_decisions>
## Nach der Recherche entschieden (2026-08-07)

- **LOCKED — Storage-Bucket bleibt öffentlich.** Tastebook ist ein öffentliches Restaurantverzeichnis, die Bilder sollen gesehen werden. Öffentlich = Auslieferung über CDN ohne Policy-Auswertung; privat würde signierte URLs mit Ablauf erzwingen (Extra-Call pro Bild, Konflikt mit `next/image` in Phase 5). Bewusst mitentschieden: Die SELECT-Policy ist dadurch für den Lesepfad wirkungslos — wer den Pfad kennt, sieht das Bild auch bei archiviertem Restaurant. Akzeptabel, weil Pfade UUID/UUID sind. Die SELECT-Policy bleibt trotzdem bestehen, weil `upsert: true` sie braucht. Zusätzlich: `file_size_limit` und `allowed_mime_types` serverseitig setzen.

- **LOCKED — Keine Namens-Eindeutigkeit erzwingen.** Ketten-Filialen sind legitim. Der ursprüngliche Vorschlag „Name + Adresse mit `coalesce`" ist ausdrücklich verworfen: Beim Import haben viele Zeilen keine Adresse, `coalesce(address,'')` macht daraus für alle denselben Wert → zwei adresslose Filialen blockieren sich gegenseitig und lassen den 400-Zeilen-Import platzen. Stattdessen: partieller Unique-Index auf die OSM-Referenz (`where osm_id is not null`), partieller Unique-Index auf Name+Adresse (`where address is not null and btrim(address) <> ''`), plus ein nicht-eindeutiger Index auf den normalisierten Namen für den Dubletten-Report im Import-Trockenlauf.

- **LOCKED — Docker wird installiert** (OrbStack). Damit laufen die pgTAP-Tests über `supabase test db`, und — wichtiger — die Migration kann lokal geprobt werden, bevor sie einmalig auf das echte Projekt geht. Bei einem One-Shot-Schema ist das der eigentliche Gewinn. Der Docker-freie Fallback (`supabase db query --linked --file` + Prüfung auf `^not ok`) bleibt als dokumentierte Rückfallebene bestehen, ist aber nicht der Zielzustand.

- **LOCKED — Das E-Mail-Leck wird in dieser Phase mitgefixt (R1).** `profiles` ist heute inklusive Spalte `email` öffentlich lesbar (`GET /rest/v1/profiles?select=email` liefert jedem anonymen Besucher alle Adressen) — bei einem deutschen Produkt DSGVO-relevant. Lösung über Spalten-GRANTs (RLS ist zeilen-, nicht spaltenbasiert): `revoke select on public.profiles from anon, authenticated`, dann gezieltes `grant select (…)` ohne `email`. Für das Admin-Panel eine `SECURITY DEFINER`-RPC mit Admin-Prüfung, und `src/app/admin/page.tsx` + `src/components/admin-user-list.tsx` darauf umstellen. PostgREST respektiert Spalten-Privilegien.

- **LOCKED — „Confirm email" wird deaktiviert (R8).** Supabases eingebauter Mailversand liefert nur an Projekt-Teammitglieder und erlaubt 2 Mails/Stunde. Mit aktiver Bestätigungspflicht (Standard) bekäme der Kollege nie eine Bestätigungsmail und käme nicht rein — Erfolgskriterium 1 würde scheitern. Die Admin-Freigabe (`is_approved`) erfüllt dieselbe Schutzfunktion. Der Hinweistext in `src/app/signup/page.tsx` muss entsprechend umformuliert werden.

- **LOCKED — Zusätzlich in die Migration aufgenommen:** `import_ref` mit partiellem Unique-Index (Phase 4 braucht genau das für Idempotenz) und `phone` (ADDR-01 in Phase 2 verlangt Telefon-Vorbefüllung; `website` existiert, `phone` nicht). Beides jetzt zwei Zeilen, später eine Extra-Migration.

- **LOCKED — Kein `CREATE DOMAIN` für Bewertungen.** `supabase gen types` bildet eigene Domains auf `unknown` ab und würde DEPL-05 brechen. Stattdessen `numeric(2,1)` mit inline CHECK-Constraints.

</resolved_decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Recherche zu dieser Phase
- `.planning/research/PITFALLS.md` — 20 Fallstricke mit Warnsignalen und Phasenzuordnung; besonders die RLS-, Migrations- und Deployment-Abschnitte
- `.planning/research/STACK.md` — Schlüsselformat-Blocker, `numeric`-Typabbildung, Werkzeugempfehlungen
- `.planning/research/ARCHITECTURE.md` — Empfohlene Baureihenfolge, DAL-Grenze, `private`-Schema-Grants
- `.planning/research/SUMMARY.md` — Zusammenfassung aller vier Rechercherichtungen

### Bestandsaufnahme
- `.planning/codebase/CONCERNS.md` — Verifizierte Bestandsprobleme mit Datei- und Zeilenangaben
- `.planning/codebase/STACK.md` — Aktueller Stack und Konfiguration
- `.planning/codebase/ARCHITECTURE.md` — Bestehende Architektur und Datenfluss

### Bestandscode, der geändert wird
- `supabase/migrations/001_initial_schema.sql` — wird ersetzt
- `src/lib/supabase/client.ts`, `server.ts`, `middleware.ts` — Schlüsselformat und Fehlerbehandlung
- `src/types/database.ts` — wird durch generierte Typen ersetzt

</canonical_refs>

<specifics>
## Specific Ideas

- Die vollständige bestehende Migration (277 Zeilen) enthält 40 vorgeseedete Küchen-Kategorien, 6 Stile und 5 Tags — diese Seed-Daten müssen die Neuschreibung überleben.
- Die deutsche Volltextsuche (`fts`-Spalte als generierte `tsvector`-Spalte über Name und Notizen) muss erhalten bleiben.
- Der `handle_new_user()`-Trigger auf `auth.users` muss erhalten bleiben; er braucht erhöhte Rechte.
- Die Bewertungs-Typänderung berührt den Suchindex nicht (`fts` speist sich nur aus Name und Notizen).

</specifics>

<deferred>
## Deferred Ideas

- Zentralisierte Auth-Prüfung über einen `server-only` Datenzugriffs-Layer (Recherche empfahl es; gehört zu Phase 2, wo der Schreibpfad ohnehin umgebaut wird)
- Serverseitige Filterung und Blättern — Phase 3
- Cache-Components / `use cache` — bewusst als eigene Entscheidung behandeln, nicht als Nebeneffekt
- Endgültiges Löschen von Restaurants — v2

</deferred>

---

*Phase: 01-fundament-go-live*
*Context gathered: 2026-08-07 aus Initialisierungsgespräch und Recherche*
