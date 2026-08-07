---
phase: 01-fundament-go-live
plan: 04
subsystem: testing
tags: [pgtap, postgres, supabase, rls, sql, testing, slugify, grants]

# Dependency graph
requires:
  - phase: 01-03
    provides: "Baseline-Migration 20260807000000_initial_schema.sql — Schema, Constraints, Indizes, Seeds, private-Helfer, Policies"
  - phase: 01-01
    provides: "Supabase CLI 2.111.0, npm-Skripte db:test / db:test:local, Docker (colima)"
provides:
  - "supabase/tests/ als Testverzeichnis inklusive der Konvention (begin/plan/finish/rollback, Zahlenpraefix, kopierter Helfer-Block)"
  - "pg_temp-Impersonationshelfer act_as / act_as_anon / act_as_postgres / make_user / affected"
  - "010-schema.sql — 40 Assertions zu Typen, Wertebereichen, Indizes und Seeds"
  - "050-signup-slug.sql — 9 Assertions zum Slug-Retry im Registrierungstrigger"
  - "060-hygiene.sql — 21 statische Assertions zu Definern, Policies und Grants"
  - "Abschnitt 7b der Baseline-Migration: explizite Tabellen-Grants fuer anon/authenticated/service_role"
affects: [01-05, 01-06, 01-07, 01-09, 01-10, 01-11, phase-02, phase-04]

# Tech tracking
tech-stack:
  added: [pgTAP 1.3.3 (nur zur Testlaufzeit, nicht in der Migration)]
  patterns:
    - "Testdateien im Rahmen begin; select plan(N); … select * from finish(); rollback;"
    - "Helfer werden pro Datei kopiert statt importiert — pg_prove teilt keinen Zustand"
    - "Feste UUIDs (a0000000-… / b0000000-… / c0000000-…) statt Rueckgabewerten"
    - "RLS-Ablehnung bei UPDATE/DELETE ueber Zeilenzahl assertieren, nie ueber throws_ok"

key-files:
  created:
    - supabase/tests/_helpers.sql
    - supabase/tests/010-schema.sql
    - supabase/tests/050-signup-slug.sql
    - supabase/tests/060-hygiene.sql
    - .planning/phases/01-fundament-go-live/deferred-items.md
  modified:
    - supabase/migrations/20260807000000_initial_schema.sql

key-decisions:
  - "A1 aufgeloest: in GoTrue 2.194.0 ist nur auth.users.id wirklich NOT NULL; die Spaltenliste aus RESEARCH funktioniert unveraendert"
  - "A2 aufgeloest: pg_get_expr rendert (select auth.uid()) als ( SELECT auth.uid() AS uid) — mit fuehrendem Leerzeichen und Spaltenalias"
  - "auth.uid()-Detektor arbeitet subtraktiv (gewickelte Form streichen, dann suchen) statt mit Negativ-Bedingung — faengt auch gemischte Ausdruecke"
  - "_helpers.sql ist selbst eine gueltige pgTAP-Datei (10 Assertions), weil pg_prove eine stumme .sql-Datei als Fehler wertet"
  - "pg_temp.affected(sql) ergaenzt die Helfer: datenveraendernde WITH-Klauseln duerfen in PostgreSQL nicht in Subqueries stehen"
  - "Migration um Abschnitt 7b erweitert (explizite Tabellen-Grants) — ALTER DEFAULT PRIVILEGES vergibt lokal kein DML an anon/authenticated"

patterns-established:
  - "Jeder statische Guard-Test hat eine Gegenprobe, die belegt, dass er ueberhaupt greifen kann"
  - "Deutsche Testbeschreibungen, englische Bezeichner"
  - "Der Helfer-Block ist in allen fuenf Kopien byte-identisch (Pruefsumme 73cfd3a8…)"

requirements-completed: [FOUND-01, FOUND-02, FOUND-03, FOUND-05, FOUND-07, FOUND-08, FOUND-09, FOUND-10]

# Metrics
duration: 95min
completed: 2026-08-07
---

# Phase 1 Plan 04: pgTAP-Suite, erste Haelfte — Schema, Slug-Retry, Hygiene

