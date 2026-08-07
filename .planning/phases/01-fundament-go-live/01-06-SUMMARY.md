# Plan 01-06 — Summary

**Status:** Abgeschlossen
**Datum:** 2026-08-07
**Projekt:** `rlakdlswmtvukvzzotry` (tastebook), Region `eu-central-1` (Frankfurt)

## Der One-Shot-Push

Das Gate war erfüllt, bevor gepusht wurde: Migration lokal via `db reset` angewendet, `verify-schema.sql` mit 12/12 Sollwerten, pgTAP-Suite mit 126 Zusicherungen grün.

## Region — Entscheidung des Users

Das zuerst angelegte Projekt lag in `eu-west-1` (Irland). Ich hatte zunächst zum Neuanlegen in Frankfurt geraten, diese Empfehlung dann aber **korrigiert**: Die relevante Latenz besteht zwischen Vercel-Funktion und Datenbank, nicht zwischen Browser und Datenbank. Bei gleicher Region für beide wäre Irland gleichwertig gewesen (~1 ms pro Abfrage), der Unterschied hätte sich auf ~20 ms pro Seitenaufruf beschränkt.

Der User hat sich dennoch für Neuanlegen in Frankfurt entschieden. Das Irland-Projekt wurde gelöscht.

## Vier unabhängige Signale statt „kein Fehler"

Der Push meldete `Finished supabase db push` — **und darüber stand ein Verbindungsfehler** (`getaddrinfo ENOTFOUND db.<ref>.supabase.co`). Genau der Fall, für den RESEARCH §0 die positive Verifikation gefordert hat. Die Erfolgsmeldung allein wäre wertlos gewesen.

| # | Signal | Ergebnis |
|---|--------|----------|
| 1 | `supabase migration list --linked` | local `20260807000000` = remote `20260807000000` |
| 2 | `verify-schema.sql --linked` | 12/12 Sollwerte |
| 3 | pgTAP gegen das echte Projekt | Files=7, Tests=126, **PASS** |
| 4 | `db advisors --fail-on error` | Exit 0 (nur erwartete Warnungen) |
| 5 | `db:types --linked` vs. `--local` | identisch bis auf einen Plattform-Metadatenblock |

Signal 5 kam als Zugabe: Der einzige Unterschied ist `__InternalSupabase: { PostgrestVersion: "14.15" }`, das nur das gehostete Projekt meldet. Keine abweichende Tabelle, Spalte oder Typ — das lokal geprobte Schema ist das deployte.

## Direkte Datenbankverbindung nur noch über IPv6

`db.<ref>.supabase.co` hat **ausschließlich einen AAAA-Record**, keinen A-Record:

```
dig +short A    db.rlakdlswmtvukvzzotry.supabase.co   ->  (leer)
dig +short AAAA db.rlakdlswmtvukvzzotry.supabase.co   ->  2a05:d014:1e9b:b300:...
```

Der Docker-Container (colima) hat kein IPv6, deshalb scheiterten `db push` und `supabase test db` im Direktmodus. Lösung: der Session-Mode-Pooler, der IPv4 hat.

```
postgresql://postgres.<ref>:<pw>@aws-0-eu-central-1.pooler.supabase.com:5432/postgres
```

**Wichtig für alle Folgepläne:** `aws-0`, nicht `aws-1` — letzterer löst zwar auf, meldet aber `tenant/user not found`. Port 5432 (Session Mode) ist zwingend, pgTAP braucht Sitzungszustand für `pg_temp`-Funktionen und `set_config`.

## Zwei Sicherheitsbefunde, die nur der Lauf gegen das echte Projekt zeigen konnte

### Befund 1 — anon hatte Schreibrechte auf allen Tabellen

`060-hygiene.sql` Test 20 schlug remote fehl, lokal nicht. Ursache: Gehostete Supabase-Projekte vergeben per `ALTER DEFAULT PRIVILEGES` weitreichende Rechte an `anon`, `authenticated` und `service_role`. Der lokale CLI-Stack tut das nicht.

