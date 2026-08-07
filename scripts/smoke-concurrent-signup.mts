// Beweist Erfolgskriterium 1: Zwei GLEICHZEITIGE Registrierungen mit identischem
// Wunsch-Slug fuehren beide zu einem funktionierenden Konto.
//
// Warum nicht pgTAP: pgTAP laeuft in einer Transaktion und kann echte
// Nebenlaeufigkeit prinzipiell nicht abbilden. 050-signup-slug.sql deckt nur den
// sequenziellen Fall ab.
//
// Aufruf:  npm run smoke
//          (= node --env-file=.env.local scripts/smoke-concurrent-signup.mts)
//
// Bewusst ohne TypeScript-Annotationen geschrieben, damit `node --check` als
// Syntax-Gate nutzbar bleibt. Die Endung .mts ist nur wegen ESM noetig.

import { createClient } from "@supabase/supabase-js";

function required(name, value) {
  if (!value) {
    console.error(`[tastebook] Umgebungsvariable ${name} fehlt. Bitte in .env.local setzen.`);
    process.exit(1);
  }
  return value;
}

const SUPABASE_URL = required(
  "NEXT_PUBLIC_SUPABASE_URL",
  process.env.NEXT_PUBLIC_SUPABASE_URL
);
const SUPABASE_PUBLISHABLE_KEY = required(
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
);

const supabase = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);

const runId = `smoke-${Date.now()}`;
const desiredSlug = runId;
const password = `Sm0ke!${Date.now()}xY`;
const emailA = `${runId}-a@example.invalid`;
const emailB = `${runId}-b@example.invalid`;

console.log(`[tastebook] Starte zwei gleichzeitige Registrierungen mit Wunsch-Slug "${desiredSlug}" ...`);

// Entscheidend: beide Promises werden ANGELEGT und dann gemeinsam awaited.
// Kein einzelnes `await` pro Aufruf — sonst waere es sequenziell und der Test
// wertlos.
const signUpA = supabase.auth.signUp({
  email: emailA,
  password,
  options: { data: { display_name: `${runId} A`, slug: desiredSlug } },
});
const signUpB = supabase.auth.signUp({
  email: emailB,
  password,
  options: { data: { display_name: `${runId} B`, slug: desiredSlug } },
});

const [resultA, resultB] = await Promise.all([signUpA, signUpB]);

for (const [label, result] of [["A", resultA], ["B", resultB]]) {
  if (result.error) {
    console.error(
      `[tastebook] FEHLGESCHLAGEN: Registrierung ${label} wurde abgelehnt: ${result.error.message}`
    );
    console.error(
      "[tastebook] Das ist der alte Slug-Kollisions-Bug: die Unique-Verletzung im Trigger rollt den auth.users-INSERT mit zurueck."
    );
    process.exit(1);
  }
  if (!result.data?.user?.id) {
    console.error(`[tastebook] FEHLGESCHLAGEN: Registrierung ${label} lieferte keine user.id.`);
    process.exit(1);
  }
}

const idA = resultA.data.user.id;
const idB = resultB.data.user.id;

// Nur id und slug lesen. `email` ist ab dieser Phase per Spalten-GRANT fuer
// anon/authenticated gesperrt (R1) und wird hier bewusst nicht angefasst.
const { data: profiles, error: profilesError } = await supabase
  .from("profiles")
  .select("id, slug")
  .in("id", [idA, idB]);

if (profilesError) {
  console.error(`[tastebook] FEHLGESCHLAGEN: Profile konnten nicht gelesen werden: ${profilesError.message}`);
  process.exit(1);
}

if (!profiles || profiles.length !== 2) {
  console.error(
    `[tastebook] FEHLGESCHLAGEN: Erwartet wurden 2 Profile, gefunden ${profiles ? profiles.length : 0}.`
  );
  process.exit(1);
}

const slugs = profiles.map((p) => p.slug).sort();
const expected = [desiredSlug, `${desiredSlug}-2`].sort();

if (slugs[0] !== expected[0] || slugs[1] !== expected[1]) {
  console.error(
    `[tastebook] FEHLGESCHLAGEN: Erwartete Slugs ${JSON.stringify(expected)}, tatsaechlich ${JSON.stringify(slugs)}.`
  );
  process.exit(1);
}

console.log(`[tastebook] OK: Beide Konten existieren mit den Slugs "${slugs[0]}" und "${slugs[1]}".`);
console.log("[tastebook] Aufraeumen: Die folgenden Testkonten koennen im Supabase-Dashboard geloescht werden:");
console.log(`  - ${emailA}`);
console.log(`  - ${emailB}`);
