# Codebase Concerns

**Analysis Date:** 2026-08-06

## Tech Debt

**RLS admin policies cause infinite recursion (CRITICAL):**
- Issue: `supabase/migrations/001_initial_schema.sql:210-221` defines three `FOR ALL` admin-override policies — `"Admins can do anything on profiles"`, `"...on tastebooks"`, `"...on restaurants"` — each with `EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')`. The policy on `profiles` (line 210-213) subqueries `profiles` from within a policy defined *on* `profiles`. Evaluating that subquery re-triggers RLS evaluation on `profiles` (including this same policy), which Postgres detects as `ERROR: infinite recursion detected in policy for relation "profiles"`.
- Files: `supabase/migrations/001_initial_schema.sql:210-221`
- Impact: Any query that touches `profiles` RLS evaluation as an admin path (including the cross-table policies on `tastebooks`/`restaurants`, since they also `SELECT ... FROM public.profiles`, which re-enters `profiles`' own policy set) will throw at query time once a user with `role = 'admin'` exists and the policy is evaluated. This can break login/profile-fetch flows broadly, not just admin actions.
- Fix approach: Replace the subquery with a `SECURITY DEFINER` helper function (e.g. `public.is_admin()`) that bypasses RLS internally, and reference `is_admin()` in all three admin policies instead of the inline `EXISTS` subquery on `profiles`.

**Supabase clients are not typed with `Database` generic:**
- Issue: `src/lib/supabase/client.ts:3-8` and `src/lib/supabase/server.ts:4-27` call `createBrowserClient(...)` / `createServerClient(...)` without the `<Database>` generic from `src/types/database.ts`, even though that file defines a complete `Database` interface with `Tables`, `Views`, `Functions`, `Enums`.
- Files: `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, `src/lib/supabase/middleware.ts`
- Impact: Every `.from("...")` query returns `any`-shaped data, forcing manual `: any` annotations at every call site. 27 occurrences of `: any` / `as any` across 7 files (`src/app/page.tsx`, `src/app/dashboard/page.tsx`, `src/app/dashboard/restaurant/[id]/edit/page.tsx`, `src/app/[slug]/page.tsx`, `src/app/[slug]/restaurant/[id]/page.tsx`, `src/components/restaurant-form.tsx`, `src/components/search-and-filter.tsx`). No compile-time safety on column names, join shapes, or types — a typo like `rating_overal` would not be caught until runtime.
- Fix approach: `createBrowserClient<Database>(...)` / `createServerClient<Database>(...)`, then remove the `any` annotations and let inference flow through.

**No pagination — full-table fetch + in-memory filtering:**
- Issue: `src/app/[slug]/page.tsx:35-59` fetches *all* restaurants for a tastebook (with nested joins for cuisines/styles/tags) in one query, then applies cuisine/style filters in server-side JS (`src/app/[slug]/page.tsx:61-76`) because join-table filtering isn't expressed in the Supabase query builder. Same full-fetch-then-filter pattern in `src/app/dashboard/page.tsx:65-88` (search filter applied in JS after fetch) and `src/app/page.tsx:10-15` (all tastebooks loaded, unpaginated).
- Files: `src/app/[slug]/page.tsx:35-76`, `src/app/dashboard/page.tsx:64-91`, `src/app/page.tsx:10-15`
- Impact: With 400+ restaurants per tastebook, every page view transfers and processes the full dataset (plus nested join rows) server-side before rendering. No `range()`/`limit()` anywhere in the codebase. Cost and latency scale linearly with total restaurant count, not with what's actually displayed.
- Fix approach: Move cuisine/style filtering into the query via a join-table filter (e.g. `restaurant_cuisines.cuisine_id=in.(...)` or an RPC/view), add `.range()`-based pagination or infinite scroll, and compute KPI aggregates via a Postgres view/RPC instead of fetching full rows.

**Ratings hard-coded to integer 1–5 scale (needs half-star support):**
- Issue: DB columns `rating_overall`, `rating_cuisine`, `rating_service`, `rating_ambiance`, `rating_price` are `smallint` with `CHECK (... BETWEEN 1 AND 5)` (`supabase/migrations/001_initial_schema.sql:43-47`). UI input (`RatingInput` in `src/components/restaurant-form.tsx:50-87`) only supports whole-number clicks via `onChange={() => onChange(n)}` for `n` in `[1,2,3,4,5]`. Display components (`RatingDisplay` in `src/components/rating-display.tsx:30-40`) render stars via `i < rating ? "opacity-100" : "opacity-20"` — a boolean per-star fill with no partial/half-fill state.
- Files: `supabase/migrations/001_initial_schema.sql:43-47`, `src/components/restaurant-form.tsx:50-87`, `src/components/rating-display.tsx:12-49`, `src/types/database.ts:85-89,107-111,127-131`
- Impact: Moving to 0.5-step ratings requires a new migration (column type change + constraint), a new star-input component supporting half-step clicks/drag, and half-fill star rendering (e.g. CSS clip-path or SVG gradient) — none of which exist today. `rating_overall` sort/filter logic in `src/components/search-and-filter.tsx:136` (`Math.round(r.rating_overall)`) also assumes integer buckets 1–5 for the rating-count pills.
- Fix approach: Migrate columns to `numeric(2,1)` with `CHECK (rating BETWEEN 1 AND 5 AND (rating * 2) = floor(rating * 2))`, rebuild `RatingInput`/`RatingDisplay` for half-star granularity, and update the rating-filter pill logic in `search-and-filter.tsx` to bucket by 0.5 steps.

**Untyped `any` filter props / callback params throughout list rendering:**
- Issue: Beyond the missing `Database` generic, several component props are typed as `any[]` outright, e.g. `restaurants: any[]` in `src/components/search-and-filter.tsx:13`.
- Files: `src/components/search-and-filter.tsx:13`, plus all the map/filter callbacks listed above
- Impact: No structural guarantee that `restaurant_cuisines`/`restaurant_styles` shapes match between the query and the component; refactors silently break at runtime.
- Fix approach: Derive prop types from the `Database` generic (e.g. via a shared `RestaurantWithJoins` type) once client typing is fixed.

**`package.json` name and README are unfinished/boilerplate:**
- Issue: `package.json:2` has `"name": "tastebook-temp"`. `README.md` is the unmodified `create-next-app` default (generic "Getting Started"/"Learn More"/"Deploy on Vercel" boilerplate, no project description, no setup instructions for Supabase env vars or migrations).
- Files: `package.json:2`, `README.md`
- Impact: Cosmetic/onboarding friction — no actual functional impact, but signals the project has not been prepared for handoff or wider collaboration. New contributors get no guidance on required env vars (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`) or how to apply `supabase/migrations/001_initial_schema.sql`.
- Fix approach: Rename package, write a real README covering setup, env vars, and migration application.

