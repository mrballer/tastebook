## Workflow Orchestration

### 1. Plan Mode Default
- Enter plan mode for ANY non-trivial task (3+ steps or architectural decisions)
- If something goes sideways, STOP and re-plan immediately – don't keep pushing
- Use plan mode for verification steps, not just building
- Write detailed specs upfront to reduce ambiguity

### 2. Subagent Strategy
- Use subagents liberally to keep main context window clean
- Offload research, exploration, and parallel analysis to subagents
- For complex problems, throw more compute at it via subagents
- One task per subagent for focused execution

### 3. Self-Improvement Loop
- After ANY correction from the user: update `tasks/lessons.md` with the pattern
- Write rules for yourself that prevent the same mistake
- Ruthlessly iterate on these lessons until mistake rate drops
- Review lessons at session start for relevant project

### 4. Verification Before Done
- Never mark a task complete without proving it works
- Diff behavior between main and your changes when relevant
- Ask yourself: "Would a staff engineer approve this?"
- Run tests, check logs, demonstrate correctness

### 5. Demand Elegance (Balanced)
- For non-trivial changes: pause and ask "is there a more elegant way?"
- If a fix feels hacky: "Knowing everything I know now, implement the elegant solution"
- Skip this for simple, obvious fixes – don't over-engineer
- Challenge your own work before presenting it

### 6. Autonomous Bug Fixing
- When given a bug report: just fix it. Don't ask for hand-holding
- Point at logs, errors, failing tests – then resolve them
- Zero context switching required from the user
- Go fix failing CI tests without being told how

## Task Management

1. **Plan First**: Write plan to `tasks/todo.md` with checkable items
2. **Verify Plan**: Check in before starting implementation
3. **Track Progress**: Mark items complete as you go
4. **Explain Changes**: High-level summary at each step
5. **Document Results**: Add review section to `tasks/todo.md`
6. **Capture Lessons**: Update `tasks/lessons.md` after corrections

## Core Principles

- **Simplicity First**: Make every change as simple as possible. Impact minimal code.
- **No Laziness**: Find root causes. No temporary fixes. Senior developer standards.
- **Minimal Impact**: Changes should only touch what's necessary. Avoid introducing bugs.

<!-- GSD:project-start source:PROJECT.md -->
## Project

**Tastebook**

Tastebook ist eine Web-Plattform, auf der Menschen ihr persönliches Restaurant-Bewertungsbuch führen — ihr eigenes "Tastebook" anlegen, selbst getestete Restaurants hinzufügen und mit eigenen Bewertungen versehen (ein bisschen wie "MySpace für Foodies"). Startpunkt und Aushängeschild ist das Tastebook eines privaten Restaurant-Testers mit über 400 getesteten Restaurants, das prominent auf der Startseite verlinkt ist.

**Core Value:** Das Tastebook des Kollegen — 400+ getestete Restaurants mit seinen persönlichen Bewertungen — ist öffentlich, schön anzusehen und durchsuchbar im Netz. Wenn alles andere scheitert, muss das funktionieren.

### Constraints

- **Tech stack**: Bestehenden Stack behalten (Next.js 16 / React 19 / Tailwind 4 / shadcn / Supabase) — Analyse vom 2026-08-06 ergab: Rewrite bringt keinen Mehrwert
- **Infrastruktur**: Neues Supabase-**Projekt** + neues Vercel-**Projekt** zwingend — die alten Projekte sind anderweitig belegt. Die **Accounts bleiben die bestehenden**: Supabase-Org HNLabs, Vercel-Team `hnl-abs` (HNLabs). Regel für die Zukunft: ein Account pro Dienst, ein Projekt pro Produkt — die Isolationsgrenze ist das Projekt, nicht der Account (korrigiert 2026-08-09)
- **Sequenzierung**: Halbe-Sterne-Umbau muss vor dem großen Import abgeschlossen sein — sonst doppelte Datenmigration der 400+ Datensätze
- **Import**: Einmaliger Vorgang über Spreadsheet/CSV — danach ausschließlich Online-Pflege durch den Kollegen
- **Abhängigkeit**: PowerPoint-Datei liegt noch nicht vor — Import-Phase kann geplant, aber erst nach Erhalt ausgeführt werden
<!-- GSD:project-end -->

<!-- GSD:stack-start source:codebase/STACK.md -->
## Technology Stack

