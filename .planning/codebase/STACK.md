---
last_mapped_commit: 5cd1db012e47d5a20be3012afbb14962e83439fb
last_mapped_date: 2026-08-06
---

# Technology Stack

**Analysis Date:** 2026-08-06

## Languages

**Primary:**
- TypeScript 5.9.3 (`typescript: ^5` in `package.json`) - All application code (`src/**/*.ts`, `src/**/*.tsx`)
- SQL (PostgreSQL/Supabase dialect) - Database schema, RLS policies, seed data in `supabase/migrations/001_initial_schema.sql`

**Secondary:**
- CSS (Tailwind CSS v4 syntax, `@theme`/`@custom-variant` directives) - `src/app/globals.css`

## Runtime

**Environment:**
- Node.js — local dev machine reports v24.16.0; no `.nvmrc` or `package.json#engines` field pins a version. **Action for redeploy:** pin a Node version explicitly (Vercel default is fine, but no repo-level guarantee exists) — recommend Node 20 LTS or 22 LTS for Next.js 16 compatibility, matching whatever the new Vercel project uses by default.
- Deployment target: Vercel serverless/edge runtime (implied by `next.config.ts` defaults, `src/proxy.ts` Edge Middleware convention, and README's "Deploy on Vercel" boilerplate). No `vercel.json` present — all config is Next.js defaults.

**Package Manager:**
- npm (lockfile `package-lock.json`, `lockfileVersion: 3`) - present and committed
- No `yarn.lock`, `pnpm-lock.yaml`, or `bun.lockb` found — npm is the canonical package manager

## Frameworks

**Core:**
- Next.js 16.1.6 - App Router (`src/app/`), Server Actions (`"use server"` in `src/app/login/actions.ts`, `src/app/signup/actions.ts`), Server Components (default), Edge Middleware via the new `proxy.ts` convention (`src/proxy.ts`, replaces the legacy `middleware.ts` file name)
- React 19.2.3 / React DOM 19.2.3 - UI runtime, Server Components + Client Components (`"use client"` directives in interactive components like `src/components/restaurant-form.tsx`)

**Styling/UI:**
- Tailwind CSS v4.2.1 (`tailwindcss: ^4`, `@tailwindcss/postcss: ^4`) - CSS-first config via `@theme inline` in `src/app/globals.css` (no `tailwind.config.js`/`.ts` file — v4 convention)
- shadcn 4.0.6 (the new `shadcn` CLI package, not `shadcn-ui`) - component scaffolding tool, config in `components.json` (style: `base-nova`, baseColor: `neutral`, cssVariables: true)
- `@base-ui/react` 1.3.0 - Base UI primitives (the shadcn "base-nova" style is built on Base UI, not Radix UI — this is a notable divergence from older shadcn projects)
- `tw-animate-css` 1.4.0 - Tailwind-compatible animation utilities, imported in `src/app/globals.css`
- `lucide-react` 0.577.0 - icon library (`iconLibrary: "lucide"` in `components.json`)
- `class-variance-authority` 0.7.1, `clsx` 2.1.1, `tailwind-merge` 3.5.0 - className composition utilities, consumed in `src/lib/utils.ts` and `src/components/ui/button-variants.ts`
- `cmdk` 1.1.1 - command palette primitive, backs `src/components/ui/command.tsx`

**Testing:**
- None detected. No Jest/Vitest/Playwright config files, no `*.test.*`/`*.spec.*` files found in `src/`. No `test` script in `package.json`.

**Build/Dev:**
- ESLint 9.39.4 (flat config `eslint.config.mjs`) using `eslint-config-next` 16.1.6 (`core-web-vitals` + `typescript` rule sets)
- PostCSS via `@tailwindcss/postcss` plugin (`postcss.config.mjs`)
- TypeScript compiler in `noEmit` mode (type-checking only; Next.js handles transpilation) — `tsconfig.json`

## Key Dependencies

**Critical:**
- `@supabase/supabase-js` 2.99.1 - Supabase JS client (database queries, auth, storage) — used throughout `src/lib/supabase/*.ts` and `src/components/restaurant-form.tsx`
- `@supabase/ssr` 0.9.0 - SSR-safe Supabase client/cookie bridge for Next.js App Router — powers `src/lib/supabase/client.ts` (browser), `src/lib/supabase/server.ts` (RSC/Server Actions), `src/lib/supabase/middleware.ts` (Edge middleware session refresh)

**Infrastructure:**
- None beyond Supabase — no queue, cache, or message broker dependencies present.

## Configuration

**Environment:**
- No `.env*` files exist in the repository (correctly gitignored via `.env*` rule in `.gitignore`, with an explicit re-exclusion note "can opt-in for committing if needed"). Required variables must be sourced from a `.env.local` file (not committed) or the Vercel project's environment variable dashboard.
- **Required env vars (verified via `grep -rn process.env src/`):**
  - `NEXT_PUBLIC_SUPABASE_URL` — used in `src/lib/supabase/client.ts:5`, `src/lib/supabase/server.ts:8`, `src/lib/supabase/middleware.ts:8`
  - `NEXT_PUBLIC_SUPABASE_ANON_KEY` — used in the same three files
  - Both are read with non-null assertion (`!`) — the app will throw at runtime if unset, with no fallback or validation. This is the exact pair that must be regenerated and set for the new Supabase project during redeploy.
  - No service-role key, no other third-party API keys, and no `SUPABASE_SERVICE_ROLE_KEY` usage detected anywhere in `src/`.

**Build:**
- `next.config.ts` - effectively empty (`const nextConfig: NextConfig = {}`), no custom `images.domains`/`remotePatterns`, no rewrites/redirects, no experimental flags configured. **Note:** since restaurant images are served from a public Supabase Storage bucket (see INTEGRATIONS.md) and the codebase doesn't use `next/image` for them (verify per-file if adding `next/image` later), no `images.remotePatterns` entry currently exists for the Supabase storage domain — will need to be added if `next/image` is introduced against the new Supabase project's storage URL.
- `tsconfig.json` - path alias `@/*` → `./src/*` (used everywhere, e.g. `@/lib/supabase/server`, `@/components/header`)
- `components.json` - shadcn CLI config; `tailwind.config: ""` (empty, consistent with Tailwind v4's CSS-first config with no JS config file)

## Platform Requirements

**Development:**
- Node.js (no pinned version — recommend Node 20+ for Next.js 16 support)
- npm for package management
- A Supabase project (URL + anon key) reachable from `localhost:3000` for `npm run dev` to function (auth and data calls will fail without it)

**Production:**
- Deployment target: Vercel (per README boilerplate and `proxy.ts` Edge Middleware convention, which is a Vercel/Next.js-native pattern). **The original Vercel account and Supabase project referenced by this codebase are no longer available; the project must be connected to a NEW Vercel project and a NEW Supabase project.** Concretely this requires:
  1. New Supabase project provisioned, migration `supabase/migrations/001_initial_schema.sql` applied (via Supabase CLI `supabase db push` or SQL editor)
  2. New Supabase project's `restaurant-images` storage bucket confirmed created (the migration includes `INSERT INTO storage.buckets ...`, so this happens automatically when the migration runs)
  3. New `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` values set in the new Vercel project's environment variables (Production, Preview, and Development scopes as needed)
  4. New Vercel project connected to the GitHub repo `mrballer/tastebook` (`git remote -v` shows `https://github.com/mrballer/tastebook.git`) for CI-based deploys, or deployed via Vercel CLI

---

*Stack analysis: 2026-08-06*