**Unused default Next.js boilerplate assets still present:**
- Issue: `public/file.svg`, `public/globe.svg`, `public/next.svg`, `public/vercel.svg`, `public/window.svg` are the default `create-next-app` scaffold icons; none are referenced anywhere in `src/`.
- Files: `public/file.svg`, `public/globe.svg`, `public/next.svg`, `public/vercel.svg`, `public/window.svg`
- Impact: Minor — dead assets shipped in the repo, reinforces the "never cleaned up scaffold" impression from `package.json`/`README.md`.
- Fix approach: Delete unused SVGs; add a real favicon/OG image.

**Raw `<img>` tags instead of `next/image`:**
- Issue: Restaurant images render via plain `<img src={...} />` in three places instead of Next.js's optimized `<Image>` component.
- Files: `src/app/[slug]/restaurant/[id]/page.tsx:83-88`, `src/components/restaurant-form.tsx:335-340`, `src/components/restaurant-card.tsx:70-74`
- Impact: No automatic responsive `srcset`, no lazy-loading control, no format negotiation (WebP/AVIF), no built-in layout-shift prevention. `next.config.ts` has no `images.remotePatterns` configured either, consistent with `next/image` never having been adopted for the Supabase Storage public URLs.
- Fix approach: Switch to `next/image` with `images.remotePatterns` allow-listing the Supabase Storage domain.

## Known Bugs

