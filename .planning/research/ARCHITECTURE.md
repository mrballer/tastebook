# Architecture Research

**Domain:** Multi-user restaurant-rating platform (Next.js 16 App Router + Supabase BaaS, brownfield)
**Researched:** 2026-08-07
**Confidence:** HIGH (framework/DB guidance verified against official Next.js 16 and Supabase docs); MEDIUM on two implementation details flagged inline

---

## Executive Answer

The six milestone features are **not six independent workstreams**. They collapse into three architectural moves, and everything else is downstream of them:

1. **One clean schema** — the app has never been deployed, so this is the last free moment to squash `001` into a single canonical migration with half-star `numeric(2,1)` columns, `is_admin()` already fixed, path-scoped storage policies, and the join-table indexes that server-side filtering needs.
2. **One server-side data path** — a `server-only` Data Access Layer (DAL) + Server Actions + two Postgres RPCs. This single boundary simultaneously solves *centralized auth*, *server-side filtering/pagination*, *transactional restaurant writes*, and *the import loader's write path*.
3. **One shared domain module per cross-cutting concern** — `lib/rating` (0.5-step arithmetic) and `lib/validation` (zod schemas), both consumed by the UI, the Server Actions, **and** the import script. Without this, half-star logic and validation rules get re-implemented three times and drift.

