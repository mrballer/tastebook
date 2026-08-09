---
phase: 1
slug: fundament-go-live
status: draft
nyquist_compliant: false
wave_0_complete: false
created: 2026-08-07
---

# Phase 1 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.
> Quelle: `01-RESEARCH.md` §12 Validation Architecture.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework (DB)** | pgTAP über `supabase test db` (Supabase CLI 2.111.0) — **benötigt Docker** |
| **Framework (DB, Fallback ohne Docker)** | `supabase db query --linked --file <datei>` + Prüfung auf `^not ok` |
| **Framework (TypeScript)** | keins — Phase 1 ist SQL + Konfiguration. Statische Gates: `tsc --noEmit`, `eslint`, `next build` |
| **Config file** | keine — pgTAP wird von der CLI selbst an- und abgeschaltet |
| **Test dir** | `supabase/tests/*.sql` (existiert noch nicht → Wave 0) |
| **Quick run command** | `npm run typecheck && npm run lint` |
| **Full suite command** | `npm run db:test && npm run typecheck && npm run lint && npm run build && npm run db:advisors` |
| **Estimated runtime** | Quick ~15 s · Full ~2–3 min |

---

## Sampling Rate

- **After every task commit:** `npm run typecheck && npm run lint` (< 15 s)
- **After every plan wave:** `npm run db:test && npm run build`
- **Before `/gsd:verify-work`:** komplette Suite + `npm run db:advisors` (`--fail-on error`) + manueller End-to-End-Durchlauf
- **Max feedback latency:** 15 s

---

## Per-Task Verification Map

