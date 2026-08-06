# Stack Research

**Domain:** Brownfield additions to a multi-user restaurant-rating platform (Next.js 16 / React 19 / Tailwind 4 / shadcn-on-Base-UI / Supabase)
**Researched:** 2026-08-07
**Confidence:** HIGH (most recommendations verified against official docs, package registries, or executed locally)

> **Scope:** This document covers ONLY what must be *added or changed* for this milestone. The existing stack (documented in `.planning/codebase/STACK.md`) stays. Nothing here proposes replacing Next.js, React, Tailwind, shadcn/Base UI, or Supabase.

---

## 🚨 Blocking Discovery — Read First

**New Supabase projects no longer issue `anon` / `service_role` keys.**

Per the official Supabase API-key timetable: *"New projects no longer have `anon` and `service_role` available for use"* and *"Projects restored from 1st November 2025 will no longer be restored with the legacy API keys."* Legacy keys are deleted entirely in **late 2026**.

The codebase currently reads `NEXT_PUBLIC_SUPABASE_ANON_KEY` in three files (`src/lib/supabase/client.ts:5`, `server.ts:8`, `middleware.ts:8`) with a non-null assertion — it will throw at runtime against a fresh project.

**Required change during the fresh-deployment phase:**

| Old | New |
|-----|-----|
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` (`eyJ...` JWT) | `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_...`) |
| `SUPABASE_SERVICE_ROLE_KEY` (unused today) | `SUPABASE_SECRET_KEY` (`sb_secret_...`) — needed for the import script |

The publishable key is a **drop-in replacement in the same argument position** — `createBrowserClient(url, publishableKey)` — and carries the same low privileges as `anon`. Supabase's own Next.js AI-prompt reference now uses `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, and the Vercel↔Supabase marketplace integration provisions exactly that variable name.