The most important correction to the milestone framing: **"layout-level vs proxy-level protection" is a false choice.** Next.js 16 docs explicitly state that neither is a security boundary. See [Pattern 5](#pattern-5-auth-centralization--dal-not-layout-not-proxy).

---

## Standard Architecture

### Target System Overview

```
┌──────────────────────────────────────────────────────────────────────────┐
│                            BROWSER                                        │
│  Client Components (interactivity only — NO data writes)                 │
│  ┌────────────────┐ ┌──────────────┐ ┌───────────────┐ ┌──────────────┐  │
│  │ RestaurantForm │ │SearchAndFilt.│ │ AdminUserList │ │  Header(UI)  │  │
│  │ (useActionState│ │ (URL params) │ │(useActionState│ │ (props-only) │  │
│  └───────┬────────┘ └──────┬───────┘ └───────┬───────┘ └──────────────┘  │
└──────────┼─────────────────┼─────────────────┼───────────────────────────┘
           │ POST (Server Action)              │ GET (router.push ?params)
           ▼                 ▼                 ▼
┌──────────────────────────────────────────────────────────────────────────┐
│                  src/proxy.ts  (Node.js runtime, Next 16)                │
│  1. updateSession()  — refresh Supabase auth cookies   [MUST KEEP]       │
│  2. optimistic cookie-presence redirect for /dashboard, /admin  [UX only]│
│  NOT a security boundary. Never do DB reads here.                        │
└──────────────────────────┬───────────────────────────────────────────────┘
                           ▼
┌──────────────────────────────────────────────────────────────────────────┐
│                    src/app/**  (Server Components + Actions)             │
│  Pages render.  Actions mutate.  NEITHER touches Supabase directly.      │
└──────────────────────────┬───────────────────────────────────────────────┘
                           ▼
┌──────────────────────────────────────────────────────────────────────────┐
│         src/lib/dal/**   ── import 'server-only' ──   THE BOUNDARY       │
│  ┌────────────┐ ┌───────────────┐ ┌──────────────┐ ┌──────────────────┐  │
│  │  session   │ │  tastebooks   │ │ restaurants  │ │     admin        │  │
│  │ getSession │ │ getBySlug     │ │ searchPage   │ │ listProfiles     │  │
│  │ requireUser│ │ getFacets     │ │ saveRestaurnt│ │ approveUser      │  │
│  │ requireAdmn│ │               │ │ archive      │ │ toggleAdmin      │  │
│  └────────────┘ └───────────────┘ └──────────────┘ └──────────────────┘  │
│  • React cache() memoizes session per render pass                        │
│  • Every function re-verifies authz (Actions are separate entry points)  │
│  • Returns DTOs, never raw rows                                          │
└───────────┬──────────────────────────────────────────┬───────────────────┘
            │                                          │
            │ supabase/server.ts (cookie client)       │ shared domain modules
            │                                          ▼
            │                              ┌────────────────────────────┐
            │                              │ src/lib/rating.ts          │
            │                              │ src/lib/validation/*.ts    │◄──┐
            │                              └────────────────────────────┘   │
            ▼                                                               │
┌──────────────────────────────────────────────────────────────────────────┐│
│                       SUPABASE (Postgres)                                ││
│  ┌────────────────────────────────────────────────────────────────────┐  ││
│  │ public RPCs (SECURITY INVOKER — RLS still applies)                 │  ││
│  │  search_restaurants(...)   → page of rows + total_count            │  ││
│  │  tastebook_facets(...)     → KPIs + cuisine/style/rating counts    │  ││
│  │  save_restaurant(...)      → row + join tables in ONE transaction  │  ││
│  └────────────────────────────────────────────────────────────────────┘  ││
│  ┌────────────────────────────────────────────────────────────────────┐  ││
│  │ private schema (SECURITY DEFINER helpers — not PostgREST-exposed)  │  ││
│  │  private.is_admin()          private.owns_tastebook(uuid)          │  ││
│  └────────────────────────────────────────────────────────────────────┘  ││
│  RLS policies (the REAL authorization boundary) · Storage (path-scoped)  ││
└──────────────────────────────────────────────────────────────────────────┘│
            ▲                                                               │
            │ service-role key, LOCAL ONLY, never in Vercel env             │
┌───────────┴──────────────────────────────────────────────────────────────┐│
│               scripts/import/**  (one-shot, run from dev machine)        ││
│  1-extract.ts → 2-template.ts → [HUMAN: spreadsheet] → 3-validate.ts ────┼┘
│                                                        → 4-load.ts       │
└──────────────────────────────────────────────────────────────────────────┘
```

### Component Responsibilities

| Component | Responsibility | Boundary rule |
|-----------|----------------|---------------|
| `src/proxy.ts` | Refresh Supabase session cookies; optimistic redirect for `/dashboard`, `/admin` | Cookie reads only. Zero DB queries. Never trusted for authz. |
| `src/lib/supabase/server.ts` | Cookie-aware Supabase client factory, typed `<Database>` | Only imported by the DAL — nowhere else |
| `src/lib/supabase/client.ts` | Browser client, typed `<Database>` | Only for `auth.signOut()` / realtime. **No table writes.** |
| `src/lib/dal/**` | Auth verification + all data reads/writes + DTO shaping | `import 'server-only'`. The single place `process.env` Supabase vars are read. |
| `src/lib/rating.ts` | 0.5-step arithmetic: `STEP`, `MIN`, `MAX`, `isValid`, `format`, `bucket`, `fillFraction` | Pure. No React, no Supabase. Importable from scripts. |
| `src/lib/validation/restaurant.ts` | zod schema for a restaurant (incl. rating step check, URL scheme allowlist) | Pure. Shared by Server Actions **and** the import script. |
| `src/app/**/page.tsx` | Await params, call DAL, render | Never constructs a Supabase client |
| `src/app/**/actions.ts` | `'use server'` thin wrappers: parse FormData → DAL → `revalidatePath` | Must re-verify authz via DAL (page checks do not carry over) |
| `src/components/**` | Presentation + interactivity | Receive DTOs as props. `useActionState` for mutations. |
| `public.*` RPCs | Set-based reads and transactional writes | `SECURITY INVOKER` — RLS must still apply |
| `private.*` functions | Recursion-free role/ownership checks for policies | `SECURITY DEFINER`, `stable`, `set search_path = ''` |
| RLS policies | **The** authorization boundary | Every table + storage bucket, `to authenticated`/`to anon` scoped |
| `scripts/import/**` | One-shot PPTX → CSV → DB pipeline | Runs locally with service-role key. Not deployed. Deleted or archived after use. |

---

## Recommended Project Structure

```
supabase/
├── migrations/
│   └── 20260810120000_initial_schema.sql   # SQUASHED — replaces 001. Timestamp name required by CLI.
│   └── (20260901…_*.sql)                   # strictly additive AFTER first `db push`
├── seed.sql                                # LOCAL dev fixtures only (test users/restaurants)
└── config.toml
scripts/
└── import/                                 # one-shot pipeline, not shipped
    ├── 1-extract-pptx.ts                   # PPTX  → data/raw/extracted.json
    ├── 2-build-template.ts                 # raw   → data/review/restaurants.csv (for the colleague)
    ├── 3-validate.ts                       # csv   → data/staged/valid.json + errors.csv
    ├── 4-load.ts                           # staged→ Supabase via save_restaurant RPC
    └── README.md                           # exact run order + env vars
data/                                       # gitignored except the CSV template header
src/
├── proxy.ts                                # session refresh + optimistic redirects
├── app/
│   ├── layout.tsx                          # calls dal/session, passes DTO → <Header>
│   ├── page.tsx                            # home + featured tastebook
│   ├── [slug]/                             # public tastebook (paginated)
│   ├── (protected)/                        # route group — colocation, NOT protection
│   │   ├── dashboard/
│   │   │   ├── page.tsx
│   │   │   ├── actions.ts
│   │   │   └── restaurant/{new,[id]/edit}/page.tsx
│   │   └── admin/{page.tsx,actions.ts}
│   └── {login,signup}/{page.tsx,actions.ts}
├── lib/
│   ├── dal/                                # ── the boundary ──
│   │   ├── session.ts                      # getSession (cache()), requireUser/ApprovedOwner/Admin
│   │   ├── tastebooks.ts
│   │   ├── restaurants.ts
│   │   └── admin.ts
│   ├── supabase/{server,client,middleware}.ts
│   ├── validation/restaurant.ts            # zod — shared with scripts/import
│   ├── rating.ts                           # 0.5-step domain module — shared with scripts/import
│   └── env.ts                              # fail-fast env validation
├── components/
│   ├── rating/{rating-input,rating-stars}.tsx   # half-fill primitives, prop-stable for redesign
│   └── …
└── types/database.ts                       # GENERATED by `supabase gen types` — do not hand-edit
```

### Structure Rationale

- **`src/lib/dal/` is the only module importing `supabase/server.ts`.** This makes the security audit a one-directory job, which is exactly what the Next.js data-security guide recommends auditing for ("Verify that database packages and environment variables are not imported outside the Data Access Layer").
- **`scripts/import/` is stage-separated with file artifacts between stages.** The colleague's spreadsheet round-trip is a human-latency step of unknown duration; a single monolithic script cannot survive it. Each stage is independently re-runnable.
- **`(protected)/` is a route group for colocation, not enforcement.** Next.js is explicit that layouts do not gate child segments. Grouping keeps protected pages visually obvious so nobody adds an unguarded sibling.
- **`data/` is gitignored.** 400 restaurants of a private person's notes should not live in git history.

---

## Architectural Patterns

### Pattern 1: Half-star ratings as `numeric(2,1)` + one shared domain module

**What:** Store ratings as `numeric(2,1)` with a DB-level 0.5-step CHECK. Centralize every piece of 0.5-step arithmetic in `src/lib/rating.ts`.

**Decision — `numeric(2,1)`, not `smallint`-doubled.** The "store 2–10 and divide by 2" trick keeps integer arithmetic exact, but it leaks a conversion into every query, every filter, every sort, every KPI average, the import script, and the generated types. `numeric` is exact decimal (no float error), `avg()` works natively, `.in()`/`.gte()` filters take the user-facing value directly, and the CHECK constraint self-documents the domain.

```sql
-- In the squashed initial migration (no data to migrate — fresh project)
create domain public.star_rating as numeric(2,1)
  check (value >= 1.0 and value <= 5.0 and (value * 2) = trunc(value * 2));

create table public.restaurants (
  ...
  rating_overall  public.star_rating not null,
  rating_cuisine  public.star_rating not null,
  rating_service  public.star_rating not null,
  rating_ambiance public.star_rating not null,
  rating_price    public.star_rating not null,
  ...
);
```

> If a domain type proves awkward with `supabase gen types` (it may surface as `number` or as `string` depending on the base type mapping), fall back to five inline column-level CHECKs. **Verify the generated TypeScript for these columns is `number` on the very first `gen types` run** — PostgREST serializes `numeric` as a JSON number, but this is worth eyeballing once rather than assuming. *(Confidence: MEDIUM on the exact generated type; HIGH that `numeric` is the right storage type.)*

**Hypothetical migration path** (not needed here, since the new project starts empty): a straight `alter column … type numeric(2,1)` preserves `3` → `3.0`. The `×2` conversion mentioned in the milestone framing is only required by the `smallint`-doubled design, which this recommends against.

```ts
// src/lib/rating.ts — the ONLY place 0.5 appears
export const RATING = { MIN: 1, MAX: 5, STEP: 0.5 } as const;
export const isValidRating = (v: number) =>
  v >= RATING.MIN && v <= RATING.MAX && Number.isInteger(v * 2);
export const formatRating = (v: number) => v.toFixed(1).replace('.', ',');   // German
export const ratingBucket = (v: number) => Math.floor(v * 2) / 2;            // filter pills
export const fillFraction = (v: number, i: number) =>                        // star i (0-based)
  Math.min(Math.max(v - i, 0), 1);                                           // → 0 | 0.5 | 1
```

**Display consequence — the current emoji technique cannot render half stars.** `rating-display.tsx` uses `i < rating ? "opacity-100" : "opacity-20"`, a binary per-star fill. Half-fill needs a two-layer overlay: a dimmed base star plus an absolutely-positioned bright copy clipped to `width: ${fillFraction * 100}%` with `overflow: hidden`. Keep this in `components/rating/rating-stars.tsx` with a stable prop contract (`value`, `max`, `size`, `icon`) so the design-polish phase can swap emoji for SVG without re-deriving the fill math.

**Filter-pill consequence:** `search-and-filter.tsx:136` does `Math.round(r.rating_overall)` into integer buckets `1–5`. With half stars, either keep 5 pills that mean "≥ N" (recommended — 9 pills is too many on mobile) or bucket by `ratingBucket()`. Decide this explicitly; it changes the RPC's facet output shape.

---

### Pattern 2: Server-side filtering via RPC, not `!inner` builder gymnastics

**What:** Replace the fetch-all-then-filter-in-JS pattern in `src/app/[slug]/page.tsx:35-97` with two `SECURITY INVOKER` Postgres functions.

**Why RPC over PostgREST `!inner`:** The `!inner` approach *does* work and is documented, but it has two traps and one dealbreaker.

- *Trap 1 — embedded arrays get filtered too.* PostgREST's `!inner` "filters results in the embedded table while also only keeping parents that have at least one match." So `restaurant_cuisines!inner(cuisine_categories(name))` + `.eq('restaurant_cuisines.cuisine_categories.name', 'Italienisch')` returns each restaurant with **only** "Italienisch" in its cuisine array — the `RestaurantCard` badges would silently lose the other cuisines.
- *Trap 2 — the workaround is a double embed with aliases* (`f:restaurant_cuisines!inner(cuisine_id)` for filtering + `restaurant_cuisines(cuisine_categories(name))` for display), which is legal but obscure and untestable without a live DB.
- *Dealbreaker — pagination destroys the facet counts.* `SearchAndFilter` computes every cuisine/style/rating pill count and all three KPI tiles from the full in-memory restaurant list. The moment you add `.range()`, those counts become "counts on this page," which is wrong. **You need a server-side aggregate query regardless.** Once you're writing that, the list query belongs next to it.

```sql
create or replace function public.search_restaurants(
  p_tastebook_id uuid,
  p_q            text      default null,
  p_min_rating   numeric   default null,
  p_cuisine_ids  uuid[]    default null,
  p_style_ids    uuid[]    default null,
  p_favorite     boolean   default null,
  p_limit        int       default 24,
  p_offset       int       default 0
)
returns table (
  id uuid, name text, image_url text,
  rating_overall numeric, rating_cuisine numeric, rating_service numeric,
  rating_ambiance numeric, rating_price numeric,
  is_favorite boolean, is_closed boolean,
  cuisines text[], styles text[],
  total_count bigint
)
language sql stable security invoker set search_path = ''   -- INVOKER: RLS still applies
as $$
  select r.id, r.name, r.image_url,
         r.rating_overall, r.rating_cuisine, r.rating_service,
         r.rating_ambiance, r.rating_price,
         r.is_favorite, r.is_closed,
         coalesce(array(select c.name from public.restaurant_cuisines rc
                        join public.cuisine_categories c on c.id = rc.cuisine_id
                        where rc.restaurant_id = r.id order by c.name), '{}'),
         coalesce(array(select s.name from public.restaurant_styles rs
                        join public.style_categories s on s.id = rs.style_id
                        where rs.restaurant_id = r.id order by s.name), '{}'),
         count(*) over () as total_count
  from public.restaurants r
  where r.tastebook_id = p_tastebook_id
    and r.archived_at is null
    and (p_q is null or r.fts @@ websearch_to_tsquery('german', p_q))
    and (p_min_rating is null or r.rating_overall >= p_min_rating)
    and (p_favorite is null or r.is_favorite = p_favorite)
    and (p_cuisine_ids is null or exists (
          select 1 from public.restaurant_cuisines rc
          where rc.restaurant_id = r.id and rc.cuisine_id = any(p_cuisine_ids)))
    and (p_style_ids is null or exists (
          select 1 from public.restaurant_styles rs
          where rs.restaurant_id = r.id and rs.style_id = any(p_style_ids)))
  order by r.created_at desc
  limit p_limit offset p_offset;
$$;
```

A sibling `public.tastebook_facets(...)` takes the same filter params minus paging and returns KPI aggregates plus per-cuisine / per-style / per-rating-bucket counts.

**Missing indexes — this is a real bug, not a nicety.** The join tables are `primary key (restaurant_id, cuisine_id)`. A composite B-tree index cannot efficiently serve a lookup on the *second* column, so `where cuisine_id = any(...)` degrades to a sequential scan on every filtered request:

```sql
create index on public.restaurant_cuisines (cuisine_id);
create index on public.restaurant_styles   (style_id);
create index on public.restaurant_tags     (tag_id);
```

**Trade-offs:** RPCs put logic in SQL (harder to diff-review, needs `gen types` re-run after signature changes) and each parameter change is a migration. In exchange you get one round trip instead of three, correct facets under pagination, and no PostgREST embedding quirks. At 400+ rows per tastebook and 40 cuisine categories, correctness wins.

**Rejected alternative — a database view.** A view would work, but Postgres views are `SECURITY DEFINER` by default and **bypass the RLS of their underlying tables** unless created `with (security_invoker = on)` (Postgres 15+). That's a silent authorization hole one `create view` away. If you use a view, `security_invoker = on` is mandatory.

**Pagination style:** `limit`/`offset` is correct here. Keyset pagination only pays off past a few thousand rows; at 400 the offset scan is free. Keep URL search params as the state container (`?page=2`) — the existing `router.push`-driven pattern already gives shareable, server-rendered filtered URLs. Add `?page` to the same `applyParams` mechanism and reset it to 1 whenever any other filter changes.

---

### Pattern 3: RLS hardening — `private` schema helpers, recursion-free

**What:** Move every role/ownership predicate out of inline policy subqueries and into `SECURITY DEFINER` functions in a non-exposed `private` schema.

The recursion bug (`001:210-221`) is the canonical case: a policy *on* `profiles` that subqueries `profiles` re-enters its own policy set. `SECURITY DEFINER` breaks the loop because the function body runs as its owner and bypasses RLS internally.

```sql
create schema if not exists private;

create or replace function private.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

create or replace function private.owns_tastebook(p_tastebook_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.tastebooks
    where id = p_tastebook_id and owner_id = (select auth.uid())
  );
$$;

grant usage on schema private to authenticated, anon;
grant execute on function private.is_admin(), private.owns_tastebook(uuid)
  to authenticated, anon;

create policy "Admins manage profiles" on public.profiles
  for all to authenticated
  using ((select private.is_admin()));
```

Three details that are easy to get wrong:

1. **`set search_path = ''`** on every `SECURITY DEFINER` function, with fully-qualified table names inside. Without it, a `SECURITY DEFINER` function is a privilege-escalation vector via a hijacked `search_path`.
2. **`(select auth.uid())`, not bare `auth.uid()`.** Supabase's own RLS performance guide: wrapping in a subselect lets Postgres cache the result per statement instead of re-evaluating per row. On a 400-row scan this is a measurable difference.
3. **Grants are required.** RLS policy expressions are evaluated with the *querying* role's privileges, and a freshly created schema grants `USAGE` to nobody but its owner. Omitting the `grant usage` / `grant execute` produces a `permission denied for schema private` at query time — which looks exactly like an RLS bug and wastes an afternoon. *(Confidence: MEDIUM — corroborated by multiple community sources and consistent with Postgres privilege semantics, but not stated verbatim in Supabase's docs. Verify against a local `supabase start` instance before pushing.)*

