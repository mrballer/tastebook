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

**Status:** ✅ **GESCHLOSSEN in Plan 01-09, Task 2.** `src/app/admin/page.tsx`
ruft jetzt `supabase.rpc("admin_list_profiles")` und prueft `error`. Zusaetzlich
wurde die zweite Fundstelle `src/app/dashboard/page.tsx:37` in Plan 01-08
auf eine explizite Spaltenliste (`id, display_name, slug, is_approved`,
**ohne** `email`) umgestellt. Laufzeitbeleg gegen den lokalen PostgREST:
`?select=*` und `?select=email` liefern `42501`, die explizite Liste `HTTP 200`.

---

## D-3 — `npm run typecheck` ist rot (vorbestehend)

7 Fehler, alle in `scripts/smoke-concurrent-signup.mts` (aus Plan 01-02):
implizite `any` in der Cookie-Bruecke sowie `Promise.allSettled`-Ergebnisse,
die nicht auf `fulfilled` eingegrenzt werden (`string | AuthResponse`).

**Nicht** von 01-04/01-05 verursacht — beide Plaene fassen ausschliesslich
SQL an. Gehoert in den Plan, der das Smoke-Skript scharf schaltet (01-10).

**Status nach 01-07/01-08/01-09:** ⚠️ **umgangen, nicht geloest.**
`tsconfig.json` schliesst `scripts` und `supabase` aus, deshalb ist
`npm run typecheck` gruen. Die sieben Fehler im Smoke-Skript existieren
unveraendert und tauchen wieder auf, sobald 01-10 das Skript scharf schaltet.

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

**Status nach 01-08:** ✅ **GESCHLOSSEN.** `supabase/.temp/**` und
`supabase/.branches/**` sind in `eslint.config.mjs` ignoriert, die 27
`any`-Befunde und der `prefer-const`-Fehler in `src/**` sind beseitigt.
`npm run lint` → Exit 0 (0 Fehler, 11 Warnungen).

---

## D-5 — `restaurant-form.tsx` erfindet Bewertungen (Phase-2-Uebertrag) — **ERLEDIGT 2026-08-09**

**Behoben in Quick-Task `260809-qbn`**, vorgezogen aus Phase 2: Die Vorbelegung ist
jetzt `?? null` statt `|| 3`, `RatingInput` nimmt `number | null`, ein zweiter Klick auf
denselben Stern entfernt die Bewertung wieder, und die Anzeige zeigt `–` statt `{value}.0`.
Anlass war ein realer Nutzungsfall: der User konnte kein Restaurant anlegen und wollte
alle nicht zwingenden Felder optional haben. Die halben Sterne bleiben Phase 2.

**Gefunden in:** Plan 01-08 (dort ausdruecklich als „nicht anfassen" gefuehrt).

Zwei Stellen im Eingabe-Widget, beide durch den Scope-Fence Phase 2 zugewiesen:

1. **Zeilen 119–131:** `restaurant?.rating_overall || 3` setzt beim Bearbeiten
   eines importierten Restaurants **ohne** Bewertung stillschweigend eine `3`
   und speichert sie beim naechsten Absenden fest. `|| 3` schluckt ausserdem
   eine echte `0`. **Muss vor Phase 4 (Import) behoben sein.**
2. **Zeile 82:** `RatingInput` rendert `{value}.0` — derselbe Bug, der in
   `rating-display.tsx` behoben wurde. Heute harmlos (das Widget erzeugt nur
   ganze Zahlen 1–5), zeigt aber `3.5.0`, sobald ein halb bewertetes
   Restaurant bearbeitet wird. Mit dem Halbstern-Widget (RATE-01..05)
   zwingend mitzuerledigen.

---

## D-6 — Admin-Mutationen pruefen `error` nicht (Phase-2-Uebertrag)

**Gefunden in:** Plan 01-09 (dort per Scope-Fence ausdruecklich nicht ausgebaut).

`approveUser` und `toggleAdmin` in `src/components/admin-user-list.tsx`
verwerfen `error` und rufen `router.refresh()` auch nach einem Fehlschlag.
Zwei stumme Pfade:

- **RLS-Ablehnung bei UPDATE liefert 0 Zeilen und keinen Fehler** — ein
  Nicht-Admin saehe ein stilles No-Op.
- **`public.guard_profile_privileges()` wirft `42501`**, wenn ein Nicht-Admin
  `role`/`is_approved` aendert. Der Fehler kaeme zurueck, wird aber verworfen.
  Fuer den Admin-Pfad selbst folgenlos (`private.is_admin()` ist wahr).

Vorbild fuer die Reparatur ist jetzt die geprueste `.rpc()`-Aufrufstelle in
`src/app/admin/page.tsx`.
