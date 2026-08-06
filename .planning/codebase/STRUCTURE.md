# Codebase Structure

**Analysis Date:** 2026-08-06

## Directory Layout

```
tastebook/
├── src/
│   ├── proxy.ts                      # Next.js 16 middleware entry (session refresh)
│   ├── app/                          # App Router routes (file-based routing)
│   │   ├── layout.tsx                # Root layout: font, <Header/>, <main> shell
│   │   ├── page.tsx                  # Public home "/" — tastebook grid
│   │   ├── globals.css               # Tailwind v4 + shadcn theme tokens (dark theme, gold accent)
│   │   ├── favicon.ico
│   │   ├── [slug]/
│   │   │   ├── page.tsx              # Public tastebook page "/[slug]"
│   │   │   └── restaurant/[id]/
│   │   │       └── page.tsx          # Public restaurant detail "/[slug]/restaurant/[id]"
│   │   ├── dashboard/
│   │   │   ├── page.tsx              # Owner dashboard "/dashboard" (list, stats, create tastebook)
│   │   │   └── restaurant/
│   │   │       ├── new/page.tsx      # "/dashboard/restaurant/new"
│   │   │       └── [id]/edit/page.tsx # "/dashboard/restaurant/[id]/edit"
│   │   ├── admin/
│   │   │   └── page.tsx              # "/admin" — user approval / role management
│   │   ├── login/
│   │   │   ├── page.tsx              # Client form
│   │   │   └── actions.ts            # "use server" — signInWithPassword
│   │   └── signup/
│   │       ├── page.tsx              # Client form (slug auto-generation)
│   │       └── actions.ts            # "use server" — signUp
│   ├── components/                   # Feature components (mostly "use client")
│   │   ├── header.tsx                # Global nav, client-side auth state
│   │   ├── restaurant-card.tsx       # Presentational card for grids
│   │   ├── restaurant-form.tsx       # Full create/edit form + all restaurant mutations
│   │   ├── admin-user-list.tsx       # Approve/promote users
│   │   ├── rating-display.tsx        # RatingDisplay/OverallRating/SubRatings primitives
│   │   ├── search-and-filter.tsx     # Public page search + filter pills (URL-param driven)
│   │   ├── dashboard-search.tsx      # Dashboard search box (URL-param driven)
│   │   └── ui/                       # shadcn/base-ui design-system primitives
│   │       ├── button.tsx / button-variants.ts   # cva variants split from component
│   │       ├── card.tsx, badge.tsx, input.tsx, input-group.tsx, label.tsx,
│   │       ├── textarea.tsx, select.tsx, dialog.tsx, sheet.tsx, popover.tsx,
│   │       ├── dropdown-menu.tsx, command.tsx, tabs.tsx, avatar.tsx, separator.tsx
│   ├── lib/
│   │   ├── utils.ts                  # cn() — clsx + tailwind-merge helper
│   │   └── supabase/
│   │       ├── server.ts             # createClient() for Server Components/Actions (cookie-based)
│   │       ├── client.ts             # createClient() for Client Components (browser)
│   │       └── middleware.ts         # updateSession() used by src/proxy.ts
│   └── types/
│       └── database.ts               # Hand-maintained Database type mirroring the SQL schema
├── supabase/
│   └── migrations/
│       └── 001_initial_schema.sql    # Tables, triggers, RLS policies, seed data, storage bucket
├── public/                           # Static assets (SVGs from create-next-app scaffold)
├── components.json                   # shadcn config (style: base-nova, aliases, base-ui iconLibrary)
├── eslint.config.mjs                 # Flat config: eslint-config-next core-web-vitals + typescript
├── next.config.ts                    # Empty/default Next.js config
├── postcss.config.mjs                # Tailwind v4 PostCSS plugin
├── tsconfig.json                     # Strict TS, path alias @/* -> src/*
└── package.json
```

## Directory Purposes

**`src/app/`:**
- Purpose: Next.js App Router routes — every folder is a URL segment, every `page.tsx` is a Server Component by default
- Contains: `page.tsx` files, colocated `actions.ts` Server Action files (only under `login/` and `signup/`), `layout.tsx`, `globals.css`
- Key files: `src/app/layout.tsx` (shell), `src/app/page.tsx` (home)

**`src/components/`:**
- Purpose: feature-level React components shared across routes; almost all are `"use client"` because they either hold interactive state or perform browser-side Supabase mutations
- Contains: one file per component, PascalCase named export matching filename in kebab-case
- Key files: `src/components/restaurant-form.tsx` (largest, owns restaurant CRUD), `src/components/header.tsx` (global nav)

**`src/components/ui/`:**
- Purpose: shadcn-generated / base-ui-derived generic design-system primitives (not feature-specific)
- Contains: one component per file; variant configs (`cva`) that need to be importable into Server Components are split into separate `*-variants.ts` files (see `button.tsx` + `button-variants.ts`) to avoid forcing `"use client"` on server-side consumers of just the class-name function
- Generated: initially scaffolded by `shadcn` CLI (`components.json` present), subsequently hand-edited

**`src/lib/supabase/`:**
- Purpose: Supabase client construction, one factory per execution context
- Contains: `server.ts` (Server Components/Actions), `client.ts` (Client Components), `middleware.ts` (proxy/middleware only)
- Key files: all three — this is the entire data-access abstraction layer in the app