**Storage path scoping** — the current policies check only `auth.uid() IS NOT NULL`, so any signed-up-but-unapproved viewer can overwrite any object in the shared public bucket. The app already writes to `${tastebookId}/${restaurantId}.${ext}`; make the policy enforce what the client convention merely suggests:

```sql
create policy "Owners write own restaurant images" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'restaurant-images'
    and (select private.owns_tastebook(((storage.foldername(name))[1])::uuid))
  );
-- repeat for UPDATE (using + with check) and DELETE (using) — there is no DELETE policy today,
-- so images are currently orphaned forever when a restaurant is removed.
```

Same helper closes the other two policy gaps: restrict `cuisine_categories` INSERT to approved owners (today any authenticated user can pollute the global 40-item taxonomy), and add `archived_at is null OR private.owns_tastebook(...) OR private.is_admin()` to the `restaurants` SELECT policy so archived restaurants stop being reachable by direct link.

---

### Pattern 4: Import pipeline — staged scripts, shared validation, shared write path

**Decision: `scripts/import/` in the repo, run from the dev machine. Not an admin UI route.**

| | Repo script | Admin UI route |
|---|---|---|
| Lifetime | Deleted/archived after one run | Permanent, forever maintained |
| Credentials | Service-role key in local `.env.local` | Service-role key in **Vercel production env** — permanent attack surface |
| Failure handling | Re-run the stage, inspect the JSON | Needs upload UI, progress, partial-failure recovery |
| Fit to requirement | Matches "einmaliger Vorgang" exactly | Builds a repeatable importer that is explicitly out of scope |