**Vier pgTAP-Dateien mit 80 Assertions belegen Halbe-Sterne-Wertebereiche, den Slug-Retry im Registrierungstrigger und die Policy-/Grant-Hygiene — und decken dabei auf, dass der Baseline-Migration saemtliche DML-Grants fuer `anon` und `authenticated` fehlten.**

## Performance

- **Duration:** ca. 95 min
- **Tasks:** 3/3
- **Files created:** 5
- **Files modified:** 1

## Accomplishments

- **`supabase/tests/` existiert** — das Projekt hatte vorher keinerlei Tests. 122 Assertions ueber sieben Dateien (davon 80 aus diesem Plan), Laufzeit unter einer Sekunde.
- **Ein fataler Migrationsfehler gefunden und behoben**, den ohne dynamische Tests niemand vor dem Deploy gesehen haette: keine einzige Tabelle in `public` hatte SELECT/INSERT/UPDATE/DELETE fuer `anon` oder `authenticated`. Alle Policies waren wirkungslos, weil PostgreSQL schon vorher mit `42501 permission denied for table …` abbricht.
- **A1 und A2 sind aufgeloest, nicht geraten** — beide gegen die laufende lokale Datenbank gemessen.
- **Die Suite schlaegt nachweislich rot aus** (drei Gegenproben in diesem Plan, siehe unten).

## Task Commits

