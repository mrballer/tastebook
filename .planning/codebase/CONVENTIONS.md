# Coding Conventions

**Analysis Date:** 2026-08-06

## Context

Tastebook is a Next.js 16 (App Router) + TypeScript + Tailwind v4 + shadcn/Base-UI app, ~4,675 lines across 42 files in `src/`. There is no dedicated style guide, no Prettier config, and no CI lint gate found in the repo — conventions below are inferred from consistent patterns across the existing code, not from documented rules. Treat this file as the de facto style guide until the team writes one down.

## Naming Patterns

**Files:**
- React components: `kebab-case.tsx`, one primary export per file — `src/components/restaurant-card.tsx`, `src/components/dashboard-search.tsx`, `src/components/admin-user-list.tsx`
- shadcn/ui primitives live under `src/components/ui/` using the same kebab-case pattern — `src/components/ui/dropdown-menu.tsx`, `src/components/ui/input-group.tsx`
- Route files follow Next.js App Router conventions exactly: `page.tsx`, `actions.ts`, `layout.tsx` inside folder-per-route segments — `src/app/dashboard/restaurant/[id]/edit/page.tsx`
- Dynamic segments use bracket folders: `src/app/[slug]/page.tsx`, `src/app/[slug]/restaurant/[id]/page.tsx`
- Server-only helper modules: lowercase, descriptive — `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, `src/lib/supabase/middleware.ts`, `src/lib/utils.ts`
- Type-only files: `src/types/database.ts`

**Functions:**
- `camelCase` for all functions — `createClient()`, `handleSubmit()`, `toggleSelection()`, `uploadImage()`
- Event handlers prefixed `handle` — `handleSubmit`, `handleArchive`, `handleAddCuisine`, `handleSignOut` (`src/components/restaurant-form.tsx`)
- Server Actions are plain async functions with no special prefix, exported from `actions.ts` files or defined inline with `"use server"` — `login()` in `src/app/login/actions.ts`, `signup()` in `src/app/signup/actions.ts`, inline `create()` in `src/app/dashboard/page.tsx:313`

**Variables:**
- `camelCase` throughout, including boolean state — `isEdit`, `isFavorite`, `isClosed`, `loading`, `hasFilters` (`src/components/restaurant-form.tsx`, `src/components/search-and-filter.tsx`)
- Destructured Supabase response fields keep DB `snake_case` as-is when read from query results (`r.rating_overall`, `tb.profiles.display_name`) since these map directly onto Postgres column names — do not convert to camelCase when consuming raw query rows
- Boolean props/state read naturally as questions: `is_favorite`, `is_closed`, `is_approved`, `canEdit`, `isOwner`, `isAdmin` (`src/app/[slug]/restaurant/[id]/page.tsx`)

**Types/Interfaces:**
- `PascalCase` for all types and interfaces — `RestaurantData`, `RestaurantFormProps`, `Category`, `UserProfile`, `RatingDisplayProps` (`src/components/restaurant-form.tsx`, `src/components/admin-user-list.tsx`, `src/components/rating-display.tsx`)
- Page-level props interfaces are consistently named `Props` (not component-prefixed) — `src/app/dashboard/page.tsx:20`, `src/app/[slug]/page.tsx:7`, `src/app/[slug]/restaurant/[id]/page.tsx:17`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:5`
- Generated Supabase schema types in `src/types/database.ts` use `Row` / `Insert` / `Update` sub-shapes per table, matching the standard `supabase gen types` output shape

**Route/URL slugs:**
- User-facing slugs are lowercase, hyphenated, generated via a shared sanitization pattern (`.toLowerCase().replace(/[^a-z0-9\s-]/g, "").replace(/\s+/g, "-").replace(/-+/g, "-").trim()`) — duplicated in `src/app/signup/actions.ts:9-14` and `src/app/signup/page.tsx:17-24` (`generateSlug`). When touching slug logic, keep both copies in sync or extract to `src/lib/utils.ts`.

## Code Style