**Confidence: HIGH** (Supabase Docs + Supabase Discussion #29260 timetable + Vercel Marketplace variable list all agree).

---

## Recommended Stack

### Core Technologies (additions / version bumps)

| Technology | Version | Purpose | Why Recommended |
|------------|---------|---------|-----------------|
| `supabase` (CLI) | 2.111.0 | Migrations, type codegen, RLS tests, local DB | The only supported way to run `gen types` and `db push`. Install as a **devDependency** (`npm i -D supabase`) so the version is pinned in the lockfile — a global/brew install drifts between machines. |
| `@supabase/ssr` | **0.12.4** (from 0.9.0) | SSR cookie bridge | 0.12.x adds `setAll(cookiesToSet, headers)` — it passes cache headers so Vercel's CDN can't cache authenticated responses (PR #176). 0.12.1–0.12.4 fix server cookie write deduplication, domain-scoped deletion, and PKCE verifier flushing. All are real bugs you would otherwise hit on a fresh Vercel deploy. Not a breaking change: the extra `setAll` param is optional. |
| `@supabase/supabase-js` | 2.112.2 (from 2.99.1) | DB/Auth/Storage client | Kept in lockstep by `@supabase/ssr`; bumping avoids duplicate copies in the bundle. |
| PostgreSQL `numeric(2,1)` | — | Half-star rating storage | See "Half-Star Ratings" below. Verified: `postgres-meta` maps `numeric` → TypeScript `number` (`src/server/templates/typescript.ts:894`), so the generated `Database` type stays ergonomic. |
| `shadcn` (CLI) | 4.16.2 (from 4.0.6) | Component scaffolding | Base UI became shadcn's **default** primitive in July 2026 — the project's `base-nova` style is now the mainstream path, not a fringe choice. The v4 CLI adds the `registries` namespace field in `components.json`. |
| Python | 3.12–3.14 (venv) | PPTX extraction host | **Verified locally**: `python-pptx` 1.0.2 installs and round-trips a `.pptx` on Python 3.14.5 / macOS arm64. Use a throwaway `.venv` under `tools/` — this never ships to Vercel. |
| LibreOffice (headless) | current (`brew install --cask libreoffice`) | PPTX → PDF rendering | The only free, faithful renderer for PowerPoint layout on macOS/Linux. Needed because ratings are baked into slide graphics. |
| poppler (`pdftoppm`) | current (`brew install poppler`) | PDF → per-slide PNG | The reliable path to per-slide rasters. `soffice --convert-to png` on a multi-slide deck is unreliable; the PDF→`pdftoppm -r 150 -png` two-step is what every maintained wrapper (e.g. `pptx-export-slides`) actually does. *(Confidence: MEDIUM on the LibreOffice PNG caveat, HIGH on the two-step being the standard.)* |
| Node.js | 22 LTS or 24 LTS (pin it) | Runtime | Repo has **no** `engines` field and no `.nvmrc`. Pin one now so local, CI, and Vercel agree. Node ≥22.18 also unlocks the zero-dependency script runner below. |

### Supporting Libraries

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `python-pptx` | 1.0.2 | Extract slide text, tables, speaker notes, shape geometry, embedded image blobs | Phase: PPTX extraction. Stable but low-activity upstream (last push 2024-08); that is fine for a one-time job. |
| `markitdown` | 0.1.7 | Fast whole-deck → Markdown text dump | Phase: PPTX extraction, **first 10 minutes only**. Use it to see how much of the data is plain text before investing in the vision pipeline. `pip install 'markitdown[pptx]'`. Actively maintained (last release 2026-07-29). |
| Claude API (vision / PDF input) | current | Read star ratings baked into slide images | Phase: PPTX extraction. Accepts PDFs directly (max **32 MB request**, **600 pages**) and does visual analysis of charts/images — no OCR layer needed. Split the 400-slide deck into chunks and batch. |
| `csv-parse` | 7.0.2 | Parse the colleague's spreadsheet export in the import script | Phase: data import. **Verified locally** running under bare `node` with `{ columns: true, bom: true, delimiter: ';' }`. Node-native, streaming, zero-config TypeScript types. |
| `zod` | 4.4.3 | Validate + coerce every CSV row before insert | Phase: data import. 400 hand-maintained rows *will* contain `4,5` vs `4.5`, empty ratings, and typo'd cuisine names. Fail loudly at parse time, not at `INSERT` time. |
| `lucide-react` | 0.577.0 (already present) | `Star` / `StarHalf` icons | Phase: half-star UI. Already a dependency — no new package needed for the rating visuals. |
| `@base-ui/react` | ^1.3.0 → resolves 1.7.0 (already present) | `RadioGroup` + `Radio` primitives for the half-star **input** | Phase: half-star UI. `npx shadcn@latest add radio-group` pulls the `base-nova` variant, verified to import `@base-ui/react/radio` + `@base-ui/react/radio-group`. |
| shadcn `pagination` (base-nova) | registry | Pagination controls | Phase: pagination. `npx shadcn@latest add pagination` — exists in `base-nova`, depends only on `button`. |
| `nuqs` | 2.9.5 | Type-safe URL search-param state | Phase: pagination/filtering — **only if** the filter bar becomes multi-select-heavy. Supports Next ≥14.2 App Router with `NuqsAdapter` + server-side `createLoader`. Default to plain `searchParams` first. |
| `tweakcn` | web tool (free/OSS) | Generate Tailwind v4 `@theme` CSS-variable palettes | Phase: design overhaul. Operates purely on shadcn CSS variables (`--primary`, `--card`, …), so it is primitive-agnostic and works with `base-nova`/Base UI. *(Confidence: MEDIUM — Base UI compatibility inferred from the CSS-variable mechanism, not stated by the tool.)* |

### Development Tools

| Tool | Purpose | Notes |
|------|---------|-------|
| `node --env-file=.env.local scripts/x.mts` | Run the import script — **no `tsx`, no `ts-node`, no build step** | **Verified locally on Node 24.16.0**: bare `node` executes TypeScript with npm deps and `--env-file`. ⚠️ The file **must** be `.mts`, because `package.json` has no `"type": "module"` — a `.ts` file with ESM `import` fails with *"Make sure to set `type: module`"*. Caveat: no `tsconfig` path aliases (`@/…`) — use relative imports in scripts. |
| `supabase gen types typescript --linked > src/types/database.types.ts` | Kill the 27 `any`s | Add as `"db:types"` npm script. Replaces the hand-maintained `src/types/database.ts`. |
| `supabase test new` / `supabase test db` (pgTAP) | Prove the RLS fix actually works | Pair with `basejump-supabase_test_helpers` (`tests.create_supabase_user`, `tests.authenticate_as`, `tests.rls_enabled`) so tests read as "as user X, I see N rows" instead of manual JWT juggling. This is the single highest-value test investment in the milestone — the repo has zero tests today and RLS recursion is the known blocker. |
| `supabase db lint` + Dashboard Security Advisor | Catch `function_search_path_mutable` and RLS gaps | Run after the RLS hardening phase. |
| `vercel` CLI | 58.7.1 | `vercel link`, `vercel git connect`, `vercel env add`, `vercel env pull .env.local`, `vercel deploy --prod`. Also `vercel agent init` generates an `AGENTS.md` with deployment best practices. |

---

## Installation

```bash
# ── Node side (project root) ────────────────────────────────────────────────
npm i @supabase/supabase-js@^2.112 @supabase/ssr@^0.12      # version bumps
npm i -D supabase@^2.111                                     # Supabase CLI, pinned
npm i -D csv-parse@^7 zod@^4                                 # import script only
npx shadcn@latest add radio-group pagination                 # base-nova components

# optional, only if filter state gets complex
npm i nuqs@^2.9

# ── Deploy tooling (global) ─────────────────────────────────────────────────
npm i -g vercel@^58

# ── PPTX extraction (throwaway, tools/ dir, never deployed) ─────────────────
brew install --cask libreoffice
brew install poppler
python3 -m venv tools/.venv
tools/.venv/bin/pip install python-pptx 'markitdown[pptx]' pillow
```

**package.json scripts to add:**

```json
{
  "scripts": {
    "db:types": "supabase gen types typescript --linked > src/types/database.types.ts",
    "db:push": "supabase db push",
    "db:test": "supabase test db",
    "import:restaurants": "node --env-file=.env.local scripts/import-restaurants.mts"
  },
  "engines": { "node": ">=22.18" }
}
```

---

## Decision 1 — Half-Star Ratings

### Database: `numeric(2,1)` with an explicit value whitelist

```sql
ALTER TABLE public.restaurants
  DROP CONSTRAINT restaurants_rating_overall_check,
  ALTER COLUMN rating_overall TYPE numeric(2,1),
  ADD CONSTRAINT restaurants_rating_overall_check
    CHECK (rating_overall IN (1,1.5,2,2.5,3,3.5,4,4.5,5));
-- repeat for rating_cuisine / rating_service / rating_ambiance / rating_price
```

**Why `numeric(2,1)`:**
- Exact decimal — no float rounding surprises on `=` comparisons or `AVG()`.
- `postgres-meta` maps `numeric` → TS `number` (verified in source), so `supabase gen types` produces `rating_overall: number` — the app code keeps working unchanged.
- PostgREST serializes `numeric` as a JSON **number**, not a string. The known precision-loss caveat applies only to values far beyond JS-safe integers — irrelevant for 1.0–5.0.
- `IN (…)` whitelist beats a modulo expression: self-documenting, index-friendly, and it reads identically to the product requirement.
- The generated `fts` tsvector column (`migrations/001_initial_schema.sql:98-102`) derives from `name` and `notes` only, so it is **not** affected by the rating column type change. No index rebuild needed for search.

### Display: lucide `Star` + clipped overlay — replace the emoji

`src/components/rating-display.tsx:35` currently renders ⭐ emoji with `opacity-100 / opacity-20`. **Emoji cannot be half-filled.** Switch to two stacked `lucide-react` `<Star>` SVGs per position: an empty one, and a filled one wrapped in `overflow-hidden` with `style={{ width: '50%' }}`. This is the same technique every credible rating component uses and needs no new dependency.

### Input: build it in-house on Base UI `RadioGroup`

**There is no ready-made half-star *input* worth adopting.** Verified:

- `@smastrom/react-rating` (1.5.0): its own docs state fractional values are accepted **only** in `readOnly` mode; interactive ratings are integers. Also requires a CSS import. ❌
- **ReUI `rating`** (`https://reui.io/r/default/rating.json`): I read the actual registry source. Fractional **display** works (overlay + width %), but `editable` mode wires `onClick={() => handleStarClick(i)}` with whole-integer `i` — **no half-star input**. It is a bare `<div onClick>` with no radio semantics, no keyboard handling, no ARIA. The Base UI variant (`base-rating`) is auth-gated (HTTP 401 = premium). ❌
- MUI `Rating` supports `precision={0.5}` but pulling in Material UI alongside Base UI/Tailwind is a non-starter. ❌

**Recommended build:** `npx shadcn@latest add radio-group` → a `base-nova` `RadioGroup` over `@base-ui/react/radio`. Render 9 radios (`1, 1.5, … 5`) as 5 star glyphs, each star carrying two half-width hit zones. Base UI's `RadioGroup` gives you the hidden native input, arrow-key navigation, `data-checked`/`data-focused` styling hooks, and `Field.Root` validation integration for free. ~60 lines, fully accessible, zero new dependencies.

### Filter UX consequence

`src/app/[slug]/page.tsx:53-55` currently does `.in("rating_overall", ratings)` from comma-separated URL values. With 9 possible values, discrete checkboxes become noise. Switch to a single `.gte("rating_overall", min)` ("4+ Sterne") — fewer round trips, simpler URL, and it composes cleanly with the new pagination.

---

## Decision 2 — PPTX Extraction Pipeline

Prior extraction attempts *"funktionierten nur teilweise"* because the ratings are graphics, not text. The fix is **not a better parser — it's a vision model.**

```
deck.pptx
  ├─ python-pptx ──────────► slide_index.csv   (slide #, title, all text runs, tables, notes)
  │                          + media/*.png     (shape.image.blob for embedded pictures)
  └─ soffice --headless --convert-to pdf
        └─ pdftoppm -r 150 -png ──► slide-001.png … slide-4NN.png
                                    │
                                    └─► Claude vision ──► ratings.csv (5 criteria per slide)
                                                          merged on slide # with slide_index.csv
                                                                   │
                                                                   ▼
                                                          Google Sheet template
                                                          (colleague reviews / fills gaps)
```

**Why this shape:**
- `python-pptx` reliably nails the *text* half (names, addresses, notes, tables) and gives you a stable slide index to join on. Do this first — it may cover 70% of the columns.
- `markitdown` as a 10-minute reconnaissance step: dump the deck to Markdown, count how many restaurants have machine-readable ratings. If most do, the vision step shrinks dramatically.
- Rasterize via **PDF**, not `--convert-to png`, and not `shape.image.blob` alone: many decks draw stars as grouped autoshapes with no image blob at all. A rendered slide always contains the visual truth.
- **Claude vision, not OCR.** Tesseract/EasyOCR/PaddleOCR read *glyphs of text*. A row of ⭐⭐⭐⯪ is a shape, not text — OCR returns nothing or garbage. Claude reads both the stars and any adjacent numerals in one pass. The API also accepts the converted PDF directly (32 MB / 600 pages per request), which removes the rasterization step entirely if the PDF stays under budget.
- **Always route through a human-editable spreadsheet.** Vision extraction over 400 slides will have a few percent error rate. The colleague reviewing a Google Sheet is faster and cheaper than debugging the extractor, and PROJECT.md already plans for this ("Spreadsheet-Vorlage zur Nachpflege").

**Rejected:** `docling` (2.118.0) and `unstructured` (0.25.2) — both actively maintained and genuinely good, but they are heavyweight ML document-understanding pipelines optimized for PDF/RAG ingestion at scale. For one deck, one time, they add a multi-GB model download and a new mental model without beating `python-pptx` + vision on accuracy for star glyphs. **Confidence: MEDIUM** (assessment, not benchmarked on this deck).

---

## Decision 3 — CSV Import into Supabase

**Recommended: a standalone Node script using the secret key.**

`scripts/import-restaurants.mts`, run with `npm run import:restaurants`:

1. `csv-parse/sync` → rows (set `bom: true`; auto-detect or configure `delimiter`)
2. `zod` schema → validate + coerce (`"4,5"` → `4.5`, `""` → `null`, trim whitespace)
3. `createClient<Database>(url, process.env.SUPABASE_SECRET_KEY!)` → bypasses RLS
4. Upsert lookup rows (`cuisine_categories`, `style_categories`, `tags`) by `name`, build name→id maps
5. Insert `restaurants` in batches of ~100 with a stable natural key so re-runs are idempotent
6. Insert the three m:n join tables from the resolved id maps

**Why a script and not the alternatives:**

| Alternative | Why not |
|-------------|---------|
| Supabase Dashboard CSV import | Single-table only. Cannot resolve the 3 many-to-many join tables or map `tastebook_id`. Fine for a flat staging table, useless for the real schema. |
| Server Action + upload UI | The import is explicitly a **one-time** operation (PROJECT.md: *"Einmaliger Vorgang"*). Building an upload UI costs a phase, adds a Vercel function timeout risk on 400 rows × 4 tables, and requires putting the secret key into the deployed runtime. Pure downside. |
| `supabase/seed.sql` | Seed only runs on `db reset` / `db push --include-seed`. It would re-wipe/re-run in ways you don't want after go-live, and 400 rows of hand-written SQL is unreviewable. |
| `psql \copy` into a staging table | Viable **fallback** if the script fights the data. Load raw CSV into `import_staging`, normalize with SQL, then drop the table. Keep this in your back pocket. |
| `pgloader` | Designed for MySQL/SQLite→Postgres migrations. Massive overkill. |

**Secret-key hygiene:** `SUPABASE_SECRET_KEY` goes in `.env.local` (already gitignored via `.env*`), **never** with a `NEXT_PUBLIC_` prefix, **never** imported from anything under `src/`, and **never** added to the Vercel project. Supabase's secret keys additionally self-defend — they return HTTP 401 if used from a browser User-Agent.

**Spreadsheet format — pick Google Sheets, not Excel.** Excel on a German-locale machine exports CSV with `;` delimiters and `,` decimal separators; Google Sheets' *File → Download → CSV* gives UTF-8 / comma-delimited / dot-decimal. You can also read a link-shared sheet directly via its `…/export?format=csv&gid=0` URL and skip the file-emailing loop entirely. *(Confidence: MEDIUM on the export-URL trick, HIGH on the locale-delimiter hazard being real.)* Either way, set `delimiter` explicitly in `csv-parse` and validate the first row before trusting the file.

---

## Decision 4 — Typed Supabase Client

Replace the hand-maintained `src/types/database.ts` (currently drifting, and the reason for 27 `any`s):

```bash
npx supabase link --project-ref <new-ref>
npm run db:types    # supabase gen types typescript --linked > src/types/database.types.ts
```

Then thread the type through all three client factories:

```ts
import type { Database } from '@/types/database.types'
createBrowserClient<Database>(url, publishableKey)
createServerClient<Database>(url, publishableKey, { cookies: { getAll, setAll } })
```

**Sequencing note:** run `db:types` **after** the half-star migration and **after** the `is_admin()` migration, so the generated types reflect `numeric` ratings and the new function. Regenerating is a one-line command — do it at the end of every schema-touching phase, not once at the start.

Optional: a scheduled GitHub Action re-running `gen types` (Supabase documents this pattern). **Skip it for v1** — with a single developer and no CI, a manual `npm run db:types` is enough, and CI setup is not in scope.

---

## Decision 5 — Fresh Supabase + Vercel Deployment

```bash
# Supabase
npx supabase init                              # creates supabase/config.toml (repo has none today)
npx supabase login
npx supabase link --project-ref <new-ref>
npx supabase db push                           # applies 001_initial_schema.sql + new migrations
npx supabase gen types typescript --linked > src/types/database.types.ts

# Vercel
vercel login
vercel link
vercel git connect                             # attaches github.com/mrballer/tastebook
vercel env add NEXT_PUBLIC_SUPABASE_URL production
vercel env add NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY production
vercel env pull .env.local                     # mirror into local dev
vercel deploy --prod
```

**On the Vercel↔Supabase Marketplace integration:** it auto-provisions and syncs `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, and the `POSTGRES_*` connection strings into the Vercel project. Convenient — but it creates a **Vercel-managed Supabase resource** with billing routed through Vercel. Given PROJECT.md's constraint that the accounts are being set up fresh and deliberately, **create the Supabase project directly at supabase.com and set the two env vars manually.** Two variables is not worth ceding account ownership and billing. *(Confidence: HIGH on what the integration does; the recommendation is a judgement call.)*

**On `vercel.ts`:** Vercel now supports a TypeScript project config (`vercel.ts` + `@vercel/config` 0.3.2) that executes at build time; it is the recommended path for new projects with complex config, and you may have **either** `vercel.ts` **or** `vercel.json`, never both. **Do not add either.** This app is zero-config Next.js — `next.config.ts` is effectively empty and there are no rewrites, redirects, crons, or custom headers. Adding `vercel.ts` would be config for config's sake. Revisit only if a custom domain, cron, or security header set appears.

**Pin the runtime.** Add `"engines": { "node": ">=22.18" }` and a `.nvmrc`. The repo currently guarantees nothing, and the import script's bare-`node`-runs-TypeScript trick has a hard Node floor.

---

## Decision 6 — Pagination & Server-Side Filtering

**Do not over-engineer. 400 rows is small.**

```ts
const PAGE_SIZE = 24
const from = (page - 1) * PAGE_SIZE

const { data, count } = await supabase
  .from('restaurants')
  .select('id, name, image_url, rating_overall, …', { count: 'exact' })
  .eq('tastebook_id', tastebookId)
  .is('archived_at', null)
  .gte('rating_overall', minRating)
  .order('rating_overall', { ascending: false })
  .range(from, from + PAGE_SIZE - 1)
```

- **`count: 'exact'` is correct here.** Supabase's own dashboard only falls back to `reltuples` estimates above ~50K rows. At 400 rows an exact count is free.
- **No keyset/cursor pagination.** Offset pagination degrades at tens of thousands of rows. You are two orders of magnitude away.
- **Next.js 16 `searchParams` is a Promise** — `const sp = await searchParams`. The existing `src/app/[slug]/page.tsx` already handles this; extend it with `page` and `min_rating`.
- **Many-to-many filters:** use PostgREST inner embeds — `.select('*, restaurant_cuisines!inner(cuisine_id)').in('restaurant_cuisines.cuisine_id', ids)`. This behaves like an `EXISTS` filter and composes with `count: 'exact'`.
- **Escape hatch:** if cuisine + style + tag + FTS + sort + pagination make the query-builder chain unreadable, move it into a Postgres RPC (`search_restaurants(...)`) returning rows plus a total. One round trip, testable with pgTAP, and the German `tsvector` search stays server-side where the GIN index lives.
- **Add indexes** on `restaurants(tastebook_id, archived_at)` and `restaurants(tastebook_id, rating_overall DESC)`. Supabase's RLS performance guidance is explicit that unindexed policy/filter columns are the dominant cost.
- **`nuqs` is optional.** Reach for it only when you have ≥3 multi-select filters and want type-safe two-way URL binding without hand-rolling serializers. Start with plain `searchParams` + `<Link>`.

---

## Decision 7 — RLS Hardening

### The `is_admin()` helper

```sql
CREATE SCHEMA IF NOT EXISTS private;

CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = (SELECT auth.uid()) AND role = 'admin'
  );
$$;

REVOKE EXECUTE ON FUNCTION private.is_admin() FROM public, anon;
GRANT  EXECUTE ON FUNCTION private.is_admin() TO authenticated;
```

Then rewrite `migrations/001_initial_schema.sql:210-221` to call `(SELECT private.is_admin())` instead of sub-selecting `profiles` inside a `profiles` policy.

**Four things that matter, in order:**

1. **Put it in a non-exposed schema.** Supabase docs are unambiguous: *"Security-definer functions should never be created in a schema in the 'Exposed schemas'."* `private`, not `public`.
2. **`SET search_path = ''`** — mandatory hardening for any `SECURITY DEFINER` function; Supabase's linter flags its absence as `function_search_path_mutable`.
3. **Wrap `auth.uid()` in `(SELECT …)`** — this lets Postgres cache the result per-statement instead of per-row. Supabase documents this as the single biggest RLS performance lever.
4. **`LANGUAGE sql` is fine — a widely-circulated blog claim to the contrary is wrong.** Several 2026 posts assert that `LANGUAGE sql SECURITY DEFINER` functions get inlined by the planner, losing the definer context and reintroducing recursion. I checked the PostgreSQL source: `inline_function()` in `src/backend/optimizer/util/clauses.c:5361-5368` bails out immediately if `funcform->prosecdef` is set — **and** if the function has a non-null `proconfig` (which `SET search_path` creates). A `SECURITY DEFINER` SQL function is never inlined. Use `plpgsql` if you prefer it, but don't switch languages out of fear. **Confidence: HIGH (primary source).**

### Storage path scoping

Current policy (`001_initial_schema.sql:271-276`) allows any authenticated user to write any path. Upload paths are `${tastebookId}/${restaurantId}.${ext}`, so scope on the first folder segment:

```sql
CREATE POLICY "Owners upload to their own tastebook folder"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'restaurant-images'
  AND EXISTS (
    SELECT 1 FROM public.tastebooks t
    WHERE t.id::text = (storage.foldername(name))[1]
      AND t.owner_id = (SELECT auth.uid())
  )
);
```

Mirror it for `UPDATE` and `DELETE`. Keep the bucket public for `SELECT` — the site is intentionally a public rating book, so signed URLs would only add latency.

### Rejected alternative: Custom Access Token Hook (JWT role claims)

Supabase documents putting `role` into the JWT via a Custom Access Token Hook, letting policies read `auth.jwt() ->> 'user_role'` with zero DB lookups. Genuinely faster — and wrong for this milestone. It requires a hook function with `supabase_auth_admin` grants and strict revocations, a `role_permissions` lookup table, and it introduces **token staleness**: promoting a user to admin doesn't take effect until their access token refreshes. For a site with a handful of owners and one admin, `is_admin()` behind an index is instant and has no stale-permission failure mode. Revisit if the admin panel ever becomes hot-path.

### Verify with pgTAP, don't assume

```bash
npx supabase test new rls_admin_no_recursion
npx supabase test db
```

The RLS recursion bug is PROJECT.md's *"Kritischer Blocker."* A pgTAP test that authenticates as an admin and selects from `profiles` is the only thing that proves it's actually dead — and it costs about 20 lines.

---

## Decision 8 — Design Overhaul Tooling

| Need | Recommendation |
|------|----------------|
| 2–3 clickable directions | Build them as **real throwaway routes** (`/design/a`, `/design/b`, `/design/c`) rendering the homepage + a tastebook page with real data. Clickable beats static mockups, and the winner's CSS is already written. Delete the losers. |
| Palette / radius / shadow variations | **tweakcn** → exports Tailwind v4 `@theme` CSS variables straight into `src/app/globals.css`. Each direction = one variable block. |
| Component refresh | `npx shadcn@latest add …` at CLI 4.16.2. Base UI is shadcn's default since July 2026, so `base-nova` items are first-class. Useful additions for a rating site: `card`, `badge`, `skeleton`, `empty`, `input-group`, `field` (all confirmed present in the `base-nova` registry). |
| Typography direction | `next/font/google` variable fonts (already the pattern in `src/app/layout.tsx`). Swapping Inter for a serif display face is a one-line, zero-runtime-cost lever. |
| Restaurant images | Introduce `next/image` with:<br>`images: { remotePatterns: [new URL('https://<ref>.supabase.co/storage/v1/object/public/restaurant-images/**')] }`<br>⚠️ **Next.js 16 restricts `images.qualities` to `[75]` by default** — any other `quality` prop must be allowlisted. Default `minimumCacheTTL` is 14400s (4h); raise it for immutable restaurant photos. |
| ❌ **v0.dev** | Generates Radix-based shadcn markup. This project is on Base UI (`base-nova`). Every generated component needs manual primitive translation — you'd spend the savings on conversion. Use it for *layout inspiration only*, never paste output. |

---

## Alternatives Considered

| Recommended | Alternative | When to Use Alternative |
|-------------|-------------|-------------------------|
| `numeric(2,1)` ratings | `smallint` storing halves ×2 (values 2–10) | Only if you needed millions of rows and cared about 1 byte vs 2. Makes every SQL query, CHECK constraint, and dashboard read unintelligible. Not worth it at 400 rows. |
| In-house Base UI star input | ReUI `rating` | Fine as a **read-only** display component if you don't want to write the overlay yourself. Never for input. |
| `csv-parse` | `papaparse` 5.5.4 | If you later build a browser-side CSV upload UI — papaparse runs in the browser and streams large files. Unnecessary for a Node script. |
| `csv-parse` (CSV) | `read-excel-file` 9.3.5 / `write-excel-file` 4.1.1 | If the colleague insists on `.xlsx` round-trips. Both are actively maintained (2026 releases), unlike `exceljs` (last published 2024-12). |
| bare `node *.mts` | `tsx` 4.23.9 | If the script needs `@/` tsconfig path aliases, decorators, or enums — none of which a CSV importer needs. |
| Claude vision | `pytesseract` / `paddleocr` / `easyocr` | Only if the ratings turn out to be **numerals rendered as images** rather than star glyphs. Run `markitdown` first to find out. |
| `python-pptx` + LibreOffice | `docling` 2.118.0 / `unstructured` 0.25.2 | If this became a recurring, multi-format ingestion pipeline. It's explicitly a one-time job. |
| Manual Vercel env vars | Vercel↔Supabase Marketplace integration | If you want billing consolidated under Vercel and don't mind a Vercel-managed Supabase resource. |
| `is_admin()` SECURITY DEFINER | Custom Access Token Hook (JWT claims) | At high read volume where the per-statement `profiles` lookup shows up in query plans. Accept token staleness on role changes. |
| plain `searchParams` | `nuqs` 2.9.5 | Once you have 3+ multi-select filters with client-side interactivity that must survive refresh and back/forward. |

---

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| `xlsx` (SheetJS on npm) | npm is frozen at **0.18.5** with two unpatched HIGH advisories — GHSA-5pgg-2g8v-p4x9 (ReDoS, `< 0.20.2`) and GHSA-4r6h-8v6p-xvw6 (prototype pollution, `< 0.19.3`) — both reporting `first_patched_version: null` on npm because SheetJS ships ≥0.19 only from `cdn.sheetjs.com`. `npm i xlsx` installs known-vulnerable code. | CSV via `csv-parse`, or `read-excel-file` / `write-excel-file` |
| `@smastrom/react-rating` | Fractional values are `readOnly`-only per its own docs — it cannot satisfy the half-star **input** requirement. Also forces a global CSS import. | In-house Base UI `RadioGroup` star input |
| ReUI `rating` for input | Verified from registry source: `editable` emits whole integers only; renders a bare `<div onClick>` with no radio semantics, no keyboard support, no ARIA. The Base UI variant is paywalled (HTTP 401). | In-house Base UI `RadioGroup` star input |
| Emoji ⭐ for rating display | Cannot be half-filled. The current `opacity-100/opacity-20` trick in `rating-display.tsx:35` has no half state. | Two stacked `lucide-react` `<Star>` SVGs with an `overflow-hidden` width clip |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | A Supabase project created today has no `anon` key. The app throws at runtime. | `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (`sb_publishable_…`) |
| `SUPABASE_SECRET_KEY` in Vercel env | The import is a one-time local operation. A secret key in the deployed runtime is permanent blast radius for zero benefit. | `.env.local` only; never `NEXT_PUBLIC_`; never imported from `src/` |
| `vercel.json` **and** `vercel.ts` | Vercel permits exactly one. And this zero-config Next.js app needs neither. | No Vercel config file |
| Supabase Dashboard CSV import | Single-table. Cannot populate `restaurant_cuisines` / `restaurant_styles` / `restaurant_tags` or resolve `tastebook_id`. | The `.mts` import script |
| Server Action for the import | One-time operation. Costs a UI phase, risks function timeouts, and drags the secret key into production. | The `.mts` import script |
| `soffice --convert-to png` on the full deck | Unreliable for multi-slide decks; every maintained wrapper routes through PDF. | `soffice --convert-to pdf` → `pdftoppm -r 150 -png` |
| Tesseract / EasyOCR / PaddleOCR for star ratings | OCR recognizes text glyphs. A star row is a shape — OCR returns nothing usable. | Claude vision on rendered slides or the converted PDF |
| `.ts` extension for the import script | `package.json` has no `"type": "module"`; bare `node` rejects ESM `import` in `.ts` with *"Make sure to set type: module"*. **Verified locally.** | `scripts/import-restaurants.mts` |
| `v0.dev` output pasted directly | Emits Radix-based shadcn; this project is Base UI / `base-nova`. | shadcn CLI + tweakcn; v0 for inspiration only |
| Keyset/cursor pagination | 400 rows. Offset pagination is correct and simpler. | `.range()` + `count: 'exact'` |
| Scheduled `gen types` GitHub Action | No CI exists; single developer. Ceremony without payoff. | `npm run db:types` after each schema migration |

