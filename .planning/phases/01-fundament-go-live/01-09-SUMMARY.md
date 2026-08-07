---
phase: 01-fundament-go-live
plan: 09
subsystem: auth
tags: [supabase-rpc, slug, signup, admin, dsgvo, hygiene]

requires:
  - phase: 01-03
    provides: public.slugify(), public.admin_list_profiles(), Spalten-GRANTs auf profiles
  - phase: 01-07
    provides: generierte Typen inkl. Functions-Signatur der RPC
  - phase: 01-08
    provides: gruener Typecheck und Lint als Ausgangsbasis
provides:
  - "src/lib/slug.ts — eine Slug-Normalisierung, wortgleich zu public.slugify()"
  - "Registrierung bricht bei Slug-Kollision nicht mehr ab (FOUND-08)"
  - "Admin-Panel liest E-Mails ueber public.admin_list_profiles() statt ueber die Tabelle"
  - "Alle statischen Gates aus 01-VALIDATION.md geschlossen"
affects: [01-10, 01-11, phase-02]

tech-stack:
  added: []
  patterns:
    - "Erste .rpc()-Aufrufstelle im Repo: error wird geprueft und angezeigt"
    - "Prop-Typen aus Database[…][\"Functions\"][…][\"Returns\"][number] ableiten"

key-files:
  created:
    - src/lib/slug.ts
  modified:
    - src/app/signup/actions.ts
    - src/app/signup/page.tsx
    - src/app/admin/page.tsx
    - src/components/admin-user-list.tsx
    - src/app/login/page.tsx

key-decisions:
  - "Erfolgsobjekt der Server Action um slugTaken/requestedSlug erweitert statt harten Abbruch — der Trigger loest die Kollision auf"
  - "Narrowing per result.error (Repo-Idiom aus login/page.tsx) statt 'error' in result — TypeScript normalisiert Union-Rueckgaben von Object-Literalen"
  - "Der RPC-Fehler wird abweichend vom Repo-Standard geprueft und als deutsche Meldung gerendert"

patterns-established:
  - "src/lib/slug.ts ist der Zwilling von public.slugify(); Divergenz zeigt dem Nutzer einen falschen Slug"

requirements-completed: [FOUND-08, DEPL-02, DEPL-05]

duration: ~25min
completed: 2026-08-07
---

# Phase 01 Plan 09: Slug-Zwilling, Registrierungspfad, Admin-RPC und Hygiene — Summary

**Formular, Server Action und Datenbanktrigger normalisieren Slugs jetzt identisch — gegen die echte SQL-Funktion gegengeprueft —, eine Kollision bricht die Registrierung nicht mehr ab, und das Admin-Panel bekommt E-Mails ueber die RPC statt ueber die gesperrte Tabelle.**

## Accomplishments

- **`src/lib/slug.ts`** ersetzt zwei byte-identische, aber **falsche** Kopien. Die alten machten aus „Müller" ein `mller`, waehrend der Trigger `mueller` vergibt — der Nutzer sah im Formular etwas anderes, als er bekam.
- **Gegenprobe gegen die laufende Datenbank bestanden** (Details unten): sechs Eingaben, sechs identische Ergebnisse zwischen TS und SQL.
- **Der harte Abbruch bei belegtem Slug ist weg.** `.single()` → `.maybeSingle()`, die Vorpruefung ist ein Hinweis; die verbindliche Vergabe liegt im Trigger.
- **Der Erfolgstext behauptet keine E-Mail-Bestaetigung mehr** und nennt weiterhin die Admin-Freigabe.
- **Admin-Panel auf `supabase.rpc("admin_list_profiles")`**, `UserProfile` aus den generierten Typen abgeleitet.
- **`console.log` aus `login/page.tsx` entfernt** — es gab Auth-Ergebnisse in der Browserkonsole aus.

## Files Created/Modified

