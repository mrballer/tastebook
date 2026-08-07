---
phase: 01-fundament-go-live
plan: 05
subsystem: testing
tags: [pgtap, rls, postgres, supabase, storage, policies, sql, testing]

# Dependency graph
requires:
  - phase: 01-04
    provides: "supabase/tests/_helpers.sql, die Dateikonvention, pg_temp.affected(), Abschnitt 7b der Migration"
  - phase: 01-03
    provides: "Baseline-Migration mit private-Helfern, RLS-Policies und Storage-Policies"
provides:
  - "020-rls-admin.sql — FOUND-04 statisch und dynamisch: die RLS-Rekursion ist tot"
  - "030-rls-archived.sql — BROW-08 als vollstaendige Wahrheitstabelle plus private-Schema-Waechter"
  - "040-storage.sql — FOUND-06 inklusive DELETE und Upsert-Pfad"
  - "Freigabe der Migration fuer den One-Shot-Push (lokal vollstaendig geprobt)"
affects: [01-06, 01-07, 01-09, 01-10, 01-11, phase-02, phase-03]

# Tech tracking
tech-stack:
  added: []
  patterns:
    - "Zu jedem dynamischen RLS-Beweis gehoert ein statischer, der die Fehlerklasse erschlaegt"
    - "UPDATE-/DELETE-Ablehnung wird ueber die betroffene Zeilenzahl assertiert, nie ueber throws_ok"
    - "Positive UPDATEs werden zusaetzlich durch eine Wert- oder Zeilenzahl-Assertion belegt"

key-files:
  created:
    - supabase/tests/020-rls-admin.sql
    - supabase/tests/030-rls-archived.sql
    - supabase/tests/040-storage.sql
  modified: []

key-decisions:
  - "storage.protect_delete blockiert jedes direkte DELETE mit 42501 — der transaktionslokale Schalter storage.allow_delete_query ist zwingend, sonst messen die DELETE-Assertions den Storage-API-Schutz statt RLS"
  - "Der statische is_empty-Beweis ueber pg_policies ilike '%profiles%' ist die eigentliche Absicherung gegen die Rekursion; der dynamische Test ist nur die Bestaetigung"
  - "030 enthaelt zusaetzlich einen statischen Waechter: keine TO-anon-Policy darf eine private.*-Funktion nennen"
  - "Die breite SELECT-Policy auf storage.objects wird als Assertion festgeschrieben, damit sie niemand 'haertet' und damit den Upsert-Pfad still bricht"

patterns-established:
  - "Impersonation ueber pg_temp.act_as / act_as_anon, Rueckkehr ueber act_as_postgres vor statischen Assertions"
  - "Setup laeuft immer als postgres (BYPASSRLS), damit das Setup selbst nichts beweist und nichts blockt"

requirements-completed: [FOUND-04, FOUND-05, FOUND-06, FOUND-10, BROW-08]

# Metrics
duration: 45min
completed: 2026-08-07
---

# Phase 1 Plan 05: pgTAP-Suite, zweite Haelfte — Rekursion, Archiv, Bildordner

**Drei pgTAP-Dateien mit 42 Assertions erklaeren die RLS-Rekursion fuer tot (statisch und fuer alle drei Tabellen dynamisch), bilden die BROW-08-Wahrheitstabelle vollstaendig ab und beweisen die Pfadbindung der Bildordner inklusive des bisher fehlenden DELETE.**

## Performance

- **Duration:** ca. 45 min
- **Tasks:** 3/3
- **Files created:** 3
- **Files modified:** 0

## Accomplishments

- **Die Rekursion ist automatisiert fuer tot erklaert.** Der statische Beweis
  (`is_empty` ueber `pg_policies`) faengt die Fehlerklasse, bevor jemand sie
  ausloest; die Gegenprobe zeigt, dass die alte
  `EXISTS (SELECT 1 FROM public.profiles …)`-Form sofort wieder
  `42P17 infinite recursion detected in policy for relation "profiles"`
  produziert.
- **BROW-08 ist vollstaendig abgedeckt** — alle vier Betrachterrollen gegen
  beide Restaurants, plus zwei statische Waechter.
- **FOUND-06 inklusive DELETE.** Die DELETE-Policy fehlte in der alten
  Migration komplett; jetzt ist belegt, dass sie greift und im fremden Ordner
  null Zeilen trifft.