---

## Stack Patterns by Variant

**If the PPTX turns out to be mostly machine-readable text (check with `markitdown` first):**
- Skip LibreOffice, poppler, and the vision pass entirely
- `python-pptx` → spreadsheet → colleague fills only the rating gaps by hand
- Saves an entire phase — **run the `markitdown` reconnaissance before planning the extraction phase in detail**

**If the deck's PDF export stays under 32 MB:**
- Skip `pdftoppm` and send the PDF directly to the Claude API as a document block (600-page ceiling covers 400+ slides)
- One fewer tool, one fewer failure mode

**If the colleague can only produce Excel, not Google Sheets:**
- Expect `;` delimiters and `,` decimals from a German-locale Excel
- Set `delimiter: ';'` + `bom: true` in `csv-parse` and normalize decimals in the zod coercion step
- Or accept `.xlsx` directly with `read-excel-file` and skip CSV entirely

**If filter combinations make the PostgREST chain unreadable:**
- Move the whole list query into an RPC: `create function search_restaurants(p_tastebook uuid, p_q text, p_min_rating numeric, p_cuisines uuid[], p_page int) returns table(...)`
- One round trip, keeps the German `tsvector` + GIN index server-side, and becomes directly pgTAP-testable

---

## Version Compatibility

| Package A | Compatible With | Notes |
|-----------|-----------------|-------|
| `@supabase/ssr` 0.12.4 | `@supabase/supabase-js` ≥2.110 | 0.12.4 is built against 2.110.9; bump both together. `setAll` gains an optional second `headers` arg — existing 2-arg implementations still compile. |
| `@base-ui/react` 1.7.0 | React 19.2.3, shadcn `base-nova` | ✅ The canonical package is `@base-ui/react` (1.7.0). The older `@base-ui-components/react` is stalled at `1.0.0-rc.0` — do **not** switch to it. |
| shadcn CLI 4.16.2 | `components.json` with `style: base-nova` | Base UI is the CLI default since July 2026. `base-nova` registry items (`radio-group`, `pagination`, `slider`, `field`, …) all resolve. |
| Next.js 16.3.0 | React 19.2.3, Tailwind 4.3.3 | Repo is on Next 16.1.6; 16.3.0 is current. `searchParams` is async. `images.qualities` defaults to `[75]` and must be widened explicitly. |
| Node 24.16.0 | TypeScript `.mts` scripts, `--env-file` | **Verified locally**: runs `.mts` with npm deps and loads `.env.local`, no flags, no `tsx`. `.ts` fails without `"type": "module"`. No tsconfig path-alias resolution. |
| Python 3.14.5 | `python-pptx` 1.0.2 | **Verified locally** on macOS arm64: installs clean, creates and reads a `.pptx`. |
| `supabase` CLI 2.111.0 | `gen types typescript --linked`, `db push`, `test db` | Docs require ≥1.8.1 for `gen types`; 2.x is current. |
| PostgREST / `numeric` | `postgres-meta` → TS `number` | Verified in `postgres-meta` source: `['int2','int4','int8','float4','float8','numeric'] → 'number'`. |
| PostgreSQL SECURITY DEFINER | `LANGUAGE sql` **or** `plpgsql` | Verified in PostgreSQL source (`clauses.c:5361-5368`): `prosecdef` and non-null `proconfig` both block SQL-function inlining. No recursion risk from `LANGUAGE sql`. |