The PROJECT.md scope line "Wiederholbarer/synchronisierender Import — out of scope" settles it: an admin UI route *is* a repeatable importer.

**Stage boundaries (file artifact between each — the human step in the middle demands it):**

```
   PPTX  ──1-extract-pptx.ts──▶  data/raw/extracted.json
                                  (ratings partly embedded as images → OCR or
                                   emit `null` + flag for manual fill)
                                            │
                                  2-build-template.ts
                                            ▼
                          data/review/restaurants.csv  ──▶ [COLLEAGUE FILLS GAPS]
                                            │                    (days/weeks)
                                  3-validate.ts  ◀── src/lib/validation/restaurant.ts
                                            ▼                    (SAME zod schema
                    data/staged/valid.json + errors.csv           as Server Actions)
                                            │
                                  4-load.ts  ──▶  public.save_restaurant() RPC
                                            ▼      (SAME write path as the form)
                                        Supabase
```

**The two non-negotiable couplings:**

- **Shared zod schema.** If the import validates differently from the form, you import 400 rows the UI cannot subsequently edit. `3-validate.ts` importing `src/lib/validation/restaurant.ts` makes that impossible by construction. This is also *why* `lib/validation` must be framework-free (no `next/*`, no React) — it has to run under plain `tsx`.
- **Shared write RPC.** `4-load.ts` calling the same `save_restaurant()` transaction as the form means join-table wiring, name normalization, and constraint handling exist once.

**Idempotency.** Add a nullable `import_ref text` to `restaurants` plus `create unique index on public.restaurants (tastebook_id, import_ref) where import_ref is not null`, and have `4-load.ts` upsert on it. A one-shot loader that cannot be safely re-run is a one-shot loader you will run twice.

**Batching.** Supabase docs recommend against bulk import through the API for large datasets — but 400 rows in batches of ~50 is nowhere near that threshold. Do not reach for `COPY`/pgloader; the m:n cuisine/style/tag resolution is the real work and it belongs in TypeScript where the 40-name → UUID `Map` is trivial.