**Formatting:**
- No Prettier config file present (`.prettierrc*` not found). Formatting is consistent by convention: 2-space indentation, double quotes for strings/JSX attributes, semicolons required, trailing commas in multi-line literals.
- Line length is soft-wrapped around ~80 chars in JSX attribute blocks (visually consistent with Prettier defaults even though no config enforces it).

**Linting:**
- ESLint via flat config `eslint.config.mjs`, extending `eslint-config-next/core-web-vitals` and `eslint-config-next/typescript`. Run with `npm run lint`.
- No custom rules or overrides beyond re-declaring default ignores (`.next/**`, `out/**`, `build/**`, `next-env.d.ts`).
- `react-hooks/exhaustive-deps` is intentionally suppressed at 2 call sites for debounced search inputs, with an inline comment — `src/components/search-and-filter.tsx:168`, `src/components/dashboard-search.tsx:27`. Follow this pattern (explicit `// eslint-disable-next-line` + comment) rather than restructuring the effect, when adding similar debounce logic.

**TypeScript strictness gap — `any` usage:**
- `tsconfig.json` has `"strict": true`, but **27 explicit `any` usages** exist across `src/`, concentrated in page components that map raw Supabase query results — e.g. `tb.map((tb: any) => ...)` in `src/app/page.tsx:36`, `r.restaurant_cuisines?.map((rc: any) => ...)` in `src/app/dashboard/page.tsx:204` and `src/app/[slug]/page.tsx:64-73`, `catch (err: any)` in `src/components/restaurant-form.tsx:288`.
- Root cause: `createClient()` in `src/lib/supabase/client.ts` and `src/lib/supabase/server.ts` call `createBrowserClient()` / `createServerClient()` **without the `Database` generic**, even though `src/types/database.ts` defines a complete `Database` type. This means every `supabase.from(...)` call returns untyped/`any`-inferred rows, forcing manual `any` annotations downstream.
- **Do not silently perpetuate this.** When touching a file with `any` in a Supabase-derived map/filter callback, prefer fixing at the source (`createClient<Database>(...)`) if scope allows; otherwise keep the existing local `any` pattern rather than introducing a third typing style.
- `catch (err: any)` is used for error normalization in `src/components/restaurant-form.tsx:288` — acceptable for catch blocks pre-TS 4.4-narrowing conventions, but prefer `catch (err) { const message = err instanceof Error ? err.message : "..." }` in new code.

## Import Organization

**Order (observed, not enforced by tooling):**
1. External framework/library imports — `next/navigation`, `next/link`, `react` hooks
2. Internal absolute imports via `@/*` alias — `@/lib/supabase/server`, `@/components/ui/card`
3. Icon imports from `lucide-react`, typically last among non-relative imports
4. Type-only imports use explicit `type` keyword — `import type { User } from "@supabase/supabase-js"` (`src/components/header.tsx:16`), `import { type NextRequest } from "next/server"` (`src/proxy.ts:1`)

Example (`src/app/dashboard/page.tsx:1-18`):
```ts
import { redirect } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Button } from "@/components/ui/button";
import { buttonVariants } from "@/components/ui/button-variants";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { OverallRating } from "@/components/rating-display";
import { DashboardSearch } from "@/components/dashboard-search";
import { Plus, Edit, Eye, Heart, UtensilsCrossed, Star, Archive } from "lucide-react";
```

**Path Aliases:**
- Single alias configured in `tsconfig.json`: `"@/*": ["./src/*"]`. All internal imports use this — relative imports (`../../`) are not used anywhere observed in `src/`.
- `components.json` (shadcn config) declares additional aliases (`@/components`, `@/lib`, `@/hooks`, `@/ui`) for the CLI generator, but only `@/*` exists in `tsconfig.json`; `@/hooks` has no corresponding directory yet (no `src/hooks/` exists).

## Error Handling

**Server Actions (`"use server"` functions):**
- Pattern: destructure `{ data, error }` from the Supabase call, return `{ error: error.message }` early on failure, otherwise return `{ success: true }` — see `src/app/login/actions.ts:11-20`, `src/app/signup/actions.ts:31-46`.
- No thrown exceptions in Server Actions; errors are always returned as plain objects for the client to render. Follow this return-object pattern for any new Server Action rather than throwing.