---

## Confidence Summary

| Recommendation | Confidence | Basis |
|----------------|------------|-------|
| Publishable-key migration required for new projects | **HIGH** | Supabase Docs + Discussion #29260 timetable + Vercel Marketplace variable list |
| `numeric(2,1)` → TS `number` | **HIGH** | `postgres-meta` source read directly |
| SECURITY DEFINER SQL functions are not inlined | **HIGH** | PostgreSQL source read directly |
| `xlsx` npm is unpatched-vulnerable | **HIGH** | GitHub Advisory API + npm registry (0.18.5 is `latest`) |
| `@smastrom/react-rating` / ReUI unfit for half-star input | **HIGH** | Official docs + ReUI registry JSON source read directly |
| `node *.mts` runs the import script with no toolchain | **HIGH** | Executed locally on Node 24.16.0 |
| `python-pptx` works on Python 3.14 | **HIGH** | Executed locally in a fresh venv |
| shadcn `base-nova` has `radio-group` / `pagination` on Base UI | **HIGH** | Registry JSON fetched and inspected |
| Next.js 16 `images.qualities` default `[75]` | **HIGH** | Next.js 16.3.0 official docs |
| Vercel CLI command surface | **HIGH** | Vercel docs, last updated 2026-07-29 |
| `count: 'exact'` fine at 400 rows | **HIGH** | Supabase Studio's own 50K threshold logic |
| LibreOffice direct PNG unreliable for multi-slide | **MEDIUM** | Corroborated by tooling behaviour, not by an explicit LibreOffice doc statement. The PDF two-step is unambiguously the standard. |
| Claude vision > OCR for star glyphs | **MEDIUM** | Reasoned from how OCR works + Claude PDF/vision capability docs; not benchmarked on this deck |
| tweakcn works with Base UI | **MEDIUM** | Inferred from shadcn's CSS-variable theming model; tweakcn does not state Base UI support |
| Google Sheets `export?format=csv` URL trick | **MEDIUM** | Widely used pattern; not verified against a live sheet in this session |
| `docling`/`unstructured` are overkill here | **MEDIUM** | Judgement from scope + maintenance profile; not benchmarked |

