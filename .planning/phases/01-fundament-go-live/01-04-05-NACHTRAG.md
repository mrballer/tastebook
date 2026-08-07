# Nachtrag zu 01-04 / 01-05 — Rechteausweitung geschlossen (D-1)

**Datum:** 2026-08-07
**Betrifft:** `supabase/migrations/20260807000000_initial_schema.sql`, `supabase/tests/020-rls-admin.sql`

## Der Befund

Die Testagenten hatten D-1 als „high, aber zurückgestellt" in `deferred-items.md` vermerkt. Nach Prüfung war das eine echte, ausnutzbare **Rechteausweitung**, die mit dem Go-Live live gegangen wäre — deshalb hier geschlossen, solange das Schema-Fenster noch offen ist.

Die Policy `profiles_update_self` erlaubt einem Nutzer, seine eigene Zeile zu ändern:

```sql
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id)
```

**RLS arbeitet zeilenweise, nicht spaltenweise.** Beide Klauseln sind erfüllt, egal *welche* Spalten das UPDATE anfasst. Jeder registrierte Nutzer hätte also per einzelnem Aufruf

```
PATCH /rest/v1/profiles?id=eq.<eigene-id>   {"role":"admin","is_approved":true}
```

sich selbst zum Admin machen können — und damit über `profiles_admin_all` Vollzugriff auf alle Profile, Tastebooks und Restaurants erhalten.

Die bestehende Testsuite deckte das **nicht** ab: Sie prüfte nur den Angriff auf *fremde* Zeilen (dort greift die Policy korrekt). Der Angriff auf die *eigene* Zeile war blind.

## Die Lösung

Ein `before update`-Trigger statt Spalten-GRANTs. Spalten-GRANTs wären die naheliegende Alternative, hätten aber auch dem Admin-Panel den Schreibzugriff genommen — der Trigger unterscheidet stattdessen nach Aufrufer:

```sql
create or replace function public.guard_profile_privileges()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.role is distinct from old.role
     or new.is_approved is distinct from old.is_approved then
    if (select auth.uid()) is not null and not private.is_admin() then
      raise exception 'Nur Admins duerfen role oder is_approved aendern.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;
```

Drei Fälle, drei Ergebnisse:

| Aufrufer | Ändert `role`/`is_approved` | Ergebnis |
|----------|------------------------------|----------|
| Normaler Nutzer, eigene Zeile | ja | **42501, blockiert** |
| Normaler Nutzer, eigene Zeile | nein (z.B. `display_name`) | erlaubt |
| Admin (Admin-Panel) | ja | erlaubt — `private.is_admin()` ist wahr |
| postgres / Migration / service_role | ja | erlaubt — kein Endnutzer-Kontext |

### Die `auth.uid() is null`-Bedingung war nicht optional

Die erste Fassung prüfte nur `if not private.is_admin()`. Das brach sofort **das Test-Setup und jeden serverseitigen Pfad**: Ohne Anmeldung ist `auth.uid()` null, `is_admin()` damit falsch, und der Trigger blockierte auch die Migration selbst. Insbesondere hätte sich der allererste Admin nie anlegen lassen. Die Bedingung `(select auth.uid()) is not null and ...` begrenzt die Prüfung auf angemeldete Endnutzer.

## Gegenprobe (verpflichtend, durchgeführt)

Trigger im laufenden System entfernt, Testdatei erneut ausgeführt:

```
drop trigger guard_profile_privileges on public.profiles;
```

```
not ok 18 - Nutzer kann sich auf der eigenen Zeile NICHT zum Admin machen
not ok 19 - Nutzer kann sich auf der eigenen Zeile NICHT selbst freischalten
not ok 21 - die Rolle von B ist unveraendert — die Selbst-Eskalation lief ins Leere
# Looks like you failed 3 tests of 22
```

Test 21 ist der aussagekräftigste: Die Rolle war tatsächlich auf `admin` gesprungen. Danach `db reset`, Suite wieder grün.

## Fund am Rande: `act_as_postgres()` löscht die Claims nicht

Beim Bau des Tests aufgefallen: Die Hilfsfunktion `pg_temp.act_as_postgres()` führt nur `reset role` aus, lässt `request.jwt.claims` aber stehen. `auth.uid()` liefert danach **weiterhin den zuletzt impersonierten Nutzer**. Für den neuen Trigger ist das relevant — das Setup-UPDATE wurde dadurch blockiert.

Im Test explizit mit `set_config('request.jwt.claims', '', true)` aufgeräumt und kommentiert. Der Helferblock selbst wurde **nicht** geändert, weil er wortgleich in fünf Dateien kopiert vorliegt und alle übrigen Tests grün sind.

**Carry-forward:** Wer künftig Tests schreibt, die nach einem `act_as_postgres()` schreibend auf geschützte Spalten zugreifen, muss die Claims selbst leeren. Kandidat für eine spätere Bereinigung des Helferblocks.

## Ergebnis

```
npm run db:test:local   ->  Files=7, Tests=126, Result: PASS
verify-schema.sql       ->  12/12 Sollwerte unveraendert
```

Die Zahl der `private`-Definer bleibt 5 (der neue Trigger liegt in `public`), `unpinned_definers` bleibt 0 (`search_path` ist gepinnt).

## Ebenfalls in diesem Zug behoben

| Was | Warum |
|-----|-------|
| `tsconfig.json`: `scripts` und `supabase` in `exclude` | `npm run typecheck` war durch `scripts/smoke-concurrent-signup.mts` rot geworden — die Datei ist bewusst ohne Typannotationen geschrieben, damit `node --check` als Syntax-Gate funktioniert. Sie gehört nicht zum Next.js-Build. Typecheck ist wieder **grün**. |
| `eslint.config.mjs`: `supabase/.temp/**` und `supabase/.branches/**` ignoriert | Von der Supabase-CLI erzeugte Artefakte (bereits in `supabase/.gitignore`) blähten den Lint-Lauf auf 182 Befunde auf. Jetzt wieder die bekannten 28 aus `CONCERNS.md`, die Plan 01-08 beseitigt. |