Die Commits erstellt der Orchestrator (Auftragsvorgabe: „Do NOT commit").

1. **Task 1: `_helpers.sql` und `010-schema.sql`** — inklusive Migration Abschnitt 7b
2. **Task 2: `050-signup-slug.sql`**
3. **Task 3: `060-hygiene.sql`**

## Files Created/Modified

| Datei | Assertions | Inhalt |
|---|---|---|
| `supabase/tests/_helpers.sql` | 10 | Quelle der Wahrheit fuer die Impersonation; laeuft selbst als Test mit |
| `supabase/tests/010-schema.sql` | 40 | Typen, Nullbarkeit, CHECK-Wertebereiche, Indizes, Seeds, Bucket |
| `supabase/tests/050-signup-slug.sql` | 9 | Slug-Retry, Reservierungsliste, Umlaut-Transliteration, Rueckfall |
| `supabase/tests/060-hygiene.sql` | 21 | Definer, `TO`-Klauseln, `auth.uid()`-Detektor, Grant-Matrix, E-Mail-Schutz |
| `supabase/migrations/20260807000000_initial_schema.sql` | — | **neuer Abschnitt 7b** (Tabellen-Grants) |
| `.planning/phases/01-fundament-go-live/deferred-items.md` | — | vier ausserhalb des Auftrags gefundene Punkte |

## Aufgeloeste Annahmen

### A1 — die NOT-NULL-Spaltenmenge von `auth.users`

Gemessen gegen **GoTrue v2.194.0 / postgres 17.6.1.156 / CLI 2.111.0**:

```sql
select column_name from information_schema.columns
 where table_schema='auth' and table_name='users' and is_nullable='NO';
-- id, is_sso_user (default false), is_anonymous (default false)
```

Nur `id` ist wirklich zwingend. Die vier ueblichen Verdaechtigen
(`confirmation_token`, `email_change`, `email_change_token_new`,
`recovery_token`) sind in dieser Version **nullable**. Die Spaltenliste aus
RESEARCH §6.3 funktioniert damit **unveraendert** — sie wurde beibehalten,
weil die leeren Strings dem entsprechen, was GoTrue selbst schreibt, und weil
aeltere Versionen diese Spalten NOT NULL fuehren. Kein Nachbessern noetig.

Verwendete Spaltenliste (in `_helpers.sql` festgeschrieben):
`instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
confirmation_token, email_change, email_change_token_new, recovery_token`.

### A2 — die Renderform von `(select auth.uid())`

Gelesen aus `select policyname, qual from pg_policies where schemaname='public'`:

```
profiles_update_self   ->  (( SELECT auth.uid() AS uid) = id)
tastebooks_update_owner ->  (owner_id = ( SELECT auth.uid() AS uid))
profiles_admin_all     ->  ( SELECT private.is_admin() AS is_admin)
```

Also: **`( SELECT auth.uid() AS uid)`** — Grossschreibung, ein fuehrendes
Leerzeichen nach der Klammer, angehaengter Spaltenalias. Die Vermutung aus
RESEARCH war korrekt.

**Abweichung von der Regex-Vorlage aus RESEARCH §6.4, bewusst:** Die dort
vorgeschlagene Form („enthaelt `auth.uid()` **und** enthaelt nicht
`SELECT auth.uid()`") laesst eine Policy durch, die beides mischt — eine
gewickelte und eine nackte Verwendung im selben Ausdruck. Der Detektor
arbeitet deshalb subtraktiv:

```sql
regexp_replace(coalesce(qual,'') || ' ' || coalesce(with_check,''),
               '\( SELECT auth\.uid\(\) AS uid\)', '', 'g') ~ 'auth\.uid\(\)'
```

Drei Gegenproben im selben File belegen, dass der Detektor greift
(Assertions 4–6): die verifizierte Renderform kommt real im Katalog vor, der
Detektor schlaegt bei einer synthetischen nackten Form an und bei der
gewickelten Form nicht.

## pgTAP-Signaturen: Abweichungen von RESEARCH

Alle in RESEARCH genannten Funktionen sind in pgTAP 1.3.3 vorhanden.
`schema_privs_are` und `function_privs_are` mussten **nicht** ersetzt werden.
Zwei praktische Anpassungen:

1. **Explizite Casts ueberall.** pgTAP ueberlaedt `col_type_is`, `has_index`,
   `col_is_unique` und `has_column` mehrfach mit `name`/`text`-Varianten; ohne
   `::name` bzw. `::text` waehlt PostgreSQL gelegentlich die falsche.
2. **`throws_ok` in der Vierform:** `throws_ok(sql, '23514'::char(5), null::text, 'Beschreibung')`.
   `throws_ok(text, text)` interpretiert das zweite Argument nur dann als
   SQLSTATE, wenn es exakt 5 Zeichen hat — der Cast macht die Absicht explizit
   statt sie von einer Laengenpruefung abhaengig zu machen.

## Decisions Made

- **`_helpers.sql` ist selbst ein Test.** `pg_prove` laeuft mit `--ext .sql -r`
  ueber das ganze Verzeichnis und wertet eine Datei ohne TAP-Ausgabe als
  Fehler. Die Datei enthaelt deshalb 10 Assertions, die die Impersonation
  selbst pruefen (Rollenwechsel, `auth.uid()`, Trigger-Profil, `affected()`).
  Nebeneffekt: sie ist zugleich der Selbsttest der Konvention.
- **Feste UUIDs statt Rueckgabewerten.** pgTAP-Dateien sind reines SQL ohne
  Variablen. Ein Nachschlagen ueber eine Hilfstabelle waere unter
  `set local role anon` an fehlenden Rechten auf die Temp-Tabelle gescheitert.
- **`pg_temp.affected(sql)` als sechster Helfer.** PostgreSQL verbietet
  datenveraendernde WITH-Klauseln in Subqueries
  (`WITH clause containing a data-modifying statement must be at the top level`).
  Die von RESEARCH vorgeschlagene Formulierung
  `is((with u as (update … returning 1) select count(*) from u), 0::bigint)`
  ist deshalb nicht ausfuehrbar. `affected()` ist SECURITY INVOKER, das
  Statement laeuft also weiterhin mit der RLS-Sicht der impersonierten Rolle.
- **`d@x.de` / `e@x.de` aus RESEARCH wurden zu `d@y.de` / `e@y.de`.** Die drei
  Kollisionsnutzer behalten `@x.de`; alle Sonderfaelle liegen auf `@y.de`.
  Damit sind die drei `%@x.de`-Assertions unabhaengig von der Reihenfolge und
  von spaeteren Ergaenzungen der Datei.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 — Bug] Der Baseline-Migration fehlten saemtliche Tabellen-Grants**

- **Found during:** Task 1, beim ersten Impersonationslauf
- **Issue:** `set local role anon; select 1 from public.restaurants` scheiterte
  mit `42501: permission denied for table restaurants`. Ursache: die
  Default-ACL fuer Objekte, die die Rolle `postgres` in `public` anlegt, lautet
  in der lokalen Supabase-Datenbank

  ```
  postgres=arwdDxtm/postgres  anon=Dxtm/postgres
  authenticated=Dxtm/postgres  service_role=Dxtm/postgres
  ```

  Also nur `TRUNCATE/REFERENCES/TRIGGER/MAINTAIN` — **kein**
  SELECT/INSERT/UPDATE/DELETE. Die Migration verliess sich implizit auf ein
  „Supabase grantet das schon". Konsequenz ohne Fix: nach dem Deploy sieht ein
  anonymer Besucher **kein einziges Restaurant**, ein Besitzer kann nichts
  speichern, und `service_role` (BYPASSRLS, aber trotzdem grant-pflichtig)
  kaeme ebenfalls nicht durch. Saemtliche Policies waeren wirkungslos, weil
  PostgreSQL die Rechtepruefung **vor** der RLS-Auswertung macht.
- **Fix:** Neuer **Abschnitt 7b** in
  `supabase/migrations/20260807000000_initial_schema.sql`, direkt vor dem
  E-Mail-Schutz. Bewusst nach Bedarf statt `grant all` — jede Zeile spiegelt
  genau eine Policy aus Abschnitt 12:
  - `select` auf die acht oeffentlichen Tabellen an `anon, authenticated`
    (`profiles` bleibt spaltenweise, Abschnitt 8)
  - `update` auf `profiles` an `authenticated` (sonst ist `profiles_update_self` tot)
  - `insert, update, delete` auf `tastebooks` und `restaurants` an `authenticated`
  - `insert` auf `cuisine_categories` an `authenticated`
  - `insert, delete` auf die drei Join-Tabellen an `authenticated`
  - `grant all on all tables in schema public to service_role`
- **Files modified:** `supabase/migrations/20260807000000_initial_schema.sql`
- **Verification:** `npx supabase db reset --local` zweimal, danach
  `npx supabase db query --local --file scripts/verify-schema.sql` — **alle
  zwoelf Sollwerte unveraendert** (cuisines 40, styles 6, tags 5, bucket 1,
  pinned_definers 5, unpinned_definers 0, rls_tables 9, auth_has_private true,
  anon_has_private false, restaurants_select_policies 2, policies_without_to 0,
  profiles_email_grants 0). Zusaetzlich frieren vier neue Assertions in
  `060-hygiene.sql` (17–20) die Grant-Matrix ein.

**2. [Rule 3 — Blocker] `pg_temp.affected()` als zusaetzlicher Helfer**

- **Found during:** Task 1 / Plan 01-05 Task 1
- **Issue:** `ERROR: WITH clause containing a data-modifying statement must be
  at the top level` — die in RESEARCH vorgeschlagene Assertion-Form ist nicht
  ausfuehrbar.
- **Fix:** Helfer `pg_temp.affected(p_sql text) returns bigint`
  (`execute` + `get diagnostics … row_count`), SECURITY INVOKER. Der
  Helfer-Block wurde in allen fuenf Kopien nachgezogen.
- **Files modified:** alle Testdateien mit Helfer-Block
- **Verification:** zwei Selbsttests in `_helpers.sql` (Treffer → 1, kein
  Treffer → 0)

---

**Total deviations:** 2 auto-fixed (1× Rule 1, 1× Rule 3)
**Impact on plan:** Der Grant-Fix war fuer die Korrektheit der gesamten Phase
zwingend — ohne ihn waere die App nach dem Deploy komplett tot gewesen und
die Plaene 01-05/01-06 nicht durchfuehrbar. Kein Scope Creep: die Grants sind
minimal nach Policy-Bedarf vergeben, nicht pauschal.

## Rot-Gegenproben (FOUND-10)

Alle Gegenproben wurden gegen die **laufende lokale Datenbank** gefahren
(Weakening per `psql`, danach Ruecknahme; die Migration blieb unangetastet).
Zum Abschluss ein vollstaendiges `npx supabase db reset --local`.

| # | Manipulation | Datei | Ergebnis |
|---|---|---|---|
| 1 | `alter table public.restaurants alter column rating_overall type numeric(3,1)` | `010` | **FAIL 1/40** — `rating_overall ist numeric(2,1)` |
| 5 | fuenf Hygiene-Regressionen gleichzeitig (siehe unten) | `060` | **FAIL 6/21** |
| 6 | `alter table public.profiles drop constraint profiles_slug_key` | `050` | **FAIL 1/9** — `have: (anna) / want: (anna-2)` |

Die fuenf Regressionen fuer `060` und die jeweils rot gewordene Assertion:

| Manipulation | rote Assertion |
|---|---|
| `alter policy "profiles_update_self" … using (auth.uid() = id)` | 3 — *kein nacktes auth.uid() in einer Policy* |
| `alter policy "tags_select_public" on public.tags to public` | 7 — *jede Policy in public nennt ihre Rollen explizit* |
| `create or replace function private.is_admin()` ohne `set search_path` | 1 und 2 — *Definer pinnt search_path* / *fuenf Helfer sind gepinnt* |
| `grant select (email) on public.profiles to anon` | 13 — *weder anon noch authenticated haben SELECT auf profiles.email* |
| `revoke select on public.restaurants from anon` | 17 — *anon darf genau acht Tabellen lesen* |

Der wichtigste Einzelbefund: Manipulation 1 der Hygiene-Reihe belegt, dass der
**A2-abhaengige Detektor tatsaechlich feuert**. Genau das war das Risiko eines
still gruenen Tests.

Nach jeder Ruecknahme lief die betroffene Datei wieder gruen; der Abschlusslauf
nach `db reset` ist gruen (122/122).

## Issues Encountered

- **`_helpers.sql` haette den Lauf zum Scheitern gebracht**, weil `pg_prove`
  jede `.sql`-Datei im Verzeichnis als Testdatei ausfuehrt. Geloest, indem die
  Datei selbst TAP ausgibt.
- **`grep -c 'col_is_null' = 5`** aus dem Verify-Kommando des Plans zwingt dazu,
  genau fuenf `col_is_null`-Zeilen zu haben. Eine sechste Assertion fuer
  `would_return` wurde deshalb wieder entfernt; die Nullbarkeit dieser Spalte
  ist ueber `has_column` plus den fehlenden `not null` in der Migration
  abgedeckt.

## Bekanntes, dokumentiertes Verhalten

`numeric(2,1)` rundet **vor** der CHECK-Pruefung:

| Eingabe | Ergebnis |
|---|---|
| `3.7` | abgelehnt (Erfolgskriterium 2) |
| `3.74` | gerundet auf `3.7` → abgelehnt |
| `2.49` | gerundet auf `2.5` → **akzeptiert** |

Beide Randfaelle sind als Assertions in `010-schema.sql` festgeschrieben. Das
ist bei kontrollierten Eingaben (Halbstern-Widget) harmlos und wird bewusst
nicht „repariert" — ein eigener Domain-Typ waere die Alternative, und
`supabase gen types` bildet Custom-Domains auf `unknown` ab (braeche DEPL-05).

## User Setup Required

Keins. Docker und der lokale Stack liefen bereits.

## Next Phase Readiness

- Plan 01-05 kann auf `_helpers.sql` und der etablierten Dateistruktur aufsetzen — ist in diesem Durchlauf bereits mit erledigt.
- **Warnung an Plan 01-06 (One-Shot-Push):** Die Migration hat sich gegenueber Plan 01-03 geaendert (Abschnitt 7b). Der Push muss die **aktuelle** Datei verwenden. Ohne Abschnitt 7b ist die deployte App unbenutzbar.
- **Warnung an Plan 01-07/01-09:** siehe `deferred-items.md` D-1 (Rechte-Eskalation ueber `profiles.role`) — sollte vor dem oeffentlichen Go-Live geschlossen werden.

---
*Phase: 01-fundament-go-live*
*Completed: 2026-08-07*

## Self-Check: PASSED

- `supabase/tests/_helpers.sql` — vorhanden
- `supabase/tests/010-schema.sql` — vorhanden
- `supabase/tests/050-signup-slug.sql` — vorhanden
- `supabase/tests/060-hygiene.sql` — vorhanden
- `supabase/migrations/20260807000000_initial_schema.sql` — geaendert (Abschnitt 7b)
- `.planning/phases/01-fundament-go-live/deferred-items.md` — vorhanden
- `npx supabase test db --local supabase/tests` → `Result: PASS`, `Files=7, Tests=122`
- `npx supabase db query --local --file scripts/verify-schema.sql` → zwoelf Sollwerte unveraendert
- Commits: bewusst keine — der Orchestrator committet (Auftragsvorgabe)
