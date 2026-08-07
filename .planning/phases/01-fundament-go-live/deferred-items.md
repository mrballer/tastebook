# Deferred Items — Phase 01 Fundament & Go-Live

Ausserhalb des Auftrags der Plaene 01-04 und 01-05 entdeckt. **Nicht** dort
behoben (Scope Boundary), sondern hier notiert, damit sie nicht verloren gehen.

---

## D-1 — Rechte-Eskalation ueber `public.profiles` (Sicherheit, hoch)

**Gefunden in:** Plan 01-04, beim Nachziehen der fehlenden Tabellen-Grants
(Abschnitt 7b der Baseline-Migration).

**Sachverhalt:** `profiles_update_self` erlaubt einem eingeloggten Nutzer,
seine eigene Zeile zu aendern — **spaltenlos**. Zusammen mit dem
Tabellen-GRANT `update on public.profiles to authenticated` kann jeder Nutzer
per PostgREST

```
PATCH /rest/v1/profiles?id=eq.<eigene-id>   { "role": "admin", "is_approved": true }
```

sich selbst zum Admin machen. RLS prueft Zeilen, nicht Spalten.

**Warum hier nicht behoben:**
- Der Zustand ist nicht neu, sondern der vom Autor der Baseline beabsichtigte
  (die Migration ging von automatisch vergebenen Default-Privileges aus).
- `src/components/admin-user-list.tsx` schreibt `role` und `is_approved`
  direkt aus dem Browser als `authenticated`. Ein Spalten-GRANT-Fix
  (`grant update (display_name, avatar_url, slug)`) wuerde die Admin-Oberflaeche
  sofort brechen und braucht einen App-Umbau — eine Architekturentscheidung
  (Deviation Rule 4), keine Reparatur im Testauftrag.

**Empfohlene Loesung (additiv, bricht nichts):** ein `before update`-Trigger auf
`public.profiles`, der Aenderungen an `role` und `is_approved` nur durchlaesst,
wenn `private.is_admin()` wahr ist. Der Admin-UI-Pfad bleibt funktionsfaehig,
die Selbstbefoerderung ist zu. Dazu eine Assertion in `020-rls-admin.sql`:
Nutzer B setzt sein eigenes `role = 'admin'` → muss `42501` werfen.

**Alternative:** `role`/`is_approved` nur ueber eine `public.admin_set_role()`-RPC
(security definer, `private.is_admin()`-Gate) schreibbar machen — passt zum
bereits vorhandenen `admin_list_profiles()`-Muster, erfordert aber eine
Aenderung an `admin-user-list.tsx`.

**Zeitpunkt:** vor DEPL-03 (oeffentlicher Go-Live). Kandidat fuer Plan 01-07
oder 01-09, die `admin-user-list.tsx` ohnehin anfassen.

---

## D-2 — `src/app/admin/page.tsx` liest `profiles` mit `select("*")`

**Gefunden in:** Plan 01-04, beim Nachvollziehen der Spalten-GRANTs aus
Abschnitt 8.

**Sachverhalt:** Seit R1 hat `authenticated` kein Tabellen-SELECT mehr auf
`public.profiles`, sondern nur Spalten-GRANTs ohne `email`. `select("*")`
liefert damit `42501`. Der vorgesehene Ersatz `public.admin_list_profiles()`
existiert bereits in der Migration, wird aber noch nicht aufgerufen.

**Status:** in den Plaenen 01-07 / 01-09 / 01-11 bereits vorgesehen
(dort wird `admin_list_profiles` genannt). Hier nur als Querverweis notiert —
kein zusaetzlicher Handlungsbedarf, solange diese Plaene laufen.

---

## D-3 — `npm run typecheck` ist rot (vorbestehend)

7 Fehler, alle in `scripts/smoke-concurrent-signup.mts` (aus Plan 01-02):
implizite `any` in der Cookie-Bruecke sowie `Promise.allSettled`-Ergebnisse,
die nicht auf `fulfilled` eingegrenzt werden (`string | AuthResponse`).

**Nicht** von 01-04/01-05 verursacht — beide Plaene fassen ausschliesslich
SQL an. Gehoert in den Plan, der das Smoke-Skript scharf schaltet (01-10).

---

## D-4 — `npm run lint` ist rot (vorbestehend), u. a. wegen eines CLI-Artefakts

182 Fehler / 43 Warnungen. Der weitaus groesste Anteil stammt aus
`supabase/.temp/start-secrets/supabase_edge_runtime_tastebook/main/index.ts` —
einer minifizierten Laufzeitdatei, die die Supabase-CLI beim `start` anlegt.
Sie gehoert nicht in den Lint-Umfang.

**Empfehlung:** `supabase/.temp/` in `eslint.config.mjs` ignorieren
(`ignores: ["supabase/.temp/**"]`). Danach bleiben die echten App-Befunde in
`src/**` uebrig, die DEPL-05 ohnehin adressiert.

**Nicht** von 01-04/01-05 verursacht. Gehoert in den Lint-/Typing-Plan
(01-07 ff.).