**Missing `UNIQUE` constraint on `tastebooks.owner_id` — double-tastebook race condition:**
- Symptoms: Three separate call sites assume exactly one tastebook per owner and use `.single()`, which throws (`PGRST116`) if more than one row matches: `src/app/dashboard/page.tsx:46-50`, `src/app/dashboard/restaurant/new/page.tsx:13-17`, `src/app/[slug]/page.tsx:26-30`.
- Files: `supabase/migrations/001_initial_schema.sql:20-27` (table def, no `UNIQUE(owner_id)`), `src/app/dashboard/page.tsx:306-328` (`CreateTastebookButton`)
- Trigger: The "Tastebook erstellen" button (`src/app/dashboard/page.tsx:306-328`) has no client-side disable-on-submit or DB-level uniqueness guard. A double-click, slow network + resubmit, or two concurrent tabs can both pass the `!tastebook` check and each insert a new `tastebooks` row for the same `owner_id`.
- Workaround: None currently. Once a second row exists, every `.single()` query against `tastebooks` for that owner errors, breaking the dashboard, the public tastebook page, and the "new restaurant" flow for that user.
- Fix approach: Add `ALTER TABLE public.tastebooks ADD CONSTRAINT tastebooks_owner_id_key UNIQUE (owner_id);` and handle the resulting unique-violation gracefully in `CreateTastebookButton`.