**Client components calling Supabase directly:**
- Pattern: `try { ... } catch (err: any) { setError(err.message || "Ein Fehler ist aufgetreten."); setLoading(false); }` — `src/components/restaurant-form.tsx:187-292` (`handleSubmit`).
- Simpler mutations (e.g. `approveUser`, `toggleAdmin` in `src/components/admin-user-list.tsx:25-37`, `handleArchive` in `src/components/restaurant-form.tsx:294-303`) **do not check the returned `error`** from Supabase calls at all — the `{ error }` result is destructured but never inspected, so failures fail silently and the UI just calls `router.refresh()`. This is an existing gap, not a pattern to copy for new mutations that need user-visible failure feedback.

**Server Components (page-level data fetching):**
- No explicit error handling for failed Supabase queries — `const { data } = await supabase.from(...)` discards `error` entirely (e.g. every page in `src/app/`). Missing/null data is handled via fallback empty arrays (`restaurants || []`) or `notFound()` / `redirect()` guards, not via error inspection.
- Guard pattern for auth/authorization is consistent: fetch user → `if (!user) redirect("/login")` → fetch profile/ownership → `if (!authorized) redirect(...)` or `notFound()`. See `src/app/admin/page.tsx:5-19`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:9-44`.

**User-facing error messages are in German**, matching the rest of the UI copy — `"Bitte einen gültigen Slug eingeben."`, `"Dieser Slug ist bereits vergeben."` (`src/app/signup/actions.ts`), `"Ein Fehler ist aufgetreten."` (`src/components/restaurant-form.tsx:289`). Keep new user-facing error strings in German for consistency; do not mix English error text into the UI layer.

## Logging

**Framework:** None (no logging library, no server-side structured logging).

**Patterns:**
- Effectively no logging in the codebase. One stray `console.log("[LOGIN CLIENT] Result:", ...)` debug statement remains in `src/app/login/page.tsx:19` — this appears to be leftover debugging code, not an established pattern. Do not use `console.log` as a logging mechanism for new code; if diagnostic output is genuinely needed, remove it before considering a change complete.

## Language / Localization

- All user-facing UI strings (labels, buttons, headings, empty states, error messages) are written in **German**, hardcoded directly in JSX — there is no i18n library, no translation files, no `next-intl`/`next-i18next` setup. Example: `"Meine Restaurants"`, `"Wird gespeichert..."`, `"Noch keine Tastebooks vorhanden."` throughout `src/app/**/page.tsx` and `src/components/*.tsx`.
- Code identifiers (variables, functions, types, DB columns) are in **English**. Keep this split — English for code, German for UI copy — consistent in new code; do not introduce German identifiers or English UI strings.
- Locale-aware date formatting uses `.toLocaleDateString("de-DE")` explicitly wherever dates are displayed — `src/app/dashboard/page.tsx:246`, `src/components/admin-user-list.tsx:60`, `src/app/[slug]/restaurant/[id]/page.tsx:190-192`. Use the same explicit `"de-DE"` locale argument for any new date display rather than relying on default locale.

## Comments

**When to Comment:**
- Section-divider comments inside JSX to label logical UI blocks — `{/* Hero */}`, `{/* Quick Stats */}`, `{/* Archived */}` (`src/app/dashboard/page.tsx`), `{/* Ratings */}`, `{/* Cuisines */}` (`src/components/restaurant-form.tsx`). This is the dominant comment style in the codebase — use it when adding new JSX sections to a page/component for scanability.
- Short inline comments explaining non-obvious business logic or Supabase query limitations, e.g. `// Client-side filter for cuisine/style (join table filtering not easily done via Supabase query)` (`src/app/[slug]/page.tsx:61`), `// Get or create tastebook` (`src/app/dashboard/page.tsx:45`).
- No JSDoc/TSDoc comments anywhere in the codebase — no `/** ... */` function documentation observed.

## Function Design

**Size:** Page components (`page.tsx`) are large and monolithic by convention — data fetching, filtering, and full JSX render logic live in a single default-exported async function (150-300+ lines), e.g. `src/app/dashboard/page.tsx` (329 lines, one main function + one small helper), `src/app/[slug]/page.tsx` (179 lines, one function). This is the established pattern for Server Component pages in this codebase; do not assume small/composed functions are expected there.

