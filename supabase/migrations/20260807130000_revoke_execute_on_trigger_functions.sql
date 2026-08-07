-- ============================================================================
-- 003 — EXECUTE auf Trigger-Funktionen entziehen
-- ============================================================================
--
-- Befund des Supabase-Advisors (`anon_security_definer_function_executable`,
-- `authenticated_security_definer_function_executable`):
--
--   public.handle_new_user()           -> trigger
--   public.guard_profile_privileges()  -> trigger
--
-- Beide sind SECURITY DEFINER und liegen im ueber PostgREST exponierten Schema
-- `public`. Damit stehen sie formal als /rest/v1/rpc/<name> zur Verfuegung.
--
-- Praktisches Risiko: gering. PostgREST kann den Pseudotyp `trigger` nicht
-- serialisieren, ein RPC-Aufruf scheitert. Aber "scheitert vermutlich" ist
-- kein Sicherheitsmodell — die Rechte gehoeren dorthin, wo sie gebraucht
-- werden, und ein Trigger braucht kein EXECUTE fuer Endnutzerrollen.
--
-- PostgreSQL prueft das EXECUTE-Recht auf eine Trigger-Funktion beim ANLEGEN
-- des Triggers, nicht bei jedem Ausloesen. Der Entzug bricht die Trigger also
-- nicht. Verifiziert: nach dieser Migration laeuft die pgTAP-Suite weiter
-- gruen, insbesondere 050-signup-slug.sql, das drei Registrierungen ueber
-- handle_new_user() abwickelt, und 020-rls-admin.sql, das
-- guard_profile_privileges() ausloest.
--
-- admin_list_profiles() bleibt fuer `authenticated` aufrufbar — das ist der
-- Zweck der Funktion, und sie prueft intern private.is_admin(). Fuer `anon`
-- wird das Recht entzogen: ein nicht angemeldeter Aufrufer hat dort nichts
-- verloren, und der Fehler soll bei den Rechten auftreten statt in der Funktion.
--
-- public.rls_auto_enable() wird bewusst NICHT angefasst — die Funktion stammt
-- nicht aus diesem Projekt, sondern aus der Supabase-Plattform.
-- ============================================================================

revoke execute on function public.handle_new_user() from anon, authenticated;
revoke execute on function public.guard_profile_privileges() from anon, authenticated;

revoke execute on function public.admin_list_profiles() from anon;