**`src/types/`:**
- Purpose: shared TypeScript types
- Contains: `database.ts` only — a manually written mirror of the Postgres schema (not generated via `supabase gen types`)

**`supabase/migrations/`:**
- Purpose: source of truth for schema, RLS policies, triggers, and seed data
- Contains: a single migration file (`001_initial_schema.sql`) — no migration history yet beyond initial schema

**`public/`:**
- Purpose: static assets served at the site root
- Contains: default `create-next-app` SVGs (not yet replaced with Tastebook branding assets)

## Key File Locations

**Entry Points:**
- `src/proxy.ts`: Next.js 16 middleware (session cookie refresh on every request)
- `src/app/layout.tsx`: root HTML shell, global `<Header/>`
- `src/app/page.tsx`: public home route

**Configuration:**
- `tsconfig.json`: strict mode, `@/*` → `src/*` path alias
- `components.json`: shadcn CLI config (style `base-nova`, base color `neutral`, icon library `lucide`)
- `eslint.config.mjs`: flat ESLint config extending `eslint-config-next` core-web-vitals + typescript
- `next.config.ts`: default/empty — no custom Next.js config yet
- Environment variables: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` (read directly via `process.env` in `src/lib/supabase/*.ts`; no `.env.example` present)

**Core Logic:**
- `src/lib/supabase/server.ts` / `client.ts`: all data access originates here
- `src/components/restaurant-form.tsx`: all restaurant create/update/archive/image-upload/category-sync logic
- `supabase/migrations/001_initial_schema.sql`: authorization logic (RLS), schema constraints, auto-profile-creation trigger

**Testing:**
- Not applicable — no test framework, test files, or test scripts configured (see TESTING.md if generated separately; `package.json` has no `test` script).

## Naming Conventions

**Files:**
- Route files: fixed Next.js names (`page.tsx`, `layout.tsx`, `actions.ts`) inside kebab-case-free bracketed/plain directories (`[slug]`, `[id]`, `dashboard`, `restaurant`, `new`, `edit`)
- Component files: kebab-case matching the exported component in PascalCase, e.g. `restaurant-card.tsx` exports `RestaurantCard`, `admin-user-list.tsx` exports `AdminUserList`
- Variant files: `<component>-variants.ts` alongside `<component>.tsx` when a `cva()` config must be shared between server- and client-rendered contexts (only `button-variants.ts` today)

**Directories:**
- Route segments use Next.js dynamic-segment brackets: `[slug]`, `[id]`
- Nested resource routes follow REST-ish nesting: `dashboard/restaurant/new`, `dashboard/restaurant/[id]/edit`

## Where to Add New Code

**New Public/Auth Route:**
- Add a folder + `page.tsx` under `src/app/`, following existing patterns: async Server Component, `createClient()` from `src/lib/supabase/server.ts`, `redirect()`/`notFound()` guards as needed.
- If it needs a privileged write on submit, prefer adding a colocated `actions.ts` with `"use server"` functions (pattern: `src/app/login/actions.ts`) rather than a fully client-side mutation, especially for anything security-sensitive.

**New Feature Component (interactive):**
- Add to `src/components/` as `kebab-case.tsx` with `"use client"` at the top if it uses hooks/browser APIs or the browser Supabase client (`src/lib/supabase/client.ts`).
- If it's presentational only and used inside a Server Component tree without needing client interactivity, it can omit `"use client"` (see `src/components/restaurant-card.tsx`, `src/components/rating-display.tsx` — both are marked `"use client"` currently but contain no client-only hooks; follow existing file's directive rather than removing it without reason).

**New Generic UI Primitive:**
- Add to `src/components/ui/` via `npx shadcn add <component>` (config in `components.json`) or hand-write following the existing pattern: separate `cva()` variants into a `*-variants.ts` file if the component will be consumed by both Server and Client Components.

**New Database Table/Column:**
- Add a new numbered migration file under `supabase/migrations/` (e.g. `002_*.sql`) — do not edit `001_initial_schema.sql` in place.
- Update `src/types/database.ts` to match (Row/Insert/Update shapes) — this is currently manual, not code-generated.
- Add RLS policies for the new table in the same migration; public read + owner-scoped write is the established pattern (see any `CREATE POLICY` block in `001_initial_schema.sql`).

**Shared Utilities:**
- Add to `src/lib/` (top level for cross-cutting helpers like `src/lib/utils.ts`, or a new subdirectory like `src/lib/supabase/` for a cohesive group).
- A shared ownership/role-check helper (currently duplicated across 3 files — see CONCERNS.md/ARCHITECTURE.md Anti-Patterns) would belong at `src/lib/auth.ts` or similar.

## Special Directories

**`.next/`:**
- Purpose: Next.js build output
- Generated: Yes
- Committed: No (standard `.gitignore` entry, excluded via `eslint.config.mjs` globalIgnores too)

**`node_modules/`:**
- Purpose: npm dependencies
- Generated: Yes
- Committed: No

**`.planning/`:**
- Purpose: GSD planning artifacts (this document lives at `.planning/codebase/STRUCTURE.md`)
- Generated: By GSD tooling
- Committed: Project-dependent

**`supabase/migrations/`:**
- Purpose: versioned schema history for the Supabase project
- Generated: Hand-written SQL (no `supabase db diff` tooling observed in `package.json`)
- Committed: Yes

---

*Structure analysis: 2026-08-06*
