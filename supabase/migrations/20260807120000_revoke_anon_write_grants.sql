-- ============================================================================
-- 002 — Schreibrechte der anonymen Rolle entziehen
-- ============================================================================
--
-- Befund aus dem pgTAP-Lauf gegen das gehostete Projekt (Test 060-20):
-- Gehostete Supabase-Projekte vergeben per ALTER DEFAULT PRIVILEGES an anon,
-- authenticated und service_role weitreichende Rechte auf alles, was in public
-- entsteht. Der lokale Stack der CLI tut das nicht — deshalb war der Test
-- lokal gruen und remote rot. Genau dafuer laeuft die Suite gegen das echte
-- Projekt.
--
-- Konkret hatte anon INSERT, UPDATE, DELETE und TRUNCATE auf allen neun
-- Tabellen in public.
--
-- Warum das trotzdem kein offenes Tor war: RLS ist auf allen neun Tabellen
-- aktiv, und es gibt keine einzige Policy, die anon schreiben laesst. Ein
-- INSERT haette an der Policy scheitern muessen.
--
-- Warum es dennoch weg muss: Es fehlt eine Ebene. Solange das Recht besteht,
-- haengt die Sicherheit an einer einzigen Bedingung — dass jede kuenftige
-- Policy ihre TO-Klausel korrekt setzt. Eine vergessene oder auf `public`
-- gesetzte Klausel wuerde anonyme Schreibzugriffe sofort durchlassen. Ohne das
-- Recht scheitert der Zugriff bereits eine Stufe frueher mit 42501.
--
-- Additive Migration: Ab dem ersten db push gilt im Projekt "nur noch
-- additive Migrationen" — die Baseline wird nicht mehr angefasst.
-- ============================================================================

-- Bestehende Objekte -------------------------------------------------------

revoke insert, update, delete, truncate
  on all tables in schema public
  from anon;

-- TRUNCATE braucht die App nirgends; ein versehentliches truncate waere ein
-- Totalverlust ohne RLS-Schutz (RLS greift bei TRUNCATE nicht).
revoke truncate on all tables in schema public from authenticated;

-- Kuenftige Objekte --------------------------------------------------------
-- Ohne diesen Block bekaeme die naechste per Migration angelegte Tabelle die
-- Rechte erneut, und der Test waere beim naechsten Schema-Zuwachs wieder rot.

alter default privileges in schema public
  revoke insert, update, delete, truncate on tables from anon;

alter default privileges in schema public
  revoke truncate on tables from authenticated;

-- Sicherheitsnetz: dieselben Vorgaben fuer Objekte, die unter der Rolle
-- postgres entstehen (Migrationen laufen unter postgres).
alter default privileges for role postgres in schema public
  revoke insert, update, delete, truncate on tables from anon;

alter default privileges for role postgres in schema public
  revoke truncate on tables from authenticated;