**Sequencing constraint (from PROJECT.md):** the schema must be final — half stars included — before `4-load.ts` runs. That is the only hard ordering the import imposes.

---

### Pattern 5: Auth centralization — DAL, not layout, not proxy

**This corrects the premise of the milestone question.** Next.js 16 documentation is unambiguous that *neither* layouts *nor* proxy are a security boundary:

> "Due to Partial Rendering, be cautious when doing checks in Layouts as these don't re-render on navigation, meaning the user session won't be checked on every route change. A layout also does not control whether the rest of the route renders. Route segments and parallel route slots are rendered by the router, so a layout that hides or swaps them does not stop them from running or from appearing in the RSC Payload. **Instead, you should do the checks close to your data source.**"

> "Server Functions are not separate routes in this chain. They are handled as POST requests to the route where they are used, so a Proxy matcher that excludes a path will also skip Proxy coverage on that path. **Always verify authentication and authorization inside each Server Function rather than relying on Proxy alone.**"

> "While Proxy can be useful for initial checks, it should not be your only line of defense."

**The recommended structure:**

```ts
// src/lib/dal/session.ts
import 'server-only';
import { cache } from 'react';
import { redirect } from 'next/navigation';
import { createClient } from '@/lib/supabase/server';

export const getSession = cache(async () => {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return null;
  const { data: profile } = await supabase
    .from('profiles')
    .select('id, display_name, slug, role, is_approved')
    .eq('id', user.id)
    .single();
  return profile ? { userId: user.id, ...profile } : null;   // DTO — no email, no raw row
});

export async function requireUser() {
  const s = await getSession();
  if (!s) redirect('/login');
  return s;
}
export async function requireApprovedOwner() {
  const s = await requireUser();
  if (!s.is_approved) redirect('/dashboard?pending=1');
  return s;
}
export async function requireAdmin() {
  const s = await requireUser();
  if (s.role !== 'admin') redirect('/dashboard');
  return s;
}
```

`cache()` collapses the N duplicate `auth.getUser()` + profile round trips per render into one — which fixes the "duplicated auth/profile fetch on every navigation" bottleneck as a side effect. Call `requireUser()` **at the top of every protected page and inside every Server Action**; the duplication is the point (fail-closed by construction), but it is now one memoized line instead of a hand-rolled six-line block that can drift.

**Three layers, each with an honest job:**

| Layer | Job | Is it a security boundary? |
|-------|-----|---------------------------|
| `proxy.ts` | Session cookie refresh (**mandatory** — removing it randomly logs users out under SSR) + optimistic cookie-presence redirect | **No** |
| Page / layout | UX: which UI renders; `requireUser()` for redirect | **No** |
| DAL + Server Action | `requireUser()` / `requireApprovedOwner()` / ownership check before every read and write | Partly — defense in depth |
| Postgres RLS | Row-level enforcement | **Yes** |