---

## Sources

**Context7:**
- `/supabase/supabase` — type generation, PostgREST joins/`!inner`, pagination/count strategy
- `/websites/base-ui_react` — `RadioGroup` / `Radio.Root` API, data attributes, `render` prop

**Primary source code (read directly — highest confidence):**
- `supabase/postgres-meta` → `src/server/templates/typescript.ts:894` — pg type → TS type mapping
- `postgres/postgres` → `src/backend/optimizer/util/clauses.c:5361-5368` — SQL function inlining rules
- `https://reui.io/r/default/rating.json` — ReUI Rating component source
- `https://ui.shadcn.com/r/styles/base-nova/{radio-group,pagination}.json` — base-nova registry items

**Official documentation:**
- Supabase — [API keys](https://supabase.com/docs/guides/api/api-keys), [Migrating to new API keys](https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys), [Generating types](https://supabase.com/docs/guides/api/rest/generating-types), [Database migrations](https://supabase.com/docs/guides/deployment/database-migrations), [Import data](https://supabase.com/docs/guides/database/import-data), [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security), [Storage access control](https://supabase.com/docs/guides/storage/security/access-control), [Custom claims & RBAC](https://supabase.com/docs/guides/database/postgres/custom-claims-and-role-based-access-control-rbac), [pgTAP extended](https://supabase.com/docs/guides/local-development/testing/pgtap-extended), [Next.js Auth AI prompt](https://supabase.com/docs/guides/getting-started/ai-prompts/nextjs-supabase-auth)
- Supabase Discussion [#29260](https://github.com/orgs/supabase/discussions/29260) — API key deprecation timetable
- `supabase/ssr` [GitHub releases](https://github.com/supabase/ssr/releases) — 0.10 → 0.12.4 changelog
- Next.js 16.3.0 — [Image component](https://nextjs.org/docs/app/api-reference/components/image), [images config](https://nextjs.org/docs/app/api-reference/config/next-config-js/images)
- Vercel — [CLI overview](https://vercel.com/docs/cli), [vercel.ts](https://vercel.com/docs/project-configuration/vercel-ts), [Supabase Marketplace](https://vercel.com/marketplace/supabase)
- shadcn/ui — [Registry namespaces](https://ui.shadcn.com/docs/registry/namespace), [July 2026 — Base UI as the Default](https://ui.shadcn.com/docs/changelog/2026-07-base-ui-default)
- Claude — [PDF support](https://platform.claude.com/docs/en/build-with-claude/pdf-support)
- [nuqs installation](https://nuqs.dev/docs/installation)
- [microsoft/markitdown](https://github.com/microsoft/markitdown), [smastrom/react-rating](https://github.com/smastrom/react-rating), [PedroLopes/pptx-export-slides](https://github.com/PedroLopes/pptx-export-slides)

**Registries (versions verified 2026-08-07):**
- npm — `supabase@2.111.0`, `vercel@58.7.1`, `@supabase/ssr@0.12.4`, `@supabase/supabase-js@2.112.2`, `@base-ui/react@1.7.0`, `shadcn@4.16.2`, `next@16.3.0`, `tailwindcss@4.3.3`, `csv-parse@7.0.2`, `zod@4.4.3`, `nuqs@2.9.5`, `papaparse@5.5.4`, `xlsx@0.18.5`, `read-excel-file@9.3.5`, `@smastrom/react-rating@1.5.0`
- PyPI — `python-pptx@1.0.2`, `markitdown@0.1.7`, `docling@2.118.0`, `unstructured@0.25.2`
- GitHub Advisory Database — `xlsx` advisories GHSA-5pgg-2g8v-p4x9, GHSA-4r6h-8v6p-xvw6

**Locally executed verifications (macOS arm64, Node 24.16.0, Python 3.14.5):**
- `python-pptx` 1.0.2 create + read round-trip on Python 3.14.5 → ✅
- `node script.mts` with `csv-parse` and `@supabase/supabase-js` imports, no transpiler → ✅
- `node script.ts` (non-`.mts`) with ESM imports → ❌ fails, `"type": "module"` required
- `node --env-file=.env.local script.mts` → ✅

---
*Stack research for: Tastebook — half-star ratings, PPTX→CSV import, fresh deployment, design overhaul, pagination, RLS hardening*
*Researched: 2026-08-07*
