import type { NextConfig } from "next";

// Ebene 1 der Env-Validierung (DEPL-04): Buildabbruch mit benannter Meldung.
// Laeuft in Node zu Buildbeginn und wird nicht gebuendelt — hier ist der
// dynamische process.env[k]-Zugriff korrekt und richtig (RESEARCH §9.2).
const REQUIRED = [
  "NEXT_PUBLIC_SUPABASE_URL",
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
] as const;

const missing = REQUIRED.filter((k) => !process.env[k]);
if (missing.length > 0) {
  throw new Error(
    `[tastebook] Fehlende Umgebungsvariablen: ${missing.join(", ")}.\n` +
      `Lokal: in .env.local eintragen (Vorlage: .env.example).\n` +
      `Vercel: Project Settings > Environment Variables fuer Production, Preview UND Development setzen,\n` +
      `danach neu deployen - NEXT_PUBLIC_* wird zur Buildzeit fest eingebettet.`
  );
}

const nextConfig: NextConfig = {
  /* config options here */
};

export default nextConfig;
