<!-- refreshed: 2026-08-06 -->
# Architecture

**Analysis Date:** 2026-08-06

## System Overview

```text
┌─────────────────────────────────────────────────────────────────────┐
│                      Next.js 16 App Router (src/app/)                │
├───────────────────────────┬───────────────────────────────────────────┤
│   Public Routes            │   Auth-Gated Routes                     │
│  `/` `[slug]`               │  `/dashboard` `/admin`                  │
│  `[slug]/restaurant/[id]`   │  `/dashboard/restaurant/new|[id]/edit`  │
│  (Server Components,        │  `/login` `/signup` (client forms +     │
│   direct Supabase reads)    │   server actions for auth only)         │
└──────────────┬──────────────┴───────────────────┬───────────────────┘
               │                                   │
               ▼                                   ▼
┌─────────────────────────────────────────────────────────────────────┐
│                   src/proxy.ts (Next.js 16 middleware)               │
│         calls `updateSession()` in `src/lib/supabase/middleware.ts`  │
│         refreshes Supabase auth cookies on every non-static request  │
└─────────────────────────────────────────────────────────────────────┘
               │
               ▼
┌───────────────────────────┬───────────────────────────────────────────┐
│  Server data access        │   Client data access                    │
│  `src/lib/supabase/       │  `src/lib/supabase/client.ts`            │
│   server.ts`                │  (createBrowserClient, used in "use     │
│  (createServerClient,       │   client" components for all writes:    │
│   cookie-based, used in     │   restaurant-form.tsx, admin-user-      │
│   Server Components for     │   list.tsx, header.tsx)                 │
│   all reads)                │                                          │
└──────────────┬─────────────┴───────────────────┬───────────────────┘
               │                                   │
               ▼                                   ▼
┌─────────────────────────────────────────────────────────────────────┐
│                          Supabase (external)                         │
│  Postgres (`supabase/migrations/001_initial_schema.sql`) + RLS       │
│  Auth (email/password) + Storage (`restaurant-images` bucket)        │
│  RLS policies are the ONLY authorization boundary — no app-level     │
│  authorization layer exists beyond redirect/UI guards.                │
└─────────────────────────────────────────────────────────────────────┘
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

**Overall:** Server-rendered CRUD app on Next.js App Router with Supabase as a Backend-as-a-Service. There is no custom API layer (no `src/app/api/`) — Server Components query Postgres directly via the Supabase JS client, and Client Components mutate Postgres directly via the same client, relying entirely on Postgres Row Level Security for authorization.

**Key Characteristics:**
- No repository/service/DAO layer — Supabase queries (`.from(...).select(...)`) are written inline in page components and client components.
- Authorization is enforced almost exclusively by Postgres RLS policies (`supabase/migrations/001_initial_schema.sql`), not by application code. App-level `redirect()`/`notFound()` checks are UX guards, not security boundaries.
- Two distinct data-access paths per Next.js 16 convention: Server Components/Server Actions use `src/lib/supabase/server.ts` (cookie-based, SSR-safe); Client Components use `src/lib/supabase/client.ts` (browser client). Both wrap `@supabase/ssr`.
- Server Actions (`"use server"`) are used narrowly — only for `login`/`signup` (`src/app/login/actions.ts`, `src/app/signup/actions.ts`) and one inline action (`CreateTastebookButton` in `src/app/dashboard/page.tsx`). All other mutations (restaurant CRUD, image upload, join-table sync, admin approve/promote) happen client-side through the browser Supabase client and `router.refresh()`.
- No global client-side state management (no Redux/Zustand/Context providers for app data). Each component fetches what it needs; `Header` re-fetches the user/profile itself via `useEffect` on every mount.
- URL search params (`useRouter`/`usePathname` + `URLSearchParams`) are the state container for search/filter UI on both `/[slug]` and `/dashboard`, enabling server-rendered filtered results.
- Types are hand-written to mirror the SQL schema (`src/types/database.ts`) rather than generated by the Supabase CLI; query results are frequently cast to `any` in page components (e.g. `tastebooks.map((tb: any) => ...)`).

## Layers

**Middleware / Session Layer:**
- Purpose: keep Supabase auth cookies fresh on every request
- Location: `src/proxy.ts` (Next.js 16 middleware entry point, replaces the old `middleware.ts` convention), `src/lib/supabase/middleware.ts` (`updateSession`)
- Contains: cookie get/set glue between `NextRequest`/`NextResponse` and `createServerClient`
- Depends on: `@supabase/ssr`
- Used by: every request matching the `config.matcher` in `src/proxy.ts` (excludes `_next/static`, `_next/image`, `favicon.ico`, and static image extensions)

**Route/Page Layer (Server Components):**
- Purpose: fetch data for a route and render the initial HTML; perform ownership/role checks for redirect/notFound decisions
- Location: `src/app/**/page.tsx`
- Contains: async page components, inline Supabase queries with joined selects, occasional inline Server Actions
- Depends on: `src/lib/supabase/server.ts`, `src/components/*`
- Used by: Next.js router (file-based routing)

**Client Component Layer:**
- Purpose: interactivity — forms, mutations, filters, navigation state, auth state display
- Location: files starting with `"use client"` in `src/app/**` and all of `src/components/*.tsx` (except `src/components/ui/*` which are mixed)
- Contains: React state/hooks, direct Supabase browser-client calls, `next/navigation` router pushes
- Depends on: `src/lib/supabase/client.ts`, `src/components/ui/*`
- Used by: Server Components (rendered as children) and directly by route `page.tsx` files (`login/page.tsx`, `signup/page.tsx` are themselves client components)

**UI Primitives Layer:**
- Purpose: shadcn/base-ui-derived design system building blocks
- Location: `src/components/ui/*.tsx`
- Contains: Button, Card, Dialog, Select, Sheet, Tabs, Input, etc. Variant definitions are split into separate `*-variants.ts` files (e.g. `button-variants.ts`) so `cva()` config can be imported into both server- and client-rendered contexts without pulling `"use client"` into consumers that only need the class-name function.
- Depends on: `class-variance-authority`, `@base-ui/react`, `tailwind-merge`, `clsx` (via `src/lib/utils.ts`'s `cn()`)
- Used by: everything in `src/app` and `src/components`

**Data Access Layer (thin):**
- Purpose: construct a correctly-configured Supabase client for the current execution context
- Location: `src/lib/supabase/server.ts` (Server Components/Actions, uses `next/headers` cookies), `src/lib/supabase/client.ts` (browser, uses `createBrowserClient`)
- Contains: two ~10-line factory functions, no query abstraction
- Depends on: `@supabase/ssr`, `process.env.NEXT_PUBLIC_SUPABASE_URL`/`NEXT_PUBLIC_SUPABASE_ANON_KEY`
- Used by: every page and every client component that touches data

**Database / Authorization Layer (external, Postgres):**
- Purpose: schema, constraints, triggers, and Row Level Security — the actual security boundary
- Location: `supabase/migrations/001_initial_schema.sql`
- Contains: tables (`profiles`, `tastebooks`, `restaurants`, `cuisine_categories`, `style_categories`, `tags`, and three restaurant-to-category join tables), `handle_updated_at()` trigger, `handle_new_user()` trigger (auto-creates a `profiles` row with `role='viewer'` on Supabase Auth signup), full-text search column (`fts`, German config), and RLS policies for every table plus the `restaurant-images` storage bucket
- Depends on: nothing (source of truth)
- Used by: both Supabase client paths above

## Data Flow

### Primary Request Path (public tastebook page)

1. Request hits `src/proxy.ts` → `updateSession()` refreshes/validates the Supabase session cookie (`src/lib/supabase/middleware.ts`)
2. `src/app/[slug]/page.tsx` runs as an async Server Component: resolves `params`/`searchParams` (both are Promises in Next.js 16), creates a server Supabase client (`createClient()` from `src/lib/supabase/server.ts:4`)
3. Sequential queries: `profiles` by `slug` → `notFound()` if missing (`src/app/[slug]/page.tsx:18-24`) → `tastebooks` by `owner_id` → `notFound()` if missing (`:26-32`) → `restaurants` joined with `restaurant_cuisines(cuisine_categories(name))` etc., filtered by `tastebook_id`, `archived_at IS NULL`, plus optional `.textSearch()`/`.in()`/`.eq()` from URL search params (`:35-59`)
4. Cuisine/style filtering on join tables is done in JS after fetch (`:62-76`) because Supabase's query builder can't easily filter on nested join-table values
5. Response HTML is streamed back with `RestaurantCard` grid; `SearchAndFilter` (client component) hydrates and drives further navigation by pushing new `searchParams` via `router.push` (`src/components/search-and-filter.tsx:154`), which triggers a full server re-render of step 2-4

### Restaurant Create/Edit (client-driven mutation path)

1. `src/app/dashboard/restaurant/new/page.tsx` (or `[id]/edit/page.tsx`) runs server-side: verifies `user` exists (else `redirect("/login")`), verifies the tastebook/restaurant belongs to the user or the user is admin, fetches `cuisine_categories`/`style_categories`/`tags` for the form, passes everything as props to `RestaurantForm`
2. `RestaurantForm` (`src/components/restaurant-form.tsx`, `"use client"`) owns all subsequent state and mutation logic — this is a hard architectural line: **the server page never handles the write, only the initial read + auth guard**
3. On submit (`handleSubmit`, `:187-292`): browser Supabase client inserts/updates the `restaurants` row directly, uploads the optional image to Supabase Storage bucket `restaurant-images` (`uploadImage`, `:168-185`), then deletes+re-inserts rows in `restaurant_cuisines`/`restaurant_styles`/`restaurant_tags` to sync selected categories (no transaction — these are 3+ separate round-trips)
4. `router.push("/dashboard")` + `router.refresh()` (`:286-287`) forces the dashboard Server Component to re-fetch fresh data

**State Management:**
- No app-wide state store. Component-local `useState` everywhere. Cross-navigation "state" is either re-fetched server-side (via `router.refresh()`) or encoded in the URL (`?q=`, `?rating=`, `?cuisine=`, `?style=`, `?favorite=`).
- `Header` (`src/components/header.tsx`) independently re-fetches `auth.getUser()` and the `profiles` row on every mount via `useEffect`, so auth/profile state is not shared/cached across components — each consumer (Header, page Server Components) fetches its own copy.

## Key Abstractions

**Supabase Client Factory (dual):**
- Purpose: produce a context-correct Supabase client (cookies vs. browser storage)
- Examples: `src/lib/supabase/server.ts` (`createClient()`, async, cookie-based), `src/lib/supabase/client.ts` (`createClient()`, sync, browser-based)
- Pattern: both export a same-named `createClient` function; callers must import the correct one for their execution context (Server Component/Action vs. Client Component). There is no shared interface enforcing this — it's a naming convention only.

**Rating Display Primitives:**
- Purpose: render 1-5 emoji-star ratings consistently
- Examples: `RatingDisplay`, `OverallRating`, `SubRatings` in `src/components/rating-display.tsx`
- Pattern: single low-level `RatingDisplay` component parameterized by `emoji`, wrapped by two semantic components (`OverallRating` uses ⭐, `SubRatings` renders a fixed 2x2 grid of cuisine/service/ambiance/price using 🍽️/💁/🕯️/💶)

**URL-State Filter Components:**
- Purpose: keep search/filter state in the URL so Server Components can render filtered results without client-side data fetching
- Examples: `src/components/search-and-filter.tsx` (public page, richer: rating/favorite/cuisine/style pills with debounced search), `src/components/dashboard-search.tsx` (dashboard, simple debounced `?q=`)
- Pattern: local `useState` mirrors the URL param, a 300ms-debounced `useEffect` calls `router.push()` with a rebuilt `URLSearchParams`; filter pill counts are computed client-side from the already-fetched (unfiltered by these dimensions) restaurant list passed as a prop

**Ownership/Role Guard (repeated inline, not abstracted):**
- Purpose: decide whether the current user may edit a resource
- Examples: `src/app/dashboard/restaurant/[id]/edit/page.tsx:39-44`, `src/app/[slug]/restaurant/[id]/page.tsx:44-56`, `src/app/admin/page.tsx:19`
- Pattern: fetch `auth.getUser()`, fetch the `profiles.role` for that user, compare `owner_id === user.id || role === 'admin'`. This check is duplicated in at least 3 files rather than extracted into a shared helper — see CONCERNS.md for duplication risk.

## Entry Points

**Root Layout:**
- Location: `src/app/layout.tsx`
- Triggers: wraps every route
- Responsibilities: loads Inter font, sets `<html lang="de">`, renders `Header` + centered `<main className="mx-auto max-w-6xl px-4 py-8">`, defines page `metadata` (German title/description)

**Middleware (proxy):**
- Location: `src/proxy.ts`
- Triggers: every request except static assets (see `config.matcher`)
- Responsibilities: session cookie refresh only; does not implement route protection/redirects itself (auth gating happens per-page via `redirect()` calls in Server Components)

**Public Home (`/`):**
- Location: `src/app/page.tsx`
- Triggers: root URL
- Responsibilities: lists all tastebooks (joined `profiles` + restaurant count) as entry cards into each owner's public page

**Public Tastebook (`/[slug]`):**
- Location: `src/app/[slug]/page.tsx`
- Triggers: any `/{slug}` not matching another top-level route
- Responsibilities: resolves owner by slug, lists their restaurants with search/filter/KPIs

**Public Restaurant Detail (`/[slug]/restaurant/[id]`):**
- Location: `src/app/[slug]/restaurant/[id]/page.tsx`
- Triggers: restaurant card click from `/[slug]`
- Responsibilities: full restaurant detail, conditional Edit link for owner/admin

**Dashboard (`/dashboard`):**
- Location: `src/app/dashboard/page.tsx`
- Triggers: authenticated navigation (Header menu, post-login redirect)
- Responsibilities: owner's own restaurant management, tastebook creation, approval-gate messaging for unapproved users

**Admin (`/admin`):**
- Location: `src/app/admin/page.tsx`
- Triggers: authenticated navigation, admin-role only
- Responsibilities: list/approve pending users, toggle admin role

**Login/Signup (`/login`, `/signup`):**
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

**What happens:** Admin approval (`approveUser`, `toggleAdmin` in `src/components/admin-user-list.tsx:25-37`) and all restaurant CRUD (`src/components/restaurant-form.tsx`) issue writes directly from the browser Supabase client with no server-side re-validation.
**Why it's wrong:** Any bug in an RLS policy (or a future policy regression) becomes an immediate authorization bypass with zero defense in depth. There's no server action or API route to add auditing, rate-limiting, or additional checks later without a rewrite.
**Do this instead:** For new privileged mutations, prefer a Server Action (as already done for `login`/`signup`/`CreateTastebookButton`) that re-validates ownership/role server-side before writing, even though RLS still applies underneath.

### Duplicated ownership/role-check logic

**What happens:** The `owner_id === user.id || profile.role === 'admin'` check is re-implemented with slightly different shapes in `src/app/dashboard/restaurant/[id]/edit/page.tsx:39-44`, `src/app/[slug]/restaurant/[id]/page.tsx:44-56`, and implicitly in `src/app/admin/page.tsx:19`.
**Why it's wrong:** Each copy can silently drift (e.g. one might forget the admin override), and it's UI-guard logic only — RLS is the real gate — but inconsistent UI guards create confusing UX (edit link shown/hidden incorrectly) and are error-prone to maintain across N call sites.
**Do this instead:** Extract a shared helper (e.g. `src/lib/auth.ts: canEditRestaurant(supabase, restaurant)`) once a third or fourth call site appears.

### Untyped/`any`-cast Supabase query results

**What happens:** Nearly every joined Supabase query result is cast or mapped with `(x: any)`, e.g. `tastebooks.map((tb: any) => ...)` (`src/app/page.tsx:36`), `restaurants` filter callbacks throughout `src/app/[slug]/page.tsx` and `src/app/dashboard/page.tsx`.
**Why it's wrong:** `src/types/database.ts` defines a full `Database` type, but it's never passed to `createServerClient<Database>()`/`createBrowserClient<Database>()`, so none of that type information reaches call sites — the hand-maintained types provide no compile-time safety today.
**Do this instead:** Parameterize both client factories with `<Database>` and remove `any` casts; joined/nested selects will still need manual typing but flat table access becomes type-safe.

## Error Handling

**Strategy:** Minimal and inconsistent. Server Components mostly ignore Supabase error objects (destructure only `data`, drop `error`), falling back to `notFound()`/`redirect()` when expected data is missing. Client components generally `try/catch` around the mutation and surface `err.message` in a red `<p>` (e.g. `src/components/restaurant-form.tsx:288-291`, `src/app/login/page.tsx`, `src/app/signup/page.tsx`).

**Patterns:**
- Server Components: `const { data } = await supabase.from(...)...` then `if (!data) return notFound()` / `redirect(...)` — no distinction between "not found" and "query failed."
- Client mutations: `try { ... } catch (err: any) { setError(err.message || "Ein Fehler ist aufgetreten."); }` (German fallback message) — see `src/components/restaurant-form.tsx:288-291`.
- Some client mutations (`admin-user-list.tsx` approve/toggle, `restaurant-form.tsx` archive/uploadImage) don't check the returned `error` at all and silently no-op on failure.

## Cross-Cutting Concerns

**Logging:** No structured logging or error tracking integration. One leftover `console.log("[LOGIN CLIENT] Result:", ...)` debug statement in `src/app/login/page.tsx:19`.

**Validation:** No shared validation library (no Zod/Yup). Validation is ad hoc: HTML5 `required`/`minLength` attributes on inputs, one manual check (`selectedCuisines.length === 0` in `restaurant-form.tsx:191-194`), Postgres `CHECK` constraints on rating columns (`supabase/migrations/001_initial_schema.sql:43-47`) as the last line of defense.

**Authentication:** Supabase Auth (email/password only — no OAuth providers configured). Session persisted via cookies through `@supabase/ssr`; refreshed per-request by `src/proxy.ts`. New signups get a `profiles` row auto-created by the `handle_new_user()` Postgres trigger with `role='viewer'`/`is_approved=false`; an admin must manually approve (sets `role='owner'`, `is_approved=true`) via `/admin` before the user can create a tastebook.

---

*Architecture analysis: 2026-08-06*
