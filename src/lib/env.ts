// Zentrale Env-Validierung mit benannten Fehlern (DEPL-04).
//
// Bewusst OHNE die serverseitige Import-Sperre: dieses Modul wird auch im
// Browser-Bundle geladen, weil src/lib/supabase/client.ts es importiert.
//
// Ebene 2 von zwei. Ebene 1 ist der Buildabbruch in next.config.ts; hier wird
// zusaetzlich der Fall abgefangen, dass eine Variable gesetzt, aber leer ist.

function required(name: string, value: string | undefined): string {
  if (!value) {
    throw new Error(
      `[tastebook] Umgebungsvariable ${name} fehlt oder ist leer. ` +
        `Siehe .env.example. NEXT_PUBLIC_*-Werte werden beim Build eingebettet - ` +
        `nach einer Aenderung in Vercel neu deployen.`
    );
  }
  return value;
}

// Woertlicher process.env.X-Zugriff ist Pflicht: Next.js inlined NUR den
// literalen Ausdruck. Eine Schleife, ein Objekt-Mapping oder Destructuring
// wuerde im Client-Bundle immer "fehlt" melden (RESEARCH §9.1).
export const SUPABASE_URL = required(
  "NEXT_PUBLIC_SUPABASE_URL",
  process.env.NEXT_PUBLIC_SUPABASE_URL
);

export const SUPABASE_PUBLISHABLE_KEY = required(
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
);