**Proxy caveat:** the current `updateSession()` calls `supabase.auth.getUser()`, which is a network round trip to the Auth server on *every* request including prefetches. Supabase's newer examples use `getClaims()`, which verifies the JWT locally via Web Crypto against cached public keys — noticeably cheaper and the right fit for proxy's "optimistic checks only" role. This requires asymmetric JWT signing keys, which a project created today should enable anyway. *(Confidence: MEDIUM — verified in Supabase's official Next.js example and the JWT signing keys announcement; confirm `getClaims()` availability on the pinned `@supabase/ssr ^0.9.0` before adopting. Keep `getUser()` in the DAL, where the server-validated user record is what you want.)*

**Header flicker fix falls out of this for free:** `layout.tsx` calls `getSession()` and passes the DTO to `<Header>` as props; `Header` stops being a data-fetching client component and becomes a presentational one with a small client island for the dropdown. Per the Next.js streaming guidance, if the session `await` in the layout delays the first chunk, move it into a nested Server Component wrapped in `<Suspense>`.

---

### Pattern 6: Fresh-project migration strategy — squash now, additive forever after

**Decision: squash into one clean initial migration.**

The deciding fact is in PROJECT.md: *"gebaut, aber noch nie produktiv deployed"* and the Supabase/Vercel accounts are being replaced. **No database anywhere has this schema applied.** The new project's `supabase_migrations.schema_migrations` table starts empty. Editing `001` right now costs literally nothing; from the first `supabase db push` onward, editing an applied migration causes drift that the CLI cannot reconcile.

Shipping `001` + `002_fix` to a brand-new database means permanently carrying a migration whose only purpose is to undo a bug that was never deployed. That is archaeology, not history.

**Concrete steps:**

1. **Rename to the CLI's timestamp convention.** Supabase migrations must be `<YYYYMMDDHHMMSS>_<name>.sql`; `db push` compares timestamps against `schema_migrations`. The existing `001_initial_schema.sql` does not match and will not be picked up. Rename to e.g. `20260810120000_initial_schema.sql`. *(Confidence: MEDIUM-HIGH — the format is documented; verify with `supabase migration list` locally before pushing.)*
2. **Fold everything in:** `star_rating` domain, `private.is_admin()`/`owns_tastebook()` + grants, `unique (tastebook_id, import_ref) where import_ref is not null`, `unique (owner_id)` on `tastebooks`, join-table reverse indexes, path-scoped storage policies (incl. the missing DELETE), the two search RPCs, and a collision-tolerant `handle_new_user()` that appends `-2`, `-3` on slug conflict instead of rolling back the whole `auth.users` insert.
3. **Keep the taxonomy seeds in the migration**, made idempotent with `on conflict (name) do nothing`. The 40 cuisines / 6 styles / 5 tags are domain reference data that must exist on the remote project too — and `supabase/seed.sql` only runs on local `db reset`, never on `db push`. Reserve `seed.sql` for local dev fixtures (a test user, a handful of restaurants).
4. **Validate locally first:** `supabase start` → `supabase db reset` → exercise the admin path with a real `role='admin'` row (the recursion bug only fires once such a row exists) → `supabase link` → `supabase db push`.
5. **Generate types, delete the hand-written ones:** `supabase gen types typescript --local > src/types/database.ts`. Then parameterize both client factories with `<Database>`. This single step is what makes the 27 `any` casts removable — and it must happen *after* the schema is final, or you regenerate twice.
6. **From here: strictly additive.** Never edit a pushed migration.

**Env vars for the new project.** A project created in 2026 should adopt the new key format (`sb_publishable_…` / `sb_secret_…`) rather than legacy `anon` / `service_role`, since legacy keys can no longer be rotated. Three variables total:

| Variable | Where | Notes |
|----------|-------|-------|
| `NEXT_PUBLIC_SUPABASE_URL` | Vercel + local | |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | Vercel + local | replaces `…_ANON_KEY` |
| `SUPABASE_SECRET_KEY` | **local `.env.local` only** | import script. Never add to Vercel. |

Add `src/lib/env.ts` that throws a descriptive error on missing vars; today three files use `process.env.X!` non-null assertions and a misconfigured deploy surfaces as an opaque error inside `@supabase/ssr`.

---

## Data Flow

### Public tastebook page (read path — after refactor)

```
GET /[slug]?q=pizza&cuisine=<uuid>&page=2
      │
      ▼  proxy.ts → refresh session cookies (no DB)
      │
      ▼  app/[slug]/page.tsx  (Server Component)
      │     await params, await searchParams
      │
      ├──▶ dal/tastebooks.getBySlug(slug)            ── 1 query  (cached per render)
      ├──▶ dal/restaurants.searchPage(tastebookId,f) ── RPC search_restaurants → rows + total
      └──▶ dal/tastebooks.getFacets(tastebookId, f)  ── RPC tastebook_facets  → KPIs + counts
                                                          (parallel via Promise.all)
      ▼
   RestaurantCard[] + SearchAndFilter(facets) + Pagination
      │
      ▼  user clicks a filter pill
   router.push('/[slug]?…&page=1')  →  full server re-render of the above
```

Round trips per page view drop from 5 (+ a full 400-row payload with three nested joins) to 3 fixed queries returning ~24 rows.

### Restaurant save (write path — after refactor)

```
<RestaurantForm> (client)                       scripts/import/4-load.ts
   useActionState(saveRestaurantAction)                     │
      │ POST FormData                                       │
      ▼                                                     │
app/(protected)/dashboard/.../actions.ts  'use server'      │
      │  requireApprovedOwner()        ← re-verify!         │
      │  restaurantSchema.safeParse()  ← shared zod ────────┤ same schema
      ▼                                                     │
dal/restaurants.save(dto)                                   │
      │  ownership assert                                   │
      ▼                                                     ▼
      └────────▶  public.save_restaurant(...)  ◀────────────┘  same RPC
                        ONE transaction:
                        upsert restaurants
                        + replace restaurant_cuisines
                        + replace restaurant_styles
                        + replace restaurant_tags
                              │
                              ▼  RLS enforced (SECURITY INVOKER)
                        revalidatePath('/dashboard'), revalidatePath(`/${slug}`)
```

This eliminates the current 6-call non-transactional sequence in `restaurant-form.tsx:187-292`, where a mid-flight failure leaves a restaurant with no cuisines despite the "at least one cuisine" rule.

**Image upload stays client-side** (direct browser → Supabase Storage) — that's the correct pattern, it avoids proxying binaries through the Next server. But it now happens *before* the Server Action, with the resulting path passed in as a form field, so the DB write is a single atomic call. Path-scoped storage RLS is what makes this safe.

### State management

| State | Home | Why |
|-------|------|-----|
| Search / filters / page | URL search params | Shareable, bookmarkable, server-renderable. Already the pattern — keep it. |
| Session / profile | DAL `cache()` per render, props to client components | One fetch per request; no flicker; no client-side auth state |
| Form state | `useActionState` | Replaces manual `useState` + `try/catch` + `router.refresh()`; gives `pending` for free |
| Facet counts / KPIs | Server (RPC) | Cannot be derived client-side once paginated |

---

## Suggested Build Order

Dependency-ordered. Each step's prerequisites are what actually blocks it, not preference.

```
A. SCHEMA + INFRASTRUCTURE FOUNDATION                          ← blocks everything
   • Squash 001 → timestamped initial migration
     (numeric ratings, private.is_admin/owns_tastebook + grants,
      unique(owner_id), unique import_ref, join-table indexes,
      storage path scoping + DELETE policy, slug-collision-safe trigger)
   • New Supabase project · link · db push
   • supabase gen types → src/types/database.ts
   • Typed client factories <Database> + src/lib/env.ts
   • Vercel project, deploy, smoke test
        │
        ├──────────────────────┬────────────────────────┐
        ▼                      ▼                        ▼
B. DAL + AUTH             C. HALF-STAR UI          D. SERVER-SIDE
   CENTRALIZATION            • lib/rating.ts          FILTER + PAGINATION
   • lib/dal/**              • RatingInput            • search_restaurants RPC
     (server-only,             (0.5 click zones,      • tastebook_facets RPC
      cache())                 keyboard, touch)       • [slug]/page.tsx rewrite
   • requireUser/Owner/      • RatingStars            • Pagination component
     Admin                     (clip-path fill)       • facet counts from server
   • Server Actions for      • filter-pill bucketing
     restaurant CRUD +         decision (≥N vs 0.5)
     admin approve
   • save_restaurant RPC     needs A (numeric cols)   needs A (indexes) + B (DAL)
   • shared zod validation   partly needs B (form →     for the read functions
   • layout → Header props     Server Action)
   • drop 27 `any` casts
        │                        │                        │
        └────────────┬───────────┴────────────────────────┘
                     ▼
E. IMPORT PIPELINE                        ← needs A (final schema), B (zod + RPC)
   • 1-extract-pptx.ts  (blocked on the colleague delivering the PPTX)
   • 2-build-template.ts → CSV for the colleague   ← HUMAN LATENCY, start early
   • 3-validate.ts (shared zod)
   • 4-load.ts (shared RPC, idempotent on import_ref)
                     │
                     ▼
F. PRESENTATION LAYER                     ← needs C (stable rating prop contract),
   • Featured tastebook on home             D (real data volume to design against)
   • 2–3 design mockup directions → pick one
   • Design implementation
   • next/image + remotePatterns
```

**Ordering rationale:**

- **A is a true blocker.** `gen types` output is the input to typed clients, which is the input to removing `any`, which is what makes the B/C/D refactors safe. Every day A is deferred, more untyped code accumulates.
- **B, C, D can run in parallel** once A lands, with one coupling: C's form work should land after B converts the form to a Server Action, or the rating input gets rewritten twice.
- **E's *code* can be built before the PPTX arrives** — stages 2/3/4 only need the CSV column contract, which is fixed by A's schema. Only stage 1 is blocked on the file. Build 2–4 during B/C/D so that "PPTX arrives" is followed by hours, not weeks.
- **PROJECT.md's hard constraint** (half stars before the import) is satisfied structurally: A defines `numeric(2,1)` and E cannot run before A.
- **F last** because designing against 400 real restaurants beats designing against 5 seeds, and because it will touch `RatingStars` — which is exactly why C must ship a stable prop contract rather than styling baked into the fill math.

**Research flags for the roadmap:**

| Step | Needs deeper research? | Why |
|------|------------------------|-----|
| A | Light | RLS grant semantics for `private` schema (MEDIUM confidence), CLI migration filename validation |
| B | No | Next.js DAL pattern is documented verbatim |
| C | **Yes** | Half-star *input* UX (click zones, keyboard a11y, touch targets) has no canonical solution; also whether emoji survive the clip-path technique |
| D | **Yes** | RPC signature/return shape and `gen types` ergonomics for `returns table`; facet bucketing decision |
| E | **Yes** | PPTX extraction with ratings-as-images — prior attempts partially failed; OCR vs manual fill is unresolved |
| F | No | Design exploration, not technical research |

---

## Scaling Considerations

| Scale | Adjustment |
|-------|-----------|
| 1 tastebook / 400 restaurants (now) | Pattern 2 RPCs + the three join-table indexes. Done. |
| ~50 tastebooks / ~20k restaurants | Add `create index on restaurants (tastebook_id, created_at desc)` to serve the ORDER BY from an index. Home page needs its own count aggregation (the current `restaurants(count)` embed also counts archived rows — a live bug). |
| 1k+ tastebooks | Keyset pagination instead of offset; materialized facet counts refreshed on write; consider Next 16 `'use cache'` + `cacheLife` on public tastebook pages (they are read-mostly and identical for all visitors). |

**What breaks first, honestly:** not the database — the *payload*. Today `/[slug]` ships every restaurant with three nested join arrays into the RSC payload on every keystroke-debounced filter change. Pattern 2 fixes this. The second bottleneck is image delivery: raw `<img>` against Supabase Storage public URLs with `upsert: true` and no cache-busting means stale CDN images after a photo change. Fix with `next/image` + `images.remotePatterns` and a versioned path or query param.

---

## Anti-Patterns

### Anti-Pattern 1: Treating layouts or proxy as the auth boundary

**What people do:** Move the duplicated `if (!user) redirect('/login')` into `(protected)/layout.tsx` and call it "centralized."
**Why it's wrong:** Layouts do not re-render on client-side navigation, do not prevent child segments from rendering or appearing in the RSC payload, and do not cover Server Actions at all. Proxy has the same gap — a matcher change silently drops coverage for Server Functions on that path.
**Do this instead:** Centralize the *implementation* in a `cache()`d DAL, but call it at every entry point — each page, each Server Action, each Route Handler. Centralization means one implementation, not one call site.

### Anti-Pattern 2: Client-side privileged writes with RLS as the only check

**What people do:** Keep `admin-user-list.tsx` and `restaurant-form.tsx` writing directly from the browser anon client, trusting RLS.
**Why it's wrong:** Zero defense in depth. One policy regression is an immediate authorization bypass, with no server-side hook for validation, auditing, or rate limiting — and `admin-user-list.tsx:25-37` doesn't even check the returned `error`, so a blocked write looks identical to a successful one.
**Do this instead:** Route mutations through Server Actions → DAL → RPC. Keep RLS as the backstop, not the only stop. Surface `{ error }` in the UI via `useActionState`.

### Anti-Pattern 3: Filtering join-table relations in JavaScript after fetch

**What people do:** `.select('*, restaurant_cuisines(...)')` then `filtered.filter(r => r.restaurant_cuisines?.some(...))` (current `[slug]/page.tsx:61-76`).
**Why it's wrong:** Transfers and processes the entire dataset for every view regardless of filter. Cost scales with total rows, not displayed rows. Blocks pagination entirely.
**Do this instead:** `exists (…)` inside an RPC (Pattern 2). If you use PostgREST `!inner` instead, remember it filters the embedded array too, and double-embed with an alias for display.

### Anti-Pattern 4: A view or RPC that silently bypasses RLS

**What people do:** `create view restaurant_list as select …` to simplify the join, or `security definer` on a search RPC "because it's faster."
**Why it's wrong:** Postgres views default to the owner's privileges and bypass underlying-table RLS unless `with (security_invoker = on)` (PG15+). A `SECURITY DEFINER` search function does the same. Either turns a public read helper into a full-table leak.
**Do this instead:** `security invoker` on every data-returning RPC and `security_invoker = on` on every view. Reserve `SECURITY DEFINER` for tiny boolean helpers in the `private` schema, always with `set search_path = ''`.

### Anti-Pattern 5: Scattering 0.5-step logic across the codebase

**What people do:** `value % 0.5 === 0` in the zod schema, `Math.round(r * 2) / 2` in the filter, `.toFixed(1)` in the display, another variant in the import script.
**Why it's wrong:** Four implementations, four rounding behaviors, and German comma formatting in only some of them. The bugs are subtle and only appear at 2.5 or 4.5.
**Do this instead:** `src/lib/rating.ts` as the sole owner, framework-free so scripts can import it. The DB CHECK constraint is the backstop.

### Anti-Pattern 6: Building the importer as a permanent app feature

**What people do:** An `/admin/import` route with CSV upload.
**Why it's wrong:** Requires the service-role key in production env (permanent privilege-escalation surface), plus upload/progress/partial-failure UI, for code that runs exactly once — and it contradicts the explicit out-of-scope decision on repeatable imports.
**Do this instead:** Staged local scripts sharing the app's validation schema and write RPC. Archive them after the run.

---

## Integration Points

### External Services

| Service | Integration pattern | Gotchas |
|---------|--------------------|---------|
| Supabase Postgres | `@supabase/ssr` cookie client from the DAL only; RPCs for set operations | RLS is the boundary. `SECURITY INVOKER` on data RPCs. `numeric` → verify generated TS type once. |
| Supabase Auth | Email/password; `getUser()` in DAL, `getClaims()` in proxy | Never insert code between `createServerClient` and the auth call — Supabase's docs warn this causes random logouts. Proxy must return the `supabaseResponse` object unmodified. |
| Supabase Storage | Direct browser upload to `${tastebookId}/${restaurantId}.${ext}`; public read | Path-scoped RLS via `(storage.foldername(name))[1]`. Add the missing DELETE policy. `upsert: true` + no cache-busting = stale CDN images. |
| Vercel | Git-push deploy; 2 public env vars | `SUPABASE_SECRET_KEY` must **not** be added here. Proxy runs on Node.js runtime in Next 16 (no Edge-runtime constraints). |
| PPTX source file | One-shot `scripts/import/1-extract-pptx.ts` | Ratings partly embedded as images; prior extraction attempts partially failed. Design stage 1 to emit `null` + a flag rather than guessing, and let the human CSV round-trip fill the gaps. |

### Internal Boundaries

| Boundary | Communication | Rule |
|----------|---------------|------|
| Client Component ↔ Server | Server Action (POST) via `useActionState` | Never a browser Supabase table write |
| Server Component ↔ data | DAL function call | Never `createClient()` in a page |
| DAL ↔ Postgres | Typed Supabase client + RPCs | Only module importing `supabase/server.ts` or reading Supabase env vars |
| Server Action ↔ DAL | Thin wrapper: parse → validate → delegate → `revalidatePath` | Action re-verifies authz; it is a public POST endpoint |
| Import script ↔ app code | Imports `lib/validation` + `lib/rating`; calls the same RPC | Those modules stay framework-free so `tsx` can load them |
| RLS policy ↔ helper fn | `private.is_admin()` / `private.owns_tastebook()` | `SECURITY DEFINER` + `set search_path = ''` + explicit grants |

---

## Confidence Summary

| Claim | Confidence | Basis |
|-------|-----------|-------|
| Layouts/proxy are not auth boundaries; use a `cache()`d DAL | HIGH | Next.js 16 authentication + data-security guides, verbatim |
| Proxy runs Node.js runtime in Next 16; `runtime` config throws | HIGH | Next.js `proxy` API reference, version history v16.0.0 |
| `SECURITY DEFINER` + `set search_path=''` + `(select auth.uid())` for RLS | HIGH | Supabase RLS guide + pgTAP guide |
| `!inner` filters the embedded array, not just parents | HIGH | PostgREST/Supabase joins docs + independent write-up |
| `storage.foldername(name)[1]` path scoping | HIGH | Supabase Storage access-control docs |
| `count: 'exact'` + `range()` pagination | HIGH | Supabase docs, incl. a `!inner` + count example |
| Views bypass RLS without `security_invoker = on` | HIGH | Postgres 15 behaviour, widely documented |
| `numeric(2,1)` is the right storage type for 0.5 steps | HIGH | Postgres numeric-types docs; `smallint` cannot hold `.5` |
| Generated TS type for `numeric` is `number` | MEDIUM | PostgREST serializes numeric as a JSON number; verify on first `gen types` |
| `grant usage/execute` on `private` needed for policy evaluation | MEDIUM | Consistent with Postgres privilege semantics + community reports; not verbatim in Supabase docs — test locally |
| Supabase CLI requires `<timestamp>_<name>.sql` filenames | MEDIUM-HIGH | Supabase migrations docs; confirm with `supabase migration list` |
| `getClaims()` preferable to `getUser()` in proxy | MEDIUM | Supabase official Next.js example + JWT signing-keys post; confirm availability on `@supabase/ssr ^0.9.0` |

## Sources

- Next.js 16 — Proxy file convention (runtime, Server Function coverage gap): https://nextjs.org/docs/app/api-reference/file-conventions/proxy
- Next.js 16 — Authentication guide (optimistic checks, DAL, layout warning): https://nextjs.org/docs/app/guides/authentication
- Next.js 16 — Data security guide (DAL, DTO, `server-only`, Server Action authz): https://nextjs.org/docs/app/guides/data-security
- Next.js 16 — `use cache` / `cacheLife` / `cacheComponents` (via Context7 `/vercel/next.js`)
- Supabase — Row Level Security (`SECURITY DEFINER`, `(select auth.uid())`): https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase — Joins and nesting (`!inner`, embedded filters): https://supabase.com/docs/guides/database/joins-and-nesting
- Supabase — Storage access control (`storage.foldername`): https://supabase.com/docs/guides/storage/security/access-control
- Supabase — Database migrations / CLI reference: https://supabase.com/docs/guides/deployment/database-migrations
- Supabase — Import data into Supabase: https://supabase.com/docs/guides/database/import-data
- Supabase — Migrating to new API keys (publishable/secret): https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys
- Supabase — Next.js auth example (`proxy.ts`, `getClaims`): https://github.com/supabase/supabase/blob/master/examples/auth/nextjs/lib/supabase/proxy.ts
- PostgREST — Resource embedding: https://docs.postgrest.org/en/stable/references/api/resource_embedding.html
- PostgREST joins explained (embedded-array filtering, aliased double embed): https://catjam.fi/articles/postgrest-joins
- PostgreSQL — Numeric types: https://www.postgresql.org/docs/current/datatype-numeric.html
- Repo evidence: `supabase/migrations/001_initial_schema.sql`, `src/app/[slug]/page.tsx`, `src/components/restaurant-form.tsx`, `src/components/search-and-filter.tsx`, `src/components/rating-display.tsx`, `src/lib/supabase/middleware.ts`, `src/proxy.ts`, `.planning/codebase/{ARCHITECTURE,CONCERNS}.md`

---
*Architecture research for: multi-user restaurant-rating platform (Next.js 16 + Supabase, brownfield)*
*Researched: 2026-08-07*