**Extraction pattern:** Small presentational sub-components are defined inline in the same file as private (non-exported) function declarations directly above/below the main exported component, rather than extracted to separate files, when they're only used in that one place — `RatingInput` in `src/components/restaurant-form.tsx:50-87`, `FilterPill` and `ScrollableRow` in `src/components/search-and-filter.tsx:16-115`, `CreateTastebookButton` in `src/app/dashboard/page.tsx:306-328`. Only promote a sub-component to its own file once it's reused across multiple parent files (see `src/components/rating-display.tsx`, which exports 3 related components used by 4+ callers).

**Parameters:** React components take a single destructured props object typed by an adjacent `interface` or inline type — never positional parameters. Non-component helper functions (`toggleSelection`, `applyParams`) also take explicit typed parameters, no implicit `any`.

**Return Values:** Server Actions return a plain discriminated-ish object (`{ error: string } | { success: true }`) rather than throwing — consumed with optional chaining (`result?.error`, `result?.success`) on the client. Async data-fetch helpers inside components return typed values directly (e.g. `uploadImage(): Promise<string | null>` in `src/components/restaurant-form.tsx:168`).

## Module Design

**Exports:** Named exports are the convention for components and utilities (`export function Button`, `export function RestaurantCard`) — no default exports except for Next.js page/layout files, which Next.js requires to be default exports (`export default async function DashboardPage`).

**Barrel Files:** Not used. Every import references the specific source file directly (e.g. `@/components/ui/card`, `@/components/ui/badge`) rather than an `index.ts` re-export barrel. `src/components/ui/button.tsx` re-exports `buttonVariants` from the separate `src/components/ui/button-variants.ts` module (kept separate specifically so the `cva` variant config can be imported into non-`"use client"` files without pulling in the Base-UI client component) — follow this split-file pattern (`component.tsx` + `component-variants.ts`) for any new shadcn-style component that needs its variants consumed by Server Components.

**Client/Server boundary:** Every file that uses hooks, browser APIs, or interactivity starts with `"use client"` as the first line (21 files). Files invoked as Server Actions start with `"use server"` (3 files: `src/app/login/actions.ts`, `src/app/signup/actions.ts`, and the inline action in `src/app/dashboard/page.tsx:314`). Default (no directive) files are Server Components — this is the majority of `page.tsx` files. When adding a new component, default to no directive (Server Component) unless it needs `useState`/`useEffect`/event handlers/browser APIs.

## Styling Conventions (Tailwind v4)

- Utility classes only, no CSS modules or styled-components. Class ordering is not enforced by a Prettier Tailwind plugin (none configured) but generally follows layout → spacing → sizing → color → state-variant grouping by convention.
- Custom design tokens referenced via CSS variables inline in class names — `text-[var(--gold)]`, `bg-[var(--gold)]/10`, defined in `src/app/globals.css`. Use the same `var(--gold)` token (not a hardcoded hex) for brand-accent color anywhere new gold accents are needed.
- Conditional/dynamic classes are built with template literals and ternaries directly in `className`, not with the `cn()` helper, in several places — e.g. `` className={`text-xl transition-all hover:scale-110 ${n <= (hover || value) ? "opacity-100" : "opacity-20"}`} `` (`src/components/restaurant-form.tsx:74-76`). The `cn()` helper (`src/lib/utils.ts`, wraps `clsx` + `tailwind-merge`) is used consistently inside `src/components/ui/*` primitives for merging a `className` prop with internal defaults, but is not used in app-level template-literal conditionals. Prefer `cn()` over raw template literals when merging an external `className` prop with conditional internal classes; either is acceptable for purely-internal conditional styling.
- shadcn components follow `class-variance-authority` (`cva`) for variant definitions, kept in a sibling `-variants.ts` file for the `Button` component specifically (see Module Design above); other UI primitives (`Card`, `Badge`, etc.) inline their variant logic directly in the component file.

---

*Convention analysis: 2026-08-06*
