// Zwilling von public.slugify() aus supabase/migrations/20260807000000_initial_schema.sql.
//
// Beide Fassungen MUESSEN wortgleich dasselbe liefern. Divergieren die Regeln,
// zeigt das Formular dem Nutzer einen anderen Slug an, als der Trigger ihm
// tatsaechlich vergibt - genau der Fehler, den die alte Kopie hatte:
// .replace(/[^a-z0-9\s-]/g, "") machte aus "Mueller" ein "mller", waehrend SQL
// "mueller" erzeugt.
//
// SQL-Referenz (Reihenfolge ist load-bearing):
//   lower -> ae/oe/ue/ss -> [^a-z0-9]+ zu '-' -> '-{2,}' zu '-'
//   -> fuehrende/nachfolgende '-' entfernen -> auf 48 Zeichen kuerzen

export function generateSlug(input: string): string {
  return (input ?? "")
    .toLowerCase()
    .replace(/ä/g, "ae")
    .replace(/ö/g, "oe")
    .replace(/ü/g, "ue")
    .replace(/ß/g, "ss")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/-{2,}/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 48);
}
