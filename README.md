# Tastebook

Persönliche Restaurant-Bewertungsbücher: Jeder legt sein eigenes „Tastebook" an, trägt selbst getestete Restaurants ein und bewertet sie nach fünf Kriterien (Gesamt, Küche, Service, Ambiente, Preis) in halben Stufen von 1,0 bis 5,0.

**Stack:** Next.js 16 (App Router) · React 19 · Tailwind CSS 4 · shadcn auf Base UI · Supabase (Postgres, Auth, Storage)

## Voraussetzungen

- **Node ≥ 22.18** — die Projektversion steht in `.nvmrc` (24). Mit `nvm use` übernehmen.
- **npm**
- **Docker** — nötig für `supabase start`, `supabase db reset` und `supabase test db`. Ohne Docker läuft die App, aber die Datenbanktests und der lokale Stack nicht.

  Empfehlung: **colima** (MIT-Lizenz, quelloffen, keine Nutzungsbeschränkung, kein Account):

  ```bash
  brew install colima docker
  colima start --cpu 4 --memory 6 --disk 40
  ```

  OrbStack und Docker Desktop funktionieren ebenfalls, sind aber nur für private, nicht-kommerzielle Nutzung kostenlos.

## Lokales Setup

```bash
npm install
cp .env.example .env.local
```

Danach in `.env.local` die beiden Werte aus dem Supabase-Dashboard eintragen (Project Settings → API Keys):

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` — beginnt mit `sb_publishable_`

```bash
npm run dev
```

Die App läuft dann auf http://localhost:3000.

> **Hinweis:** Variablen mit dem Präfix `NEXT_PUBLIC_` werden zur **Buildzeit** fest in das Bundle eingebettet. Wird ein Wert in Vercel geändert, muss neu deployt werden — ein Neustart genügt nicht.

## Datenbank (verknüpftes Supabase-Projekt)

```bash
npx supabase login                        # einmalig: Access Token holen
npx supabase link --project-ref <ref>     # Projekt verknüpfen
```

| Befehl | Was er tut |
|--------|------------|
| `npm run db:push` | Wendet die Migrationen auf das verknüpfte Projekt an |
| `npm run db:types` | Generiert die TypeScript-Typen aus dem Schema des verknüpften Projekts nach `src/types/database.types.ts` |
| `npm run db:test` | Führt die pgTAP-Tests gegen das verknüpfte Projekt aus |
| `npm run db:advisors` | Prüft Sicherheit und Performance; bricht nur bei `error` ab, nicht bei `warn` |

## Lokaler Stack

```bash
npx supabase start        # startet Postgres, Auth, Storage lokal in Docker
npx supabase db reset     # verwirft die lokale DB und wendet die Baseline-Migration frisch an
npm run db:test:local     # pgTAP-Tests gegen die lokale Datenbank
npm run db:types:local    # Typen aus der lokalen Datenbank generieren
```

`supabase db reset` ist der Weg, eine Migration zu proben, bevor sie auf das echte Projekt geht.

## Prüfungen

```bash
npm run typecheck   # tsc --noEmit
npm run lint        # eslint
npm run build       # Produktions-Build
```

## Regeln

- **Ab sofort nur noch additive Migrationen.** Die Baseline wurde einmalig sauber geschrieben; das Fenster dafür ist mit dem ersten `db push` geschlossen.
- **Keine Schema-Änderungen über den SQL-Editor im Supabase-Dashboard.** Das erzeugt Drift zwischen den Migrationsdateien und dem tatsächlichen Schema — die Migrationen sind dann keine verlässliche Quelle mehr.
- Nach jeder schema-berührenden Änderung `npm run db:types` laufen lassen.