| Datei | Was |
|-------|-----|
| `src/lib/slug.ts` (neu) | `generateSlug(input: string): string` mit Kommentar, der `public.slugify()` als Zwilling benennt und die SQL-Reihenfolge dokumentiert |
| `src/app/signup/actions.ts` | Inline-Kette → `generateSlug(...)`; `.maybeSingle()`; kein Abbruch mehr; Rueckgabe `{ success: true, slugTaken, requestedSlug }`. Die Leer-Slug-Pruefung (`"Bitte einen gültigen Slug eingeben."`) ist erhalten |
| `src/app/signup/page.tsx` | lokale `generateSlug`-Kopie geloescht, Import aus `@/lib/slug`; Erfolgstext umgeschrieben; zusaetzlicher Hinweisabsatz, wenn der Wunsch-Slug belegt war |
| `src/app/admin/page.tsx` | `from("profiles").select("*")` → `rpc("admin_list_profiles")` mit **geprueftem** `error` und deutscher Fehlermeldung; `users \|\| []` bleibt; kein zusaetzliches `.order()` |
| `src/components/admin-user-list.tsx` | `UserProfile` aus `Database["public"]["Functions"]["admin_list_profiles"]["Returns"][number]` |
| `src/app/login/page.tsx` | eine Zeile geloescht |

**Wortgleich erhalten geblieben:** der Auth-/Rollen-Guard in `admin/page.tsx` (`getUser` → `redirect("/login")` → `select("role")` → `redirect("/dashboard")`), beide `u.email`-Renderstellen, `approveUser`/`toggleAdmin`, `toLocaleDateString("de-DE")`, alle deutschen UI-Texte, sowie `window.location.href = "/dashboard"` samt Kommentar in `login/page.tsx`.

## Gegenprobe `generateSlug` ↔ `public.slugify()`

TS-Fassung ueber `npx tsx` ausgefuehrt, SQL-Fassung ueber `npx supabase db query --local` gegen die laufende Datenbank. **Sechs von sechs identisch:**

| Eingabe | `generateSlug()` (TS) | `public.slugify()` (SQL) | |
|---------|----------------------|--------------------------|---|
| `Müller Straße` | `mueller-strasse` | `mueller-strasse` | ✅ |
| `  Anna's Café  ` | `anna-s-caf` | `anna-s-caf` | ✅ |
| `Navid Kaya` | `navid-kaya` | `navid-kaya` | ✅ |
| `ÄÖÜß` | `aeoeuess` | `aeoeuess` | ✅ |
| `--x--` | `x` | `x` | ✅ |
| `'a' × 60` | 48× `a` | 48× `a` | ✅ |

Die vom Plan geforderten Faelle sind darunter: `"Müller Straße"` → exakt `"mueller-strasse"` (dasselbe, was `050-signup-slug.sql` fuer den SQL-Pfad assertiert), und `"  Anna's Café  "` → keine Sonderzeichen, keine fuehrenden/nachfolgenden `-`.

Die Regelreihenfolge ist bewusst SQL-treu: `lower` → `ä/ö/ü/ß` → `[^a-z0-9]+` → `-` → `-{2,}` → `-` → Trim → `slice(0, 48)`. **Die Transliteration steht vor der Zeichenfilterung** — genau dort wichen die alten Kopien ab.

## Verifikation

| Gate | Ergebnis |
|------|----------|
| `npm run typecheck` | **Exit 0** ✅ |
| `npm run lint` | **Exit 0** (0 Fehler, 11 Warnungen) ✅ |
| `npm run build` | **Exit 0** — 10 Routen, Proxy-Middleware gebaut ✅ |
| `env -u NEXT_PUBLIC_SUPABASE_URL npm run build` | **Exit 1**, `Error: [tastebook] Fehlende Umgebungsvariablen: NEXT_PUBLIC_SUPABASE_URL.` ✅ |
| `npm run db:test:local` | Files=7, Tests=126, **Result: PASS** ✅ |
| `grep -rn "console.log" src/` | leer ✅ |
| `grep -rn "ANON_KEY" src/` | leer ✅ |
| `grep -rn "process.env" src/` | nur `src/lib/env.ts` ✅ |
| `grep -rnE ": any\|as any\|any\[\]" src/app src/components` | leer ✅ |
| `grep -rn 'types/database"' src/` | leer; `src/types/database.ts` existiert nicht ✅ |
| `grep -c '\.single()' src/app/signup/actions.ts` | 0 ✅ |
| `grep -rn 'bestätige deine E-Mail' src/` | leer ✅ |
| `window.location.href` in `login/page.tsx` | erhalten ✅ |
| `toLocaleDateString("de-DE")`, `is_approved: true` in `admin-user-list.tsx` | erhalten ✅ |