- **Ein Storage-Fallstrick wurde entdeckt und korrekt umgangen** (siehe
  „Issues Encountered"): ohne den Schalter haetten die beiden DELETE-Assertions
  etwas ganz anderes gemessen als RLS.

## Task Commits

Die Commits erstellt der Orchestrator (Auftragsvorgabe: „Do NOT commit").

1. **Task 1: `020-rls-admin.sql`** — 18 Assertions
2. **Task 2: `030-rls-archived.sql`** — 12 Assertions
3. **Task 3: `040-storage.sql`** — 12 Assertions

## Files Created/Modified

| Datei | Assertions | Inhalt |
|---|---|---|
| `supabase/tests/020-rls-admin.sql` | 18 | statischer Rekursionsbeweis, Admin-CRUD auf allen drei Tabellen, Besitzerpfad, zwei Negativfaelle, Admin-RPC positiv und negativ |
| `supabase/tests/030-rls-archived.sql` | 12 | Wahrheitstabelle anon/fremd/Besitzer/Admin, `private`-Schema-Waechter dynamisch und statisch, Policy-Zaehlung |
| `supabase/tests/040-storage.sql` | 12 | eigener Ordner schreib-/aenderbar/loeschbar, fremder Ordner dicht fuer INSERT/UPDATE/DELETE, pfadloser Upload, unfreigegebener viewer, anon, Upsert-Lesepfad, zwei statische Waechter |

## Decisions Made

- **Der statische Beweis steht in `020` an erster Stelle**, vor jedem Setup. Er
  ist unabhaengig von Testdaten und faellt auch dann rot aus, wenn jemand nur
  die Policy aendert, ohne den Fehler auszuloesen.
- **`030` hat einen zusaetzlichen statischen Waechter**, der ueber den Plan
  hinausgeht: `is_empty` auf Policies mit `'anon' = any(roles)`, deren
  `qual`/`with_check` `private.` enthaelt. Das ist der statische Gegenpart zum
  `lives_ok`-Waechter und faellt auf, bevor jemand ihn dynamisch triggert.
- **Die breite SELECT-Policy auf `storage.objects` wird positiv assertiert**
  (`isnt_empty` auf ein fremdes Objekt als Besitzer A). Ohne diese Assertion
  wuerde jemand die Policy irgendwann „haerten" und damit den `{ upsert: true }`-
  Pfad der App still brechen — Supabase verlangt dafuer zusaetzlich SELECT und
  UPDATE.
- **`040` fasst `storage.objects` nicht per DDL an.** Kein
  `alter table … enable row level security`, kein `alter policy` in der
  Testdatei; die RLS-Aktivierung wird nur **gelesen** (`pg_class.relrowsecurity`).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 — Blocker] `storage.protect_delete` blockiert jedes direkte DELETE**

- **Found during:** Task 3
- **Issue:** `storage.objects` traegt in storage-api v1.67.20 einen
  `before delete … for each statement`-Trigger
  (`storage.protect_delete`), der **jedes** direkte SQL-DELETE mit
  `42501: Direct deletion from storage tables is not allowed. Use the Storage
  API instead.` abweist — auch eines, das null Zeilen treffen wuerde. Die
  beiden DELETE-Assertions haetten damit nicht RLS gemessen, sondern den
  Storage-API-Schutz. Schlimmer: „fremder Ordner → abgelehnt" waere
  gruen gewesen, ohne dass die Policy irgendetwas tut.
- **Fix:** `select set_config('storage.allow_delete_query', 'true', true)` im
  Setup, transaktionslokal, mit ausfuehrlichem Kommentar. Der Schalter
  ueberlebt den Rollenwechsel und deaktiviert **nur** den Statement-Trigger,
  nicht RLS.
- **Files modified:** `supabase/tests/040-storage.sql`
- **Verification:** Die beiden DELETE-Assertions liefern jetzt
  unterschiedliche Ergebnisse (fremd → 0 Zeilen, eigen → 1 Zeile). Waere der
  Schalter wirkungslos, wuerde `pg_temp.affected()` eine Exception werfen und
  beide Assertions rot ausfallen.

**2. [Rule 3 — Blocker] Formulierung der Zeilenzahl-Assertion**

- **Found during:** Task 1
- **Issue:** `ERROR: WITH clause containing a data-modifying statement must be
  at the top level` — die in RESEARCH §6.4 vorgeschlagene Form
  `is((with u as (update … returning 1) select count(*) from u), 0::bigint)`
  ist in PostgreSQL nicht ausfuehrbar.
- **Fix:** Der Helfer `pg_temp.affected(sql)` aus Plan 01-04 (SECURITY INVOKER,
  `get diagnostics … row_count`). Die Aussage bleibt identisch: es wird die
  betroffene Zeilenzahl assertiert, **nicht** `throws_ok`.
- **Files modified:** alle drei Dateien dieses Plans
- **Verification:** Gegenprobe 3 (siehe unten) — bei abgeschwaechter Policy
  aendern sich genau die Zeilenzahlen.

---

**Total deviations:** 2 auto-fixed (2× Rule 3)
**Impact on plan:** Beide waren notwendig, um ueberhaupt das zu messen, was
gemessen werden soll. Kein Scope Creep, keine Aenderung an der Migration in
diesem Plan.

## Rot-Gegenproben

Alle Manipulationen wurden per `psql` auf die laufende lokale Datenbank
angewandt, die Datei einzeln laufen gelassen, danach die Manipulation
zurueckgenommen und die Datei erneut gruen bestaetigt. Abschliessend ein
vollstaendiges `npx supabase db reset --local`. Die Migration wurde dabei
**nicht** angefasst.

### Gegenprobe 020 — die alte Rekursionsform zurueckgeholt

```sql
drop policy "profiles_admin_all" on public.profiles;
create policy "profiles_admin_all" on public.profiles for all to authenticated
  using (exists (select 1 from public.profiles p
                  where p.id = (select auth.uid()) and p.role = 'admin'))
  with check (…gleiches…);
```

**Ergebnis: FAIL, 16 von 18 Assertions rot**, mit der woertlich erwarteten
Fehlermeldung:

```
ERROR: infinite recursion detected in policy for relation "profiles"
# Failed test 1: "keine Policy in public liest profiles direkt (Rekursions-Wurzel)"
# Failed test 2: "Admin kann public.profiles lesen — keine Endlos-Rekursion (FOUND-04)"
#     died: 42P17: infinite recursion detected in policy for relation "profiles"
# Failed test 5: "Admin kann ein fremdes Profil freigeben"
#     died: 42P17: …
```

Statischer **und** dynamischer Beweis fallen — genau wie gefordert. Nach
Ruecknahme wieder 18/18 gruen.

### Gegenprobe 030 — `restaurants_select_active` auf `using (true)`

```sql
alter policy "restaurants_select_active" on public.restaurants using (true);
```

**Ergebnis: FAIL, 4 von 12 Assertions rot** (gefordert waren mindestens drei):

```
# Failed test 2: "anon sieht genau das eine nicht archivierte Restaurant"
# Failed test 3: "anon sieht das archivierte Restaurant nicht — auch nicht per Direktlink"
# Failed test 5: "ein fremder eingeloggter Nutzer sieht das archivierte Restaurant nicht"
# Failed test 6: "ein fremder eingeloggter Nutzer sieht genau ein Restaurant"
```

Nach Ruecknahme wieder 12/12 gruen.

### Gegenprobe 040 — Pfadbindung aus der INSERT-Policy entfernt

```sql
alter policy "restaurant_images_insert_own_folder" on storage.objects
  with check (bucket_id = 'restaurant-images');
```

**Ergebnis: FAIL, 3 von 12 Assertions rot** (gefordert waren mindestens zwei):

```
# Failed test 2: "Besitzer A kann NICHT in den Ordner von B hochladen"
# Failed test 3: "ein Upload ohne Ordnersegment wird sauber mit 42501 abgelehnt, …"
# Failed test 9: "ein unfreigegebener viewer kann in keinen fremden Ordner hochladen"
```

Nach Ruecknahme wieder 12/12 gruen.

## Gesamtstand der Suite

```
supabase/tests/010-schema.sql ........ ok   (40)
supabase/tests/020-rls-admin.sql ..... ok   (18)
supabase/tests/030-rls-archived.sql .. ok   (12)
supabase/tests/040-storage.sql ....... ok   (12)
supabase/tests/050-signup-slug.sql ... ok   ( 9)
supabase/tests/060-hygiene.sql ....... ok   (21)
supabase/tests/_helpers.sql .......... ok   (10)
All tests successful.
Files=7, Tests=122
Result: PASS
```

**122 Assertions, 0 Fehler.** Roh-TAP (jede Datei einzeln durch `psql`)
bestaetigt: **122 `^ok`-Zeilen, 0 `^not ok`, 0 `ERROR`** — die
Schwellenwerte „≥ 40" und „≥ 60" der Plaene sind mit Reserve erfuellt.

> **Hinweis zu den `grep -c '^ok'`-Verifikationen der Plaene:**
> `supabase test db` gibt **aggregiertes** pg_prove-Ergebnis aus (eine Zeile
> pro Datei), keine rohen TAP-Zeilen. `grep -c '^ok'` liefert dort 0 und
> `grep '^not ok'` trifft nie. Das aequivalente Gate ist `Result: PASS` plus
> die Zeile `Files=7, Tests=122`. Wer die rohen Zeilen braucht, kann jede Datei
> einzeln durch `psql` schicken (pgtap vorher anlegen, danach droppen) — genau
> so wurden die 122 `^ok` fuer diesen Bericht ermittelt.

## Verifikation der Migration

```
npx supabase db reset --local        # zweimal hintereinander
npx supabase db query --local --file scripts/verify-schema.sql
```

Alle **zwoelf Sollwerte unveraendert**, vor und nach dem Reset identisch:

| Wert | Soll | Ist |
|---|---|---|
| cuisines | 40 | 40 |
| styles | 6 | 6 |
| tags | 5 | 5 |
| bucket | 1 | 1 |
| pinned_definers | 5 | 5 |
| unpinned_definers | 0 | 0 |
| rls_tables | 9 | 9 |
| auth_has_private | true | true |
| anon_has_private | false | false |
| restaurants_select_policies | 2 | 2 |
| policies_without_to | 0 | 0 |
| profiles_email_grants | 0 | 0 |

**Kein `db push` in diesem Plan.**

## Issues Encountered

- **`storage.protect_delete`** (siehe Deviation 1). Der Trigger existiert erst
  in neueren storage-api-Versionen und ist in RESEARCH nicht erwaehnt. Er ist
  ein Statement-Trigger, also nicht zeilenabhaengig — das macht ihn besonders
  tueckisch fuer RLS-Tests.
- **`alter policy` auf `storage.objects` funktioniert als `postgres`**, obwohl
  `postgres` die Tabelle nicht besitzt. Die Supabase-Restriktion vom April 2025
  betrifft `alter table`, nicht die Policy-Verwaltung. Das war fuer die
  Gegenprobe relevant und ist hier fuer den naechsten Leser festgehalten.

## User Setup Required

Keins.

## Next Phase Readiness

**Die Migration ist lokal vollstaendig geprobt und fuer den One-Shot-Push in Plan 01-06 freigegeben:**

- zweimal `db reset` von Null aufgebaut, beide Male identische Verifikationswerte
- 122 Assertions gruen gegen genau dieses Schema
- fuenf verschiedene Abschwaechungen der Migration wurden von der Suite erkannt

**Zwei Punkte, die 01-06 wissen muss:**

1. **Die Migration hat sich gegenueber Plan 01-03 geaendert.** Plan 01-04 hat
   Abschnitt 7b (Tabellen-Grants) ergaenzt. Ohne ihn ist die deployte App
   komplett unbenutzbar. Details in `01-04-SUMMARY.md`.
2. Nach dem Push sollte `npm run db:test` (`--linked`) gegen das echte Projekt
   laufen. Alle Dateien sind `begin; … rollback;`-gerahmt und hinterlassen dort
   nichts — auch nicht in `auth.users` oder `storage.objects`.

**Offen, siehe `deferred-items.md`:** D-1 (Rechte-Eskalation ueber
`profiles.role`) sollte vor DEPL-03 geschlossen werden.

---
*Phase: 01-fundament-go-live*
*Completed: 2026-08-07*

## Self-Check: PASSED

- `supabase/tests/020-rls-admin.sql` — vorhanden
- `supabase/tests/030-rls-archived.sql` — vorhanden
- `supabase/tests/040-storage.sql` — vorhanden
- `npx supabase test db --local supabase/tests` → `Result: PASS`, `Files=7, Tests=122`
- Roh-TAP: 122 `^ok`, 0 `^not ok`, 0 `ERROR`
- Drei Gegenproben durchgefuehrt und zurueckgenommen; danach `db reset` und erneut gruen
- Commits: bewusst keine — der Orchestrator committet (Auftragsvorgabe)