**Signup slug collision / TOCTOU race between uniqueness check and insert:**
- Symptoms: Verified — `src/app/signup/actions.ts:20-29` performs a `SELECT ... WHERE slug = $1` uniqueness check, then calls `supabase.auth.signUp(...)` (`src/app/signup/actions.ts:31-40`) with the same slug in `options.data.slug`. The DB trigger `handle_new_user()` (`supabase/migrations/001_initial_schema.sql:122-138`) inserts into `profiles` using `COALESCE(NEW.raw_user_meta_data->>'slug', ...email-derived fallback...)` inside the same transaction as the `auth.users` insert.
- Files: `src/app/signup/actions.ts:20-40`, `supabase/migrations/001_initial_schema.sql:11` (`slug text NOT NULL UNIQUE`), `supabase/migrations/001_initial_schema.sql:122-138`
- Trigger: Two concurrent signups choosing/generating the same slug both pass the pre-check (neither sees the other's row yet), then both call `signUp()`. Whichever trigger fires second hits the `UNIQUE` violation on `profiles.slug`, which — because the trigger runs `AFTER INSERT ON auth.users` in the same transaction — rolls back the entire `auth.users` insert too. The user sees a raw Postgres/GoTrue error ("Database error saving new user") instead of a friendly "slug taken, try again" message, and the account is not created at all despite having passed client-side validation.
- Workaround: None — user must retry with a different slug and hope for no further collision.
- Fix approach: Enforce slug uniqueness atomically (e.g. `ON CONFLICT` handling in the trigger, or catch the specific Postgres error code in `signup()` and return a friendly `{ error }`), and/or generate a fallback suffix (`-2`, `-3`, ...) on collision instead of failing outright.

**Archived restaurants remain publicly viewable via direct link:**
- Symptoms: The restaurant list page filters out archived rows (`src/app/[slug]/page.tsx:44` — `.is("archived_at", null)`), but the detail page does not: `src/app/[slug]/restaurant/[id]/page.tsx:29-39` queries by `id` alone with no `archived_at` filter, and the `"Restaurants are publicly readable"` RLS policy (`supabase/migrations/001_initial_schema.sql:192-193`) is `USING (true)` with no archive check either.
- Files: `src/app/[slug]/restaurant/[id]/page.tsx:29-39`, `supabase/migrations/001_initial_schema.sql:192-193`
- Trigger: Archive a restaurant, then visit its old detail URL directly (still indexed/bookmarked/shared) — it renders exactly as before, with an "Edit" link if the visitor is the owner/admin.
- Workaround: None.
- Fix approach: Either add `archived_at IS NULL` to the RLS SELECT policy (breaking the owner's own ability to view archived items while editing) or, more precisely, add an explicit `archived_at` check in the detail-page query for non-owner/non-admin visitors.

**Homepage restaurant count includes archived restaurants:**
- Symptoms: `src/app/page.tsx:10-15` selects `restaurants(count)` with no filter, so `restaurantCount` (line 37) counts archived rows too, while the tastebook page itself (`src/app/[slug]/page.tsx`) only ever shows non-archived counts. The two numbers can disagree for the same tastebook.
- Files: `src/app/page.tsx:10-15,37`
- Trigger: Archive any restaurant — the homepage card count no longer matches the count shown once you open that tastebook.
- Workaround: None.
- Fix approach: Filter the embedded count, e.g. `restaurants!inner(count).is("archived_at", null)` or a dedicated view/RPC.

**Debug `console.log` left in production login flow:**
- Symptoms: `src/app/login/page.tsx:19` logs `"[LOGIN CLIENT] Result:"` with the full server-action result to the browser console on every login attempt.
- Files: `src/app/login/page.tsx:19`
- Trigger: Any login attempt (success or failure).
- Workaround: N/A — harmless but unprofessional; low risk of leaking sensitive data since the result only contains `{error}` or `{success}`, not credentials.
- Fix approach: Remove the `console.log`.

## Security Considerations

**Storage bucket has no per-user/path-scoped write policies:**
- Risk: `supabase/migrations/001_initial_schema.sql:273-276` — `"Authenticated users can upload restaurant images"` and `"Users can update own restaurant images"` both check only `bucket_id = 'restaurant-images' AND auth.uid() IS NOT NULL`, with no constraint tying the object path to the uploading user's own tastebook/restaurant. The app-side convention of `${tastebookId}/${restaurantId}.${ext}` (`src/components/restaurant-form.tsx:171-172`) is enforced only by client code, not by policy.
- Files: `supabase/migrations/001_initial_schema.sql:268-276`, `src/components/restaurant-form.tsx:168-185`
- Current mitigation: None beyond "must be logged in." Any authenticated user — including a freshly-signed-up, not-yet-approved `viewer` — can overwrite or add objects at *any* path in the shared public bucket, including other users' restaurant images (if they guess/know the UUID path) or unrelated paths entirely.
- Recommendations: Rewrite the storage policies to check the path prefix against a `tastebook_id`/`owner_id` the requester actually owns (Supabase supports `(storage.foldername(name))[1]` path-segment checks in policies), and add server-side validation of file type/size before/at upload (currently only the HTML `accept="image/*"` attribute on the file input — `src/components/restaurant-form.tsx:329` — which is client-side and trivially bypassed).

**Any authenticated (including unapproved) user can create global cuisine categories:**
- Risk: `"Authenticated users can add cuisines"` (`supabase/migrations/001_initial_schema.sql:226-227`) checks only `auth.uid() IS NOT NULL` — not `is_approved` or `role`. `src/components/restaurant-form.tsx:154-166` (`handleAddCuisine`) lets any signed-in user (even one still "waiting for approval," who can't yet create a tastebook) insert new rows into the shared, global `cuisine_categories` table with no case-normalization or duplicate check beyond the `UNIQUE` constraint on exact-string match (`"Italienisch"` and `"italienisch"` would both be accepted as distinct rows).
- Files: `supabase/migrations/001_initial_schema.sql:224-227`, `src/components/restaurant-form.tsx:154-166`
- Current mitigation: DB-level `UNIQUE(name)` prevents exact-string duplicates only.
- Recommendations: Restrict the INSERT policy to approved owners (`is_approved = true`), and normalize/trim/case-fold cuisine names before insert (client and/or a DB trigger) to prevent near-duplicate taxonomy entries.

**Client-created rows bypass server-side validation entirely:**
- Risk: All restaurant/cuisine/style/tag mutations happen directly from the browser via `src/lib/supabase/client.ts`'s anon-key client (`src/components/restaurant-form.tsx`, `src/components/admin-user-list.tsx`) rather than through server actions. The only guardrails are RLS policies and DB `CHECK` constraints — there is no application-layer validation (e.g. URL format for `website`/`google_maps_url`, string length limits, HTML/script sanitization for `notes`).
- Files: `src/components/restaurant-form.tsx:187-292`, `src/components/admin-user-list.tsx:25-37`
- Current mitigation: React renders `notes` as plain text (`{restaurant.notes}` in `src/app/[slug]/restaurant/[id]/page.tsx:219`, JSX-escaped, not `dangerouslySetInnerHTML`), so stored-XSS risk is low. But malformed `website`/`google_maps_url` values are rendered directly into `href` (`src/app/[slug]/restaurant/[id]/page.tsx:159-183`) with no `javascript:`-scheme check.
- Recommendations: Validate/sanitize `website` and `google_maps_url` to allow only `http(s)://` schemes before storing or rendering as a link.

**No route-level (middleware) authorization — every protected page re-implements its own check:**
- Risk: `src/proxy.ts` (the Next.js 16 middleware-equivalent) only calls `updateSession()` (`src/lib/supabase/middleware.ts`) to refresh auth cookies; it does not redirect unauthenticated/unauthorized requests away from `/dashboard/**` or `/admin`. Each page independently re-implements the `if (!user) redirect("/login")` and (for admin) `if (profile?.role !== "admin") redirect(...)` checks: `src/app/dashboard/page.tsx:27-33`, `src/app/dashboard/restaurant/new/page.tsx:7-11`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:12-16,32-44`, `src/app/admin/page.tsx:7-19`.
- Files: `src/proxy.ts`, `src/lib/supabase/middleware.ts`, all pages listed above
- Current mitigation: Consistently applied today, but there is no structural guard preventing a new protected page/route from being added without the check — RLS is the real backstop, but UI-level unauthorized access (e.g. rendering a form that then fails only on submit) is still possible.
- Recommendations: Centralize auth/role gating in `src/proxy.ts`'s matcher-based logic (or a shared `requireUser()`/`requireAdmin()` helper invoked at the top of every protected page) so new routes fail closed by default.

**No env var validation at startup:**
- Risk: `NEXT_PUBLIC_SUPABASE_URL!` / `NEXT_PUBLIC_SUPABASE_ANON_KEY!` are accessed with non-null assertions in three files with no runtime check.
- Files: `src/lib/supabase/client.ts:5-6`, `src/lib/supabase/server.ts:8-9`, `src/lib/supabase/middleware.ts:8-9`
- Current mitigation: None — if either var is unset/misconfigured in a deploy environment, the failure surfaces as an opaque runtime error deep inside `@supabase/ssr` rather than a clear startup-time message.
- Recommendations: Add a small env-validation module (e.g. throw a descriptive error if either var is missing) invoked once at app boot.

**Revoking `is_approved` does not hide already-published content:**
- Risk: `profiles.is_approved` gates only tastebook *creation* (`"Approved owners can create tastebooks"`, `supabase/migrations/001_initial_schema.sql:183-187`). Read policies on `tastebooks`/`restaurants` are `USING (true)` unconditionally. If an admin later revokes a user's approval (or demotes them), their previously published tastebook and restaurants remain fully publicly visible.
- Files: `supabase/migrations/001_initial_schema.sql:181-193`
- Current mitigation: None — likely acceptable by design for a public directory, but worth confirming intent since there's no UI affordance to "unpublish"/hide a tastebook.
- Recommendations: If moderation-after-publish is a requirement, gate the SELECT policies on the owner's current `is_approved` state or add an explicit `tastebooks.is_published` flag.

## Performance Bottlenecks

**Full restaurant fetch + in-JS filter on every tastebook page view:**
- Problem: See "No pagination" under Tech Debt — every visit to `/[slug]` fetches all restaurants (with three nested join selects) regardless of applied filters, then filters cuisine/style client-side after the round trip.
- Files: `src/app/[slug]/page.tsx:35-76`
- Cause: Supabase/PostgREST's query builder doesn't directly support "restaurants where a related join-table row matches X" without either an RPC/view or `filter()` on the embedded resource; the code opted for JS filtering instead.
- Improvement path: Use `.select(...).filter("restaurant_cuisines.cuisine_id", "eq", id)` (PostgREST embedded-resource filtering) or a Postgres view/RPC that pre-joins and filters server-side, combined with `.range()` pagination.

**Duplicated auth/profile fetch on every navigation:**
- Problem: `src/components/header.tsx:28-40` independently calls `supabase.auth.getUser()` and then a separate `profiles` select in a `useEffect`, on the client, on every page — in addition to every server component (`dashboard/page.tsx`, `admin/page.tsx`, `[slug]/restaurant/[id]/page.tsx`, etc.) independently calling `supabase.auth.getUser()` server-side. There is no shared request-level cache/memoization (e.g. React `cache()`) wrapping these calls.
- Files: `src/components/header.tsx:28-40`, plus every page under `src/app/**` that calls `supabase.auth.getUser()`
- Cause: Each Server Component and the client-only `Header` independently create their own Supabase client and issue their own `auth.getUser()` + `profiles` round trip.
- Improvement path: Wrap `createClient()`/`getUser()`/profile-fetch in a `React.cache()`-memoized helper for server components, and pass user/profile down from a layout instead of having `Header` re-fetch client-side (this also fixes the auth-flicker issue below).

**Client-rendered `Header` causes auth-state flicker on every page load:**
- Problem: `src/components/header.tsx` is a client component that fetches `user`/`profile` in `useEffect` (line 28-40), so it always renders the logged-out state first, then flashes to the logged-in state once the client-side fetch resolves.
- Files: `src/components/header.tsx:18-46`
- Cause: `Header` is rendered from `src/app/layout.tsx:25` (a Server Component) but is itself `"use client"` with no server-provided initial auth state.
- Improvement path: Fetch the user/profile in `layout.tsx` (server-side, already-available via cookies) and pass as props to `Header`, or use a server component with a client-only interactive dropdown island.

## Fragile Areas

**Multi-step restaurant save is not transactional:**
- Files: `src/components/restaurant-form.tsx:187-292` (`handleSubmit`)
- Why fragile: A single form submission performs up to 6 sequential, independently-awaited Supabase calls: insert/update `restaurants`, upload image to Storage, update `image_url`, then delete+insert for each of `restaurant_cuisines`, `restaurant_styles`, `restaurant_tags` (lines 219-284). There is no database transaction or rollback — if the network drops or an RLS check fails partway through (e.g. after the restaurant row is created but before the cuisine join rows are inserted), the result is an orphaned restaurant with missing/partial associations, silently inconsistent with the "at least one cuisine required" validation performed only at the start (line 191-194).
- Safe modification: Any change to this flow should either wrap the writes in a Postgres RPC (single transaction) or add explicit compensating cleanup / retry logic on partial failure.
- Test coverage: None (see Test Coverage Gaps).

**Mutating a prop array in place (`cuisines.push`):**
- Files: `src/components/restaurant-form.tsx:154-166` (`handleAddCuisine`)
- Why fragile: `cuisines.push({ id: data.id, name: newCuisine.trim() })` (line 163) directly mutates the `cuisines` prop array passed in from the parent server component, instead of treating it as immutable. It happens to "work" because a sibling `setSelectedCuisines` call triggers a re-render that picks up the mutated array by reference, but this pattern breaks if React ever memoizes this list (`React.memo`, `useMemo`) or if `cuisines` is reused/passed to multiple children.
- Safe modification: Replace with local state (`useState` copy of `cuisines`, appended immutably) rather than mutating the prop.
- Test coverage: None.

**Mutation error results are frequently ignored:**
- Files: `src/components/admin-user-list.tsx:25-37` (`approveUser`, `toggleAdmin` — neither destructures/checks `{ error }`), `src/components/restaurant-form.tsx:174-178` (`uploadImage` swallows the Storage error and silently falls back to the previous image with no user-facing message), `src/components/restaurant-form.tsx:294-303` (`handleArchive` — no error check before `router.push`)
- Why fragile: If an RLS policy blocks the operation (e.g. the admin-recursion bug above), or a network error occurs, these functions call `router.refresh()`/`router.push()` regardless, giving the user no indication the action failed. The UI will look like the action "worked" (e.g. approve button click does nothing, but no error is shown) while the underlying state is unchanged.
- Safe modification: Destructure `{ error }` from every mutation and surface it in the UI (toast/inline message) before proceeding.
- Test coverage: None.

**No centralized data-access layer:**
- Files: All of `src/app/**/page.tsx`, `src/components/restaurant-form.tsx`, `src/components/admin-user-list.tsx`
- Why fragile: Every page/component constructs its own Supabase client and writes its own raw `.from("...")` query with inline `select` strings (including repeated nested-join strings like `restaurant_cuisines(cuisine_categories(name))` duplicated across `src/app/[slug]/page.tsx`, `src/app/dashboard/page.tsx`, `src/app/[slug]/restaurant/[id]/page.tsx`, `src/app/dashboard/restaurant/[id]/edit/page.tsx`). A schema change (e.g. renaming a column, adding the half-star rating type) requires hunting down and updating every duplicated query string individually.
- Safe modification: Extract shared query builders/select-string constants per entity before making schema changes.
- Test coverage: None.

## Scaling Limits

**Full-table restaurant/tastebook fetches:**
- Current capacity: Fine at current scale (single-digit users, dozens of restaurants based on git history showing only 2 commits / early-stage project).
- Limit: Explicitly called out as a concern at "400+ restaurants" per the no-pagination issue above — response payload size and server-side JS filtering cost grow linearly with total restaurant count per tastebook, not with page size.
- Scaling path: Add `.range()` pagination and move cuisine/style filtering into the query (see Performance Bottlenecks).

**Single shared public Storage bucket, no CDN cache-busting strategy:**
- Current capacity: Fine for a handful of images.
- Limit: `upload(path, imageFile, { upsert: true })` (`src/components/restaurant-form.tsx:174-176`) overwrites the same path on re-upload; combined with `getPublicUrl(path)` (no cache-busting query param), browsers/CDNs may serve stale cached images after a restaurant's photo is changed.
- Scaling path: Append a version/timestamp to the stored path or query string on update, or set appropriate `Cache-Control` on upload.

## Dependencies at Risk

**Pre-1.0 / early-major dependencies:**
- `@base-ui/react` (`^1.3.0`) and `shadcn` CLI (`^4.0.6`) are both relatively new/actively-evolving packages per `package.json:12,22`. `@supabase/ssr` is at `^0.9.0` (pre-1.0), meaning breaking changes are possible on minor version bumps per semver convention for 0.x packages.
- Impact: `npm install`/`npm update` without a lockfile audit could pull in breaking changes to auth cookie handling (`@supabase/ssr`) or base UI primitives.
- Migration plan: Pin exact versions or review changelogs before upgrading `@supabase/ssr` and `@base-ui/react` given their pre-1.0/early-major status; `package-lock.json` is committed (`package-lock.json`), which mitigates unintentional drift.

## Missing Critical Features

**No half-star rating support:**
- Problem: Product requirement is 0.5-step ratings across all five criteria; current schema/UI only support integer 1-5 (see Tech Debt above).
- Blocks: Any rating precision finer than a whole star; also blocks accurate averaging/sorting once the requirement lands, since `Math.round(r.rating_overall)` bucketing in `src/components/search-and-filter.tsx:136` assumes integers.

**No moderation/soft-hide mechanism beyond "archive":**
- Problem: The only content-lifecycle state for restaurants is `archived_at` (owner/admin-only visibility change via `RestaurantForm`'s Archive button, `src/components/restaurant-form.tsx:294-303,548-562`). There's no way for an admin to unpublish/hide an entire tastebook or a specific user's content without directly manipulating the DB, since `is_approved` only gates creation (see Security Considerations).
- Blocks: Content moderation workflows beyond per-restaurant archiving by the owner themselves.

## Test Coverage Gaps

**No automated tests exist anywhere in the codebase:**
- What's not tested: Everything — there is no test runner configured (`package.json:5-10` has no `test` script; no `jest.config.*`, `vitest.config.*`, `playwright.config.*`, or `cypress.config.*` found anywhere in the repo), and no `*.test.*`/`*.spec.*` files exist under `src/`.
- Files: N/A (absence is repo-wide)
- Risk: Every issue documented above (RLS recursion, TOCTOU races, non-transactional multi-step writes, silent error swallowing) would be readily caught by even minimal integration tests against a local Supabase instance, but none exist. Every change is a manual-QA-only change.
- Priority: High — especially before addressing the RLS recursion fix and the half-star rating migration, both of which are easy to regress without tests.

---

*Concerns audit: 2026-08-06*