| Requirement | Behavior | Test Type | Automated Command | File Exists | Status |
|-------------|----------|-----------|-------------------|-------------|--------|
| FOUND-01 | Migration ist nachweislich angewendet (positiv geprüft, nicht „kein Fehler") | smoke | `npx supabase migration list --linked` + Seed-Zählung via `scripts/verify-schema.sql` | ❌ W0 | ⬜ pending |
| FOUND-02 | Bewertung 3,7 wird abgelehnt, 3,5 angenommen | unit | `supabase test db --linked supabase/tests/010-schema.sql` | ❌ W0 | ⬜ pending |
| FOUND-03 | NULL-Bewertung ist in der DB erlaubt | unit | `… supabase/tests/010-schema.sql` | ❌ W0 | ⬜ pending |
| FOUND-04 | Rekursion tot, Admin-CRUD auf allen drei Tabellen läuft | integration | `… supabase/tests/020-rls-admin.sql` | ❌ W0 | ⬜ pending |
| FOUND-05 | Kein nacktes `auth.uid()`, jede Policy mit `TO`, jeder Definer mit gepinntem `search_path` | unit (statisch) | `… supabase/tests/060-hygiene.sql` + `npm run db:advisors` | ❌ W0 | ⬜ pending |
| FOUND-06 | Fremder Bildordner schreibgeschützt, eigener les-, schreib- und löschbar | integration | `… supabase/tests/040-storage.sql` | ❌ W0 | ⬜ pending |
| FOUND-07 | Neue Spalten vorhanden und wertebereichsgeprüft | unit | `… supabase/tests/010-schema.sql` | ❌ W0 | ⬜ pending |
| FOUND-08 | Drei identische Wunsch-Slugs → drei funktionierende Konten | integration | `… supabase/tests/050-signup-slug.sql` | ❌ W0 | ⬜ pending |
| FOUND-08 | **Zwei gleichzeitige** Registrierungen mit gleichem Slug | e2e | `node --env-file=.env.local scripts/smoke-concurrent-signup.mts` | ❌ W0 | ⬜ pending |
| FOUND-09 | Join-Indizes für Küche/Stil/Tag existieren | unit | `… supabase/tests/010-schema.sql` | ❌ W0 | ⬜ pending |
| FOUND-10 | Suite läuft und schlägt rot aus, wenn etwas kaputt ist | meta | `npm run db:test` | ❌ W0 | ⬜ pending |
| DEPL-01 | Schema liegt auf dem neuen Supabase-Projekt | smoke | Verifikationsblock aus RESEARCH §11 | ❌ W0 | ⬜ pending |
| DEPL-02 | App spricht mit Publishable Key, kein `anon` mehr im Code | smoke | Deployte URL lädt Daten; `grep -rn "ANON_KEY" src/` ist leer | ✅ | ⬜ pending |
| DEPL-03 | Öffentlich erreichbar | smoke | `curl -sS -o /dev/null -w '%{http_code}' <vercel-url>` → 200 | ✅ | ⬜ pending |
| DEPL-04 | Fehlende Env-Variable erzeugt benannten Fehler | integration | `env -u NEXT_PUBLIC_SUPABASE_URL npm run build` → Exit ≠ 0, Meldung nennt Variable | ❌ W0 | ⬜ pending |
| DEPL-05 | Keine `any` mehr auf Abfrageergebnissen | static | `npm run typecheck` + `! grep -rn ": any\|as any\|any\[\]" src/app src/components` | ✅ | ⬜ pending |
| BROW-08 | Archiviert: unsichtbar für Fremde, sichtbar für Besitzer | integration | `… supabase/tests/030-rls-archived.sql` | ❌ W0 | ⬜ pending |
| BROW-08 | Direktlink im anonymen Browser | e2e/manuell | Privates Fenster → Detail-URL eines archivierten Restaurants → 404 | manuell | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] **Entscheidung Docker ja/nein** — blockiert alle pgTAP-Tasks. `checkpoint:human-verify`, so früh wie möglich in der Phase
- [ ] `supabase/tests/_helpers.sql` — Rollen-Impersonation (`act_as`, `act_as_anon`, `make_user`); pg_prove teilt keinen Zustand zwischen Dateien, daher pro Datei einbinden
- [ ] `supabase/tests/010-schema.sql` — FOUND-01/02/03/07/09
- [ ] `supabase/tests/020-rls-admin.sql` — FOUND-04
- [ ] `supabase/tests/030-rls-archived.sql` — BROW-08
- [ ] `supabase/tests/040-storage.sql` — FOUND-06
- [ ] `supabase/tests/050-signup-slug.sql` — FOUND-08
- [ ] `supabase/tests/060-hygiene.sql` — FOUND-05
- [ ] `scripts/verify-schema.sql` — Verifikationsblock aus RESEARCH §11
- [ ] `scripts/smoke-concurrent-signup.mts` — zwei parallele `signUp()` mit identischem Slug (`.mts` zwingend, `.ts` scheitert ohne `"type":"module"`)
- [ ] npm-Skripte: `db:types`, `db:push`, `db:test`, `db:advisors`, `typecheck`, `smoke`
- [ ] `"engines": { "node": ">=22.18" }` + `.nvmrc`

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Supabase-Projekt anlegen, Region Frankfurt, JWT-Signaturschlüssel migrieren, „Confirm email" deaktivieren | DEPL-01 | Dashboard-Aktionen, kein CLI-Äquivalent für Projekterstellung | RESEARCH §11 Schritte 1–4 |
| Vercel-CLI autorisieren (`vercel login`, bestehender Account, Scope `hnl-abs`) | DEPL-03 | Geräte-Flow braucht den Browser, kein reines CLI-Äquivalent. Kontoerstellung entfällt — korrigiert 2026-08-09 | RESEARCH §11 Schritt 14 |
| Kompletter End-to-End-Durchlauf auf der deployten URL | Erfolgskriterium 1 | Bild-Upload und Browserverhalten sind nicht sinnvoll automatisierbar in dieser Phase | RESEARCH §12 „End-to-End-Smoke-Test", 10 Schritte |
| Archivierter Direktlink im privaten Fenster | BROW-08 | Browser-Session-Verhalten | Privates Fenster → Detail-URL → muss 404 liefern |

---

## Erwartete, korrekte Warnungen

Der Supabase-Performance-Advisor meldet `multiple_permissive_policies` für `public.restaurants` (SELECT). **Das ist beabsichtigt** — es ist die BROW-08-Konstruktion (zwei permissive Policies: „nicht archiviert für alle" + „archiviert nur für Besitzer/Admin"). Deshalb läuft das Gate mit `--fail-on error`, nicht `--fail-on warn`. Diese Erwartung nicht „wegreparieren".

---

## Validation Sign-Off

- [ ] Alle Tasks haben automatisierte Verifikation oder eine Wave-0-Abhängigkeit
- [ ] Sampling-Kontinuität: keine 3 aufeinanderfolgenden Tasks ohne automatisierte Prüfung
- [ ] Wave 0 deckt alle als MISSING markierten Referenzen ab
- [ ] Keine Watch-Mode-Flags
- [ ] Feedback-Latenz < 15 s
- [ ] `nyquist_compliant: true` im Frontmatter gesetzt

**Approval:** pending