Die RPC selbst ist durch die pgTAP-Suite abgedeckt: `020-rls-admin.sql` prueft, dass ein Admin `admin_list_profiles()` aufrufen kann und alle drei Profile **inklusive E-Mail** bekommt, dass ein Nicht-Admin `42501` statt fremder Adressen erhaelt, und `060-hygiene.sql` prueft, dass `anon` kein `execute` hat.

## Deviations from Plan

### 1. [Rule 3 — blockierend] Narrowing im Signup-Formular

Der erste Entwurf nutzte `if ("error" in result)`. TypeScript **normalisiert** die Union-Rueckgabe eines Object-Literals und ergaenzt optionale `undefined`-Mitglieder — `in` diskriminiert dann nicht mehr, und `result.error` wurde `string | undefined` (TS2345). Umgestellt auf das **bereits im Repo etablierte Idiom** aus `login/page.tsx`:

```ts
if (result.error) { … } else { setSlugTaken(result.slugTaken === true); setSuccess(true); }
```

`=== true` statt `?? false`, um keine Koaleszenz einzufuehren.

### 2. Ausgestaltung des Kollisions-Hinweises

Der Plan ueberlaesst die Form offen („z. B. ein zusaetzliches Feld im Erfolgsobjekt"). Umgesetzt: `{ success: true, slugTaken: boolean, requestedSlug: string }`. Die Seite zeigt bei `slugTaken` einen zusaetzlichen Absatz.

**Bewusste Einschraenkung:** Der Text nennt den **tatsaechlich vergebenen** Slug nicht, sondern verweist aufs Dashboard. Grund: die Vergabe passiert im Trigger innerhalb der `auth.users`-INSERT-Transaktion; die Server Action kennt das Ergebnis zu diesem Zeitpunkt nicht, und ein Nachlesen waere ein zweiter Roundtrip mit erneutem TOCTOU-Fenster. Lieber ehrlich unbestimmt als praezise falsch.

### 3. Fehlervertrag der Server Action erweitert, nicht gebrochen

`{ error: string } | { success: true, … }` bleibt; es wird weiterhin **nie geworfen**. Deutsche Fehlertexte sind deutsch geblieben.

## Migrationsaenderungen

**Keine.** `supabase/migrations/20260807000000_initial_schema.sql` ist ueber alle drei Plaene unveraendert. Kein `db reset` noetig, `verify-schema.sql` nicht erneut ausgefuehrt (es gab nichts zu invalidieren). pgTAP durchgehend 126 Tests / PASS.

## Threat Model — Umsetzungsstand

| Threat ID | Status | Nachweis |
|-----------|--------|----------|
| T-09-01 `profiles.email` ueber PostgREST | mitigiert | Spalten-GRANTs greifen (empirisch: `?select=email` → 42501); die App liest E-Mails nur noch ueber die RPC |
| T-09-02 `admin_list_profiles` fuer jeden aufrufbar | mitigiert | Pruefung liegt in `private.is_admin()`; `execute` von `public, anon` entzogen — beides pgTAP-gedeckt |
| T-09-03 Auth-Ergebnis in der Browserkonsole | mitigiert | `console.log` geloescht; repo-weites Grep-Gate leer |
| T-09-04 TOCTOU bei der Slug-Vorpruefung | mitigiert | Vorpruefung ist Hinweis; verbindliche Vergabe im Trigger |
| T-09-05 RPC-Fehler als leere Liste | mitigiert | `error` wird geprueft, deutsche Meldung statt stiller leerer Liste |
| T-09-06 Stilles No-Op bei Admin-Mutationen | akzeptiert | siehe Phase-2-Uebertrag |

## Phase-2-Uebertrag (verbindlich)

### P2-C — `admin-user-list.tsx`: `approveUser` und `toggleAdmin` pruefen `error` nicht

```ts
async function approveUser(id: string) {
  await supabase.from("profiles").update({ is_approved: true, role: "owner" }).eq("id", id);
  router.refresh();                                  // laeuft auch nach Fehlschlag
}
```

Zwei getrennte Fehlerpfade bleiben stumm:

1. **RLS-Ablehnung liefert 0 Zeilen und keinen Fehler** (RESEARCH P-4). Eine fehlschlagende `USING`-Klausel bei UPDATE laesst die Zeile einfach nicht matchen. Ein Nicht-Admin, der diese Knoepfe erreicht, saehe ein stilles No-Op.
2. **Der neue Trigger `public.guard_profile_privileges()` wirft `42501`**, wenn ein Nicht-Admin `role` oder `is_approved` aendert. Dieser Fehler kommt zwar als echter Fehler zurueck — wird aber ebenfalls verworfen, weil `error` nicht destrukturiert wird. Fuer den Admin-Pfad selbst ist der Trigger folgenlos (`private.is_admin()` ist wahr).

**Nicht ausgebaut** (Scope-Fence des Plans). Empfehlung fuer Phase 2: `const { error } = await …` und bei Fehler eine deutsche Meldung; die RPC-Aufrufstelle in `admin/page.tsx` ist jetzt das Vorbild dafuer.

### P2-D — Dreifach duplizierte Auth-/Rollen-Pruefung

`admin/page.tsx`, `dashboard/page.tsx` und `dashboard/restaurant/[id]/edit/page.tsx` wiederholen denselben Guard. Zentralisierung ist ausdruecklich nach Phase 2 verschoben (CONTEXT `<deferred>`), wo der Schreibpfad ohnehin umgebaut wird.

## Deferred-Items — Stand

- **D-1** (Selbstbefoerderung ueber `profiles`) — **geschlossen** durch den Trigger `guard_profile_privileges()` in der Baseline-Migration. Diese Plaene haben nichts daran geaendert; das Admin-Panel ist nicht betroffen, weil `private.is_admin()` fuer Admins wahr ist.
- **D-2** (`admin/page.tsx` mit `select("*")`) — **geschlossen** durch Task 2 dieses Plans.
- **D-3** (`typecheck` rot wegen `scripts/smoke-concurrent-signup.mts`) — **umgangen, nicht geloest.** `tsconfig.json` schliesst `scripts` und `supabase` aus. Die sieben Fehler im Smoke-Skript existieren weiterhin und tauchen wieder auf, sobald 01-10 das Skript scharf schaltet.
- **D-4** (`lint` rot) — **geschlossen.** `supabase/.temp/**` ist in `eslint.config.mjs` ignoriert, die `any`-Befunde in `src/**` sind durch 01-08 beseitigt. `npm run lint` → Exit 0.

## Offene Punkte / unbelegt

- **Das Admin-Panel wurde nicht im Browser durchgeklickt.** Der RPC-Aufruf ist typseitig und per pgTAP belegt, aber ein echter Login als Admin mit sichtbarer Nutzerliste steht aus — Kandidat fuer einen `checkpoint:human-verify` in 01-10/01-11.
- **Der Kollisionspfad der Registrierung ist app-seitig unbelegt.** Dass der Trigger `anna` → `anna-2` vergibt, ist durch `050-signup-slug.sql` SQL-seitig bewiesen; dass die UI danach den richtigen Hinweis zeigt, ist es nicht. Das Smoke-Skript aus 01-02 (`scripts/smoke-concurrent-signup.mts`) ist der vorgesehene Beleg und wird in 01-10 scharf geschaltet.
- **Kein `supabase db push`, kein `vercel`-Kommando ausgefuehrt** — auftragsgemaess.
- **`npm run build` lief mit den Werten des lokalen Stacks** (`http://127.0.0.1:54321` + lokaler Publishable Key), inline uebergeben. Es existiert bewusst **kein `.env.local`**: Next.js laedt `.env`-Dateien vor `next.config.ts`, eine vorhandene Datei wuerde den Negativtest entwerten.

## Self-Check: PASSED

- `src/lib/slug.ts` — vorhanden, exportiert `generateSlug`, enthaelt alle vier Transliterationen `ae`/`oe`/`ue`/`ss`
- `src/app/signup/actions.ts`, `src/app/signup/page.tsx`, `src/app/admin/page.tsx`, `src/components/admin-user-list.tsx`, `src/app/login/page.tsx` — geaendert
- `npm run typecheck`, `npm run lint`, `npm run build`, `npm run db:test:local` nach der letzten Aenderung erneut ausgefuehrt

_Commits werden vom Orchestrator erstellt; dieser Lauf hat auftragsgemaess nicht committet._