Gemessen: `anon` hatte INSERT, UPDATE, DELETE und TRUNCATE auf allen neun Tabellen.

Kein offenes Tor — RLS ist überall aktiv und keine Policy lässt `anon` schreiben. Aber eine fehlende Ebene: Solange das Recht besteht, hängt die Sicherheit allein daran, dass jede künftige Policy ihre `TO`-Klausel korrekt setzt. Eine vergessene Klausel hätte anonyme Schreibzugriffe sofort durchgelassen.

→ Migration `20260807120000_revoke_anon_write_grants.sql`, inklusive `alter default privileges`, damit künftige Tabellen die Rechte nicht erneut bekommen. Nachmessung: `anon_write_grants = null`.

### Befund 2 — Trigger-Funktionen über die öffentliche Schnittstelle aufrufbar

Der Advisor meldete `public.handle_new_user()` und `public.guard_profile_privileges()` als `SECURITY DEFINER`-Funktionen, die `anon` über `/rest/v1/rpc/<name>` aufrufen kann.

Praktisches Risiko gering (PostgREST kann den Pseudotyp `trigger` nicht serialisieren), aber „scheitert vermutlich" ist kein Sicherheitsmodell.

→ Migration `20260807130000` — **wirkungslos.** Nachmessung zeigte die Rechte unverändert. Grund: PostgreSQL erteilt EXECUTE per Vorgabe an die Pseudo-Rolle `PUBLIC`; ein `revoke ... from anon, authenticated` entfernt nur direkte Grants. Die Baseline macht es bei `admin_list_profiles()` bereits richtig (`from public, anon`), bei den Trigger-Funktionen fehlte das Muster.

→ Migration `20260807140000` zieht es nach. Nachmessung:

| Rolle / Funktion | vorher | nachher |
|------------------|:------:|:-------:|
| anon → handle_new_user | true | **false** |
| anon → guard_profile_privileges | true | **false** |
| authenticated → handle_new_user | true | **false** |
| authenticated → guard_profile_privileges | true | **false** |
| authenticated → admin_list_profiles | true | true (Zweck der Funktion) |
| anon → admin_list_profiles | false | false |

Empirisch belegt, dass der Entzug die Trigger **nicht** bricht: PostgreSQL prüft EXECUTE beim Anlegen des Triggers, nicht bei jedem Auslösen. Die Suite bleibt grün, insbesondere `050-signup-slug.sql` (drei Registrierungen über `handle_new_user()`) und `020-rls-admin.sql` (löst `guard_profile_privileges()` aus).

`public.rls_auto_enable()` wurde bewusst nicht angefasst — die Funktion stammt aus der Supabase-Plattform, nicht aus diesem Projekt.

## Erwartete, korrekte Warnungen

`multiple_permissive_policies` auf `restaurants`, `tastebooks` und `profiles` — das ist die beabsichtigte BROW-08-Konstruktion plus die Admin-Policies. Deshalb läuft das Gate mit `--fail-on error`, nicht `--fail-on warn`. Nicht „wegreparieren".

## Nachtrag zum Passwort-Handling

Das Datenbank-Passwort enthält `$`. Beim Einlesen per `source .env.local` wurde `$VvVrK6q` als Shell-Variable expandiert — aus 15 Zeichen wurden 7. Die Zeile ist jetzt in einfache Anführungszeichen gesetzt. Wer Werte aus `.env.local` in Shell-Kontext liest, muss literal parsen, nicht sourcen.

## Endstand

```
Migrationen auf dem Projekt:  4
pgTAP remote:                 Files=7, Tests=126, PASS
verify-schema.sql remote:     12/12
db advisors --fail-on error:  Exit 0
npm run typecheck             Exit 0
npm run lint                  Exit 0
npm run build                 Exit 0
```