## Languages
- TypeScript 5.9.3 (`typescript: ^5` in `package.json`) - All application code (`src/**/*.ts`, `src/**/*.tsx`)
- SQL (PostgreSQL/Supabase dialect) - Database schema, RLS policies, seed data in `supabase/migrations/001_initial_schema.sql`
- CSS (Tailwind CSS v4 syntax, `@theme`/`@custom-variant` directives) - `src/app/globals.css`
## Runtime
- Node.js — local dev machine reports v24.16.0; no `.nvmrc` or `package.json#engines` field pins a version. **Action for redeploy:** pin a Node version explicitly (Vercel default is fine, but no repo-level guarantee exists) — recommend Node 20 LTS or 22 LTS for Next.js 16 compatibility, matching whatever the new Vercel project uses by default.
- Deployment target: Vercel serverless/edge runtime (implied by `next.config.ts` defaults, `src/proxy.ts` Edge Middleware convention, and README's "Deploy on Vercel" boilerplate). No `vercel.json` present — all config is Next.js defaults.
- npm (lockfile `package-lock.json`, `lockfileVersion: 3`) - present and committed
- No `yarn.lock`, `pnpm-lock.yaml`, or `bun.lockb` found — npm is the canonical package manager
## Frameworks
- Next.js 16.1.6 - App Router (`src/app/`), Server Actions (`"use server"` in `src/app/login/actions.ts`, `src/app/signup/actions.ts`), Server Components (default), Edge Middleware via the new `proxy.ts` convention (`src/proxy.ts`, replaces the legacy `middleware.ts` file name)
- React 19.2.3 / React DOM 19.2.3 - UI runtime, Server Components + Client Components (`"use client"` directives in interactive components like `src/components/restaurant-form.tsx`)
- Tailwind CSS v4.2.1 (`tailwindcss: ^4`, `@tailwindcss/postcss: ^4`) - CSS-first config via `@theme inline` in `src/app/globals.css` (no `tailwind.config.js`/`.ts` file — v4 convention)
- shadcn 4.0.6 (the new `shadcn` CLI package, not `shadcn-ui`) - component scaffolding tool, config in `components.json` (style: `base-nova`, baseColor: `neutral`, cssVariables: true)
- `@base-ui/react` 1.3.0 - Base UI primitives (the shadcn "base-nova" style is built on Base UI, not Radix UI — this is a notable divergence from older shadcn projects)
- `tw-animate-css` 1.4.0 - Tailwind-compatible animation utilities, imported in `src/app/globals.css`
- `lucide-react` 0.577.0 - icon library (`iconLibrary: "lucide"` in `components.json`)
- `class-variance-authority` 0.7.1, `clsx` 2.1.1, `tailwind-merge` 3.5.0 - className composition utilities, consumed in `src/lib/utils.ts` and `src/components/ui/button-variants.ts`
- `cmdk` 1.1.1 - command palette primitive, backs `src/components/ui/command.tsx`
- None detected. No Jest/Vitest/Playwright config files, no `*.test.*`/`*.spec.*` files found in `src/`. No `test` script in `package.json`.
- ESLint 9.39.4 (flat config `eslint.config.mjs`) using `eslint-config-next` 16.1.6 (`core-web-vitals` + `typescript` rule sets)
- PostCSS via `@tailwindcss/postcss` plugin (`postcss.config.mjs`)
- TypeScript compiler in `noEmit` mode (type-checking only; Next.js handles transpilation) — `tsconfig.json`
## Key Dependencies
- `@supabase/supabase-js` 2.99.1 - Supabase JS client (database queries, auth, storage) — used throughout `src/lib/supabase/*.ts` and `src/components/restaurant-form.tsx`
- `@supabase/ssr` 0.9.0 - SSR-safe Supabase client/cookie bridge for Next.js App Router — powers `src/lib/supabase/client.ts` (browser), `src/lib/supabase/server.ts` (RSC/Server Actions), `src/lib/supabase/middleware.ts` (Edge middleware session refresh)
- None beyond Supabase — no queue, cache, or message broker dependencies present.
## Configuration
- No `.env*` files exist in the repository (correctly gitignored via `.env*` rule in `.gitignore`, with an explicit re-exclusion note "can opt-in for committing if needed"). Required variables must be sourced from a `.env.local` file (not committed) or the Vercel project's environment variable dashboard.
- **Required env vars (verified via `grep -rn process.env src/`):**
- `next.config.ts` - effectively empty (`const nextConfig: NextConfig = {}`), no custom `images.domains`/`remotePatterns`, no rewrites/redirects, no experimental flags configured. **Note:** since restaurant images are served from a public Supabase Storage bucket (see INTEGRATIONS.md) and the codebase doesn't use `next/image` for them (verify per-file if adding `next/image` later), no `images.remotePatterns` entry currently exists for the Supabase storage domain — will need to be added if `next/image` is introduced against the new Supabase project's storage URL.
- `tsconfig.json` - path alias `@/*` → `./src/*` (used everywhere, e.g. `@/lib/supabase/server`, `@/components/header`)
- `components.json` - shadcn CLI config; `tailwind.config: ""` (empty, consistent with Tailwind v4's CSS-first config with no JS config file)
## Platform Requirements
- Node.js (no pinned version — recommend Node 20+ for Next.js 16 support)
- npm for package management
- A Supabase project (URL + anon key) reachable from `localhost:3000` for `npm run dev` to function (auth and data calls will fail without it)
- Deployment target: Vercel (per README boilerplate and `proxy.ts` Edge Middleware convention, which is a Vercel/Next.js-native pattern). **The original Vercel account and Supabase project referenced by this codebase are no longer available; the project must be connected to a NEW Vercel project and a NEW Supabase project.** Concretely this requires:
<!-- GSD:stack-end -->

<!-- GSD:conventions-start source:CONVENTIONS.md -->
## Conventions

## Context
## Naming Patterns
- React components: `kebab-case.tsx`, one primary export per file — `src/components/restaurant-card.tsx`, `src/components/dashboard-search.tsx`, `src/components/admin-user-list.tsx`
- shadcn/ui primitives live under `src/components/ui/` using the same kebab-case pattern — `src/components/ui/dropdown-menu.tsx`, `src/components/ui/input-group.tsx`
- Route files follow Next.js App Router conventions exactly: `page.tsx`, `actions.ts`, `layout.tsx` inside folder-per-route segments — `src/app/dashboard/restaurant/[id]/edit/page.tsx`
- Dynamic segments use bracket folders: `src/app/[slug]/page.tsx`, `src/app/[slug]/restaurant/[id]/page.tsx`
- Server-only helper modules: lowercase, descriptive — `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, `src/lib/supabase/middleware.ts`, `src/lib/utils.ts`
- Type-only files: `src/types/database.ts`
- `camelCase` for all functions — `createClient()`, `handleSubmit()`, `toggleSelection()`, `uploadImage()`
- Event handlers prefixed `handle` — `handleSubmit`, `handleArchive`, `handleAddCuisine`, `handleSignOut` (`src/components/restaurant-form.tsx`)
- Server Actions are plain async functions with no special prefix, exported from `actions.ts` files or defined inline with `"use server"` — `login()` in `src/app/login/actions.ts`, `signup()` in `src/app/signup/actions.ts`, inline `create()` in `src/app/dashboard/page.tsx:313`
- `camelCase` throughout, including boolean state — `isEdit`, `isFavorite`, `isClosed`, `loading`, `hasFilters` (`src/components/restaurant-form.tsx`, `src/components/search-and-filter.tsx`)
- Destructured Supabase response fields keep DB `snake_case` as-is when read from query results (`r.rating_overall`, `tb.profiles.display_name`) since these map directly onto Postgres column names — do not convert to camelCase when consuming raw query rows
- Boolean props/state read naturally as questions: `is_favorite`, `is_closed`, `is_approved`, `canEdit`, `isOwner`, `isAdmin` (`src/app/[slug]/restaurant/[id]/page.tsx`)
- `PascalCase` for all types and interfaces — `RestaurantData`, `RestaurantFormProps`, `Category`, `UserProfile`, `RatingDisplayProps` (`src/components/restaurant-form.tsx`, `src/components/admin-user-list.tsx`, `src/components/rating-display.tsx`)
- Page-level props interfaces are consistently named `Props` (not component-prefixed) — `src/app/dashboard/page.tsx:20`, `src/app/[slug]/page.tsx:7`, `src/app/[slug]/restaurant/[id]/page.tsx:17`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:5`
- Generated Supabase schema types in `src/types/database.ts` use `Row` / `Insert` / `Update` sub-shapes per table, matching the standard `supabase gen types` output shape
- User-facing slugs are lowercase, hyphenated, generated via a shared sanitization pattern (`.toLowerCase().replace(/[^a-z0-9\s-]/g, "").replace(/\s+/g, "-").replace(/-+/g, "-").trim()`) — duplicated in `src/app/signup/actions.ts:9-14` and `src/app/signup/page.tsx:17-24` (`generateSlug`). When touching slug logic, keep both copies in sync or extract to `src/lib/utils.ts`.
## Code Style
- No Prettier config file present (`.prettierrc*` not found). Formatting is consistent by convention: 2-space indentation, double quotes for strings/JSX attributes, semicolons required, trailing commas in multi-line literals.
- Line length is soft-wrapped around ~80 chars in JSX attribute blocks (visually consistent with Prettier defaults even though no config enforces it).
- ESLint via flat config `eslint.config.mjs`, extending `eslint-config-next/core-web-vitals` and `eslint-config-next/typescript`. Run with `npm run lint`.
- No custom rules or overrides beyond re-declaring default ignores (`.next/**`, `out/**`, `build/**`, `next-env.d.ts`).
- `react-hooks/exhaustive-deps` is intentionally suppressed at 2 call sites for debounced search inputs, with an inline comment — `src/components/search-and-filter.tsx:168`, `src/components/dashboard-search.tsx:27`. Follow this pattern (explicit `// eslint-disable-next-line` + comment) rather than restructuring the effect, when adding similar debounce logic.
- `tsconfig.json` has `"strict": true`, but **27 explicit `any` usages** exist across `src/`, concentrated in page components that map raw Supabase query results — e.g. `tb.map((tb: any) => ...)` in `src/app/page.tsx:36`, `r.restaurant_cuisines?.map((rc: any) => ...)` in `src/app/dashboard/page.tsx:204` and `src/app/[slug]/page.tsx:64-73`, `catch (err: any)` in `src/components/restaurant-form.tsx:288`.
- Root cause: `createClient()` in `src/lib/supabase/client.ts` and `src/lib/supabase/server.ts` call `createBrowserClient()` / `createServerClient()` **without the `Database` generic**, even though `src/types/database.ts` defines a complete `Database` type. This means every `supabase.from(...)` call returns untyped/`any`-inferred rows, forcing manual `any` annotations downstream.
- **Do not silently perpetuate this.** When touching a file with `any` in a Supabase-derived map/filter callback, prefer fixing at the source (`createClient<Database>(...)`) if scope allows; otherwise keep the existing local `any` pattern rather than introducing a third typing style.
- `catch (err: any)` is used for error normalization in `src/components/restaurant-form.tsx:288` — acceptable for catch blocks pre-TS 4.4-narrowing conventions, but prefer `catch (err) { const message = err instanceof Error ? err.message : "..." }` in new code.
## Import Organization
- Single alias configured in `tsconfig.json`: `"@/*": ["./src/*"]`. All internal imports use this — relative imports (`../../`) are not used anywhere observed in `src/`.
- `components.json` (shadcn config) declares additional aliases (`@/components`, `@/lib`, `@/hooks`, `@/ui`) for the CLI generator, but only `@/*` exists in `tsconfig.json`; `@/hooks` has no corresponding directory yet (no `src/hooks/` exists).
## Error Handling
- Pattern: destructure `{ data, error }` from the Supabase call, return `{ error: error.message }` early on failure, otherwise return `{ success: true }` — see `src/app/login/actions.ts:11-20`, `src/app/signup/actions.ts:31-46`.
- No thrown exceptions in Server Actions; errors are always returned as plain objects for the client to render. Follow this return-object pattern for any new Server Action rather than throwing.
- Pattern: `try { ... } catch (err: any) { setError(err.message || "Ein Fehler ist aufgetreten."); setLoading(false); }` — `src/components/restaurant-form.tsx:187-292` (`handleSubmit`).
- Simpler mutations (e.g. `approveUser`, `toggleAdmin` in `src/components/admin-user-list.tsx:25-37`, `handleArchive` in `src/components/restaurant-form.tsx:294-303`) **do not check the returned `error`** from Supabase calls at all — the `{ error }` result is destructured but never inspected, so failures fail silently and the UI just calls `router.refresh()`. This is an existing gap, not a pattern to copy for new mutations that need user-visible failure feedback.
- No explicit error handling for failed Supabase queries — `const { data } = await supabase.from(...)` discards `error` entirely (e.g. every page in `src/app/`). Missing/null data is handled via fallback empty arrays (`restaurants || []`) or `notFound()` / `redirect()` guards, not via error inspection.
- Guard pattern for auth/authorization is consistent: fetch user → `if (!user) redirect("/login")` → fetch profile/ownership → `if (!authorized) redirect(...)` or `notFound()`. See `src/app/admin/page.tsx:5-19`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:9-44`.
## Logging
- Effectively no logging in the codebase. One stray `console.log("[LOGIN CLIENT] Result:", ...)` debug statement remains in `src/app/login/page.tsx:19` — this appears to be leftover debugging code, not an established pattern. Do not use `console.log` as a logging mechanism for new code; if diagnostic output is genuinely needed, remove it before considering a change complete.
## Language / Localization
- All user-facing UI strings (labels, buttons, headings, empty states, error messages) are written in **German**, hardcoded directly in JSX — there is no i18n library, no translation files, no `next-intl`/`next-i18next` setup. Example: `"Meine Restaurants"`, `"Wird gespeichert..."`, `"Noch keine Tastebooks vorhanden."` throughout `src/app/**/page.tsx` and `src/components/*.tsx`.
- Code identifiers (variables, functions, types, DB columns) are in **English**. Keep this split — English for code, German for UI copy — consistent in new code; do not introduce German identifiers or English UI strings.
- Locale-aware date formatting uses `.toLocaleDateString("de-DE")` explicitly wherever dates are displayed — `src/app/dashboard/page.tsx:246`, `src/components/admin-user-list.tsx:60`, `src/app/[slug]/restaurant/[id]/page.tsx:190-192`. Use the same explicit `"de-DE"` locale argument for any new date display rather than relying on default locale.
## Comments
- Section-divider comments inside JSX to label logical UI blocks — `{/* Hero */}`, `{/* Quick Stats */}`, `{/* Archived */}` (`src/app/dashboard/page.tsx`), `{/* Ratings */}`, `{/* Cuisines */}` (`src/components/restaurant-form.tsx`). This is the dominant comment style in the codebase — use it when adding new JSX sections to a page/component for scanability.
- Short inline comments explaining non-obvious business logic or Supabase query limitations, e.g. `// Client-side filter for cuisine/style (join table filtering not easily done via Supabase query)` (`src/app/[slug]/page.tsx:61`), `// Get or create tastebook` (`src/app/dashboard/page.tsx:45`).
- No JSDoc/TSDoc comments anywhere in the codebase — no `/** ... */` function documentation observed.
## Function Design
## Module Design
## Styling Conventions (Tailwind v4)
- Utility classes only, no CSS modules or styled-components. Class ordering is not enforced by a Prettier Tailwind plugin (none configured) but generally follows layout → spacing → sizing → color → state-variant grouping by convention.
- Custom design tokens referenced via CSS variables inline in class names — `text-[var(--gold)]`, `bg-[var(--gold)]/10`, defined in `src/app/globals.css`. Use the same `var(--gold)` token (not a hardcoded hex) for brand-accent color anywhere new gold accents are needed.
- Conditional/dynamic classes are built with template literals and ternaries directly in `className`, not with the `cn()` helper, in several places — e.g. `` className={`text-xl transition-all hover:scale-110 ${n <= (hover || value) ? "opacity-100" : "opacity-20"}`} `` (`src/components/restaurant-form.tsx:74-76`). The `cn()` helper (`src/lib/utils.ts`, wraps `clsx` + `tailwind-merge`) is used consistently inside `src/components/ui/*` primitives for merging a `className` prop with internal defaults, but is not used in app-level template-literal conditionals. Prefer `cn()` over raw template literals when merging an external `className` prop with conditional internal classes; either is acceptable for purely-internal conditional styling.
- shadcn components follow `class-variance-authority` (`cva`) for variant definitions, kept in a sibling `-variants.ts` file for the `Button` component specifically (see Module Design above); other UI primitives (`Card`, `Badge`, etc.) inline their variant logic directly in the component file.
<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->
## Architecture

## System Overview
```text
```
## Component Responsibilities
| Component | Responsibility | File |
|-----------|----------------|------|
| Middleware (proxy) | Refresh Supabase session cookies on every request | `src/proxy.ts`, `src/lib/supabase/middleware.ts` |
| Server Supabase client | Cookie-aware client for Server Components / Server Actions (reads + rare writes) | `src/lib/supabase/server.ts` |
| Browser Supabase client | Client for `"use client"` components; performs almost all writes (insert/update/delete) directly against Postgres via RLS | `src/lib/supabase/client.ts` |
| Root layout | Wraps every route with `Header` and a centered `<main>` container; sets German locale (`lang="de"`) and font | `src/app/layout.tsx` |
| Public tastebook grid | Lists all tastebooks (one per approved owner) | `src/app/page.tsx` |
| Public tastebook page | Lists a single owner's restaurants with search/filter | `src/app/[slug]/page.tsx` |
| Public restaurant detail | Shows one restaurant; computes `isOwner`/`isAdmin` for conditional Edit link | `src/app/[slug]/restaurant/[id]/page.tsx` |
| Owner dashboard | Auth-gated restaurant list/stats for the logged-in owner; also defines the inline `CreateTastebookButton` server action | `src/app/dashboard/page.tsx` |
| Restaurant create/edit pages | Fetch categories server-side, delegate the actual form + all mutations to `RestaurantForm` | `src/app/dashboard/restaurant/new/page.tsx`, `src/app/dashboard/restaurant/[id]/edit/page.tsx` |
| Admin panel | Lists all profiles; approve/promote actions delegated to `AdminUserList` | `src/app/admin/page.tsx` |
| Auth pages + actions | Client forms (`"use client"`) call server actions for `signInWithPassword`/`signUp` only | `src/app/login/page.tsx` + `src/app/login/actions.ts`, `src/app/signup/page.tsx` + `src/app/signup/actions.ts` |
| Restaurant form | Client component owning all restaurant CRUD, image upload, and join-table (cuisine/style/tag) sync logic | `src/components/restaurant-form.tsx` |
| Admin user list | Client component; approve/toggle-admin mutations directly via browser Supabase client | `src/components/admin-user-list.tsx` |
| Header/nav | Client component; fetches current user + profile client-side via `useEffect`, renders auth-aware nav and sign-out | `src/components/header.tsx` |
| Search/filter (public) | Client component; derives filter pill counts from server-fetched restaurant list, drives URL search params | `src/components/search-and-filter.tsx` |
| Search (dashboard) | Simpler debounced search box, also URL-param driven | `src/components/dashboard-search.tsx` |
| Restaurant card | Presentational card, links to detail page | `src/components/restaurant-card.tsx` |
| Rating display | Presentational emoji-star rating primitives (`RatingDisplay`, `OverallRating`, `SubRatings`) | `src/components/rating-display.tsx` |
| shadcn/base-ui primitives | Generic UI building blocks (Button, Card, Dialog, Select, etc.) | `src/components/ui/*.tsx` |
| Database types | Hand-maintained TypeScript mirror of the Postgres schema | `src/types/database.ts` |
## Pattern Overview
- No repository/service/DAO layer — Supabase queries (`.from(...).select(...)`) are written inline in page components and client components.
- Authorization is enforced almost exclusively by Postgres RLS policies (`supabase/migrations/001_initial_schema.sql`), not by application code. App-level `redirect()`/`notFound()` checks are UX guards, not security boundaries.
- Two distinct data-access paths per Next.js 16 convention: Server Components/Server Actions use `src/lib/supabase/server.ts` (cookie-based, SSR-safe); Client Components use `src/lib/supabase/client.ts` (browser client). Both wrap `@supabase/ssr`.
- Server Actions (`"use server"`) are used narrowly — only for `login`/`signup` (`src/app/login/actions.ts`, `src/app/signup/actions.ts`) and one inline action (`CreateTastebookButton` in `src/app/dashboard/page.tsx`). All other mutations (restaurant CRUD, image upload, join-table sync, admin approve/promote) happen client-side through the browser Supabase client and `router.refresh()`.
- No global client-side state management (no Redux/Zustand/Context providers for app data). Each component fetches what it needs; `Header` re-fetches the user/profile itself via `useEffect` on every mount.
- URL search params (`useRouter`/`usePathname` + `URLSearchParams`) are the state container for search/filter UI on both `/[slug]` and `/dashboard`, enabling server-rendered filtered results.
- Types are hand-written to mirror the SQL schema (`src/types/database.ts`) rather than generated by the Supabase CLI; query results are frequently cast to `any` in page components (e.g. `tastebooks.map((tb: any) => ...)`).
## Layers
- Purpose: keep Supabase auth cookies fresh on every request
- Location: `src/proxy.ts` (Next.js 16 middleware entry point, replaces the old `middleware.ts` convention), `src/lib/supabase/middleware.ts` (`updateSession`)
- Contains: cookie get/set glue between `NextRequest`/`NextResponse` and `createServerClient`
- Depends on: `@supabase/ssr`
- Used by: every request matching the `config.matcher` in `src/proxy.ts` (excludes `_next/static`, `_next/image`, `favicon.ico`, and static image extensions)
- Purpose: fetch data for a route and render the initial HTML; perform ownership/role checks for redirect/notFound decisions
- Location: `src/app/**/page.tsx`
- Contains: async page components, inline Supabase queries with joined selects, occasional inline Server Actions
- Depends on: `src/lib/supabase/server.ts`, `src/components/*`
- Used by: Next.js router (file-based routing)
- Purpose: interactivity — forms, mutations, filters, navigation state, auth state display
- Location: files starting with `"use client"` in `src/app/**` and all of `src/components/*.tsx` (except `src/components/ui/*` which are mixed)
- Contains: React state/hooks, direct Supabase browser-client calls, `next/navigation` router pushes
- Depends on: `src/lib/supabase/client.ts`, `src/components/ui/*`
- Used by: Server Components (rendered as children) and directly by route `page.tsx` files (`login/page.tsx`, `signup/page.tsx` are themselves client components)
- Purpose: shadcn/base-ui-derived design system building blocks
- Location: `src/components/ui/*.tsx`
- Contains: Button, Card, Dialog, Select, Sheet, Tabs, Input, etc. Variant definitions are split into separate `*-variants.ts` files (e.g. `button-variants.ts`) so `cva()` config can be imported into both server- and client-rendered contexts without pulling `"use client"` into consumers that only need the class-name function.
- Depends on: `class-variance-authority`, `@base-ui/react`, `tailwind-merge`, `clsx` (via `src/lib/utils.ts`'s `cn()`)
- Used by: everything in `src/app` and `src/components`
- Purpose: construct a correctly-configured Supabase client for the current execution context
- Location: `src/lib/supabase/server.ts` (Server Components/Actions, uses `next/headers` cookies), `src/lib/supabase/client.ts` (browser, uses `createBrowserClient`)
- Contains: two ~10-line factory functions, no query abstraction
- Depends on: `@supabase/ssr`, `process.env.NEXT_PUBLIC_SUPABASE_URL`/`NEXT_PUBLIC_SUPABASE_ANON_KEY`
- Used by: every page and every client component that touches data
- Purpose: schema, constraints, triggers, and Row Level Security — the actual security boundary
- Location: `supabase/migrations/001_initial_schema.sql`
- Contains: tables (`profiles`, `tastebooks`, `restaurants`, `cuisine_categories`, `style_categories`, `tags`, and three restaurant-to-category join tables), `handle_updated_at()` trigger, `handle_new_user()` trigger (auto-creates a `profiles` row with `role='viewer'` on Supabase Auth signup), full-text search column (`fts`, German config), and RLS policies for every table plus the `restaurant-images` storage bucket
- Depends on: nothing (source of truth)
- Used by: both Supabase client paths above
## Data Flow
### Primary Request Path (public tastebook page)
### Restaurant Create/Edit (client-driven mutation path)
- No app-wide state store. Component-local `useState` everywhere. Cross-navigation "state" is either re-fetched server-side (via `router.refresh()`) or encoded in the URL (`?q=`, `?rating=`, `?cuisine=`, `?style=`, `?favorite=`).
- `Header` (`src/components/header.tsx`) independently re-fetches `auth.getUser()` and the `profiles` row on every mount via `useEffect`, so auth/profile state is not shared/cached across components — each consumer (Header, page Server Components) fetches its own copy.
## Key Abstractions
- Purpose: produce a context-correct Supabase client (cookies vs. browser storage)
- Examples: `src/lib/supabase/server.ts` (`createClient()`, async, cookie-based), `src/lib/supabase/client.ts` (`createClient()`, sync, browser-based)
- Pattern: both export a same-named `createClient` function; callers must import the correct one for their execution context (Server Component/Action vs. Client Component). There is no shared interface enforcing this — it's a naming convention only.
- Purpose: render 1-5 emoji-star ratings consistently
- Examples: `RatingDisplay`, `OverallRating`, `SubRatings` in `src/components/rating-display.tsx`
- Pattern: single low-level `RatingDisplay` component parameterized by `emoji`, wrapped by two semantic components (`OverallRating` uses ⭐, `SubRatings` renders a fixed 2x2 grid of cuisine/service/ambiance/price using 🍽️/💁/🕯️/💶)
- Purpose: keep search/filter state in the URL so Server Components can render filtered results without client-side data fetching
- Examples: `src/components/search-and-filter.tsx` (public page, richer: rating/favorite/cuisine/style pills with debounced search), `src/components/dashboard-search.tsx` (dashboard, simple debounced `?q=`)
- Pattern: local `useState` mirrors the URL param, a 300ms-debounced `useEffect` calls `router.push()` with a rebuilt `URLSearchParams`; filter pill counts are computed client-side from the already-fetched (unfiltered by these dimensions) restaurant list passed as a prop
- Purpose: decide whether the current user may edit a resource
- Examples: `src/app/dashboard/restaurant/[id]/edit/page.tsx:39-44`, `src/app/[slug]/restaurant/[id]/page.tsx:44-56`, `src/app/admin/page.tsx:19`
- Pattern: fetch `auth.getUser()`, fetch the `profiles.role` for that user, compare `owner_id === user.id || role === 'admin'`. This check is duplicated in at least 3 files rather than extracted into a shared helper — see CONCERNS.md for duplication risk.
## Entry Points
- Location: `src/app/layout.tsx`
- Triggers: wraps every route
- Responsibilities: loads Inter font, sets `<html lang="de">`, renders `Header` + centered `<main className="mx-auto max-w-6xl px-4 py-8">`, defines page `metadata` (German title/description)
- Location: `src/proxy.ts`
- Triggers: every request except static assets (see `config.matcher`)
- Responsibilities: session cookie refresh only; does not implement route protection/redirects itself (auth gating happens per-page via `redirect()` calls in Server Components)
- Location: `src/app/page.tsx`
- Triggers: root URL
- Responsibilities: lists all tastebooks (joined `profiles` + restaurant count) as entry cards into each owner's public page
- Location: `src/app/[slug]/page.tsx`
- Triggers: any `/{slug}` not matching another top-level route
- Responsibilities: resolves owner by slug, lists their restaurants with search/filter/KPIs
- Location: `src/app/[slug]/restaurant/[id]/page.tsx`
- Triggers: restaurant card click from `/[slug]`
- Responsibilities: full restaurant detail, conditional Edit link for owner/admin
- Location: `src/app/dashboard/page.tsx`
- Triggers: authenticated navigation (Header menu, post-login redirect)
- Responsibilities: owner's own restaurant management, tastebook creation, approval-gate messaging for unapproved users
- Location: `src/app/admin/page.tsx`
- Triggers: authenticated navigation, admin-role only
- Responsibilities: list/approve pending users, toggle admin role
- Location: `src/app/login/page.tsx` + `src/app/login/actions.ts`; `src/app/signup/page.tsx` + `src/app/signup/actions.ts`
- Triggers: unauthenticated nav links, redirect targets
- Responsibilities: credential collection (client component) → Server Action calls `supabase.auth.signInWithPassword`/`signUp` → client does a **full page navigation** (`window.location.href = "/dashboard"`) rather than `router.push`, explicitly to ensure cookies set by the Server Action are applied (`src/app/login/page.tsx:25` comment)
## Architectural Constraints
- **Threading:** Standard Next.js server — no custom worker threads or background jobs. All work is request-scoped.
- **Global state:** No module-level singletons holding request data. `src/lib/supabase/*.ts` factory functions create a fresh client per call; no client is cached/memoized across requests.
- **Circular imports:** None observed. Import graph is one-directional: `app/**` → `components/**` → `components/ui/**` → `lib/**`.
- **RLS as sole authorization boundary:** Nearly every write (restaurant CRUD, category sync, admin approve/promote) happens directly from the browser via the anon Supabase key. Application-layer checks (`redirect()`, conditional rendering of Edit buttons) are UX-only; the actual enforcement is 100% in `supabase/migrations/001_initial_schema.sql` RLS policies. Any new mutation added client-side is only as safe as its RLS policy — there is no server-side validation layer to fall back on.
- **No transactions for multi-step writes:** `RestaurantForm.handleSubmit` (`src/components/restaurant-form.tsx:187-292`) performs insert/update of `restaurants`, then image upload, then delete+insert on 3 join tables as separate un-transacted network calls. A failure partway through leaves inconsistent state (see CONCERNS.md).
## Anti-Patterns
### Client-side-only mutation path for privileged actions
### Duplicated ownership/role-check logic
### Untyped/`any`-cast Supabase query results
## Error Handling
- Server Components: `const { data } = await supabase.from(...)...` then `if (!data) return notFound()` / `redirect(...)` — no distinction between "not found" and "query failed."
- Client mutations: `try { ... } catch (err: any) { setError(err.message || "Ein Fehler ist aufgetreten."); }` (German fallback message) — see `src/components/restaurant-form.tsx:288-291`.
- Some client mutations (`admin-user-list.tsx` approve/toggle, `restaurant-form.tsx` archive/uploadImage) don't check the returned `error` at all and silently no-op on failure.
## Cross-Cutting Concerns
<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->
## Project Skills

No project skills found. Add skills to any of: `.claude/skills/`, `.agents/skills/`, `.cursor/skills/`, `.github/skills/`, or `.codex/skills/` with a `SKILL.md` index file.
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->
## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:
- `/gsd-quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd-debug` for investigation and bug fixing
- `/gsd-execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->
## Developer Profile

> Profile not yet configured. Run `/gsd-profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->
