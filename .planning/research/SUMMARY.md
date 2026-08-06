# Project Research Summary

**Project:** Tastebook — half-star ratings, PPTX→CSV import, fresh deployment, design overhaul, pagination, RLS hardening
**Domain:** Web-first, single-curator, publicly readable restaurant-rating collection (brownfield Next.js 16 / React 19 / Tailwind 4 / shadcn-on-Base-UI / Supabase)
**Researched:** 2026-08-07
**Confidence:** HIGH

## Executive Summary

Tastebook is not a crowd-aggregating discovery app like Beli or Google Maps — it's closer to a Letterboxd profile or an Eater 38 guide: one trusted curator's 400+ absolute, multi-criteria ratings, made public and beautiful. Every recommendation below follows from that framing: features that dilute the single-author voice (crowd averages, pairwise ranking, gamification) are explicit anti-features, while a strong curator identity, an auditable 5-criteria breakdown, and a fast, deep-linkable browse experience are the actual product.

The four research streams converge on one structural insight: **this milestone is not six independent features, it is one schema decision plus one data-access-boundary decision, with everything else downstream.** The app has never been deployed to production — no database anywhere carries this schema — which makes right now the *only* free moment to squash the buggy `001_initial_schema.sql` into a single clean baseline: `numeric(2,1)` half-star columns with a step CHECK, a recursion-free `private.is_admin()`/`owns_tastebook()` pair, path-scoped storage policies (including the missing DELETE), join-table reverse indexes, and a collision-proof signup trigger — all in one migration, correctly timestamped so `supabase db push` doesn't silently skip it. Every subsequent decision (typed client, half-star UI, server-side filtering, the import) builds on that single migration being right the first time, because after the first `db push` every fix becomes a forward migration instead of a free edit.

The second convergence is architectural: replace the current pattern (browser writes directly against Supabase with RLS as the only check, filtering done in JavaScript after a full fetch) with a `server-only` Data Access Layer + Server Actions + two Postgres RPCs (`search_restaurants`, `tastebook_facets`). This single boundary simultaneously fixes centralized auth (Next.js 16 docs are explicit that neither layouts nor proxy are a security boundary), server-side pagination, transactional multi-table writes, and — critically — gives the one-time import script the *same* validation schema and *same* write path as the UI, so the 400 imported rows are guaranteed editable afterward. The main risks are the ones flagged as critical below: a Supabase API-key format change that breaks the app on a fresh project unless fixed early, a migration filename bug that silently deploys against an empty database, the half-star/design-overhaul coupling (the emoji rating glyphs physically cannot render halves, so this is one work item not two), pagination silently breaking today's client-computed filter-pill counts, and a PowerPoint data source whose ratings are partly baked into images — extraction accuracy must be measured on a real sample before the import pipeline is built around it.

## Key Findings

### Recommended Stack

The existing stack (Next.js 16 / React 19 / Tailwind 4 / shadcn-Base UI / Supabase) is correct and stays — research confirms a rewrite adds no value. The additions are targeted: version bumps to `@supabase/ssr`/`supabase-js` for real bug fixes, `numeric(2,1)` for ratings, a Python/LibreOffice/poppler throwaway toolchain for PPTX extraction feeding a Claude-vision pass (not OCR — a star row is a shape, not text), and a bare-`node` `.mts` import script requiring no build tooling.

**Core technologies:**
- `numeric(2,1)` (Postgres) — exact-decimal half-star storage — maps cleanly to TS `number` via `postgres-meta`, avoids float/`smallint`-doubling pitfalls
- `@supabase/ssr@0.12.4` (from 0.9.0) — fixes real cookie-write/CDN-caching bugs that would otherwise surface on the fresh Vercel deploy
- `supabase` CLI 2.111.0 (devDependency, pinned) — migrations, `gen types`, pgTAP RLS tests
- Claude API (vision/PDF input), not OCR — reads star glyphs baked into slide images; run `markitdown` first as 10-minute reconnaissance to see how much is plain text
- `python-pptx` + LibreOffice + poppler — one-time, throwaway `tools/.venv`, never deployed
- `csv-parse` + `zod` (Node, no `tsx`) — import script validation/coercion, shared with the app's form validation
- `lucide-react` `Star` (already present) + Base UI `RadioGroup` (already present) — in-house half-star display/input; no viable off-the-shelf half-star **input** component exists (verified: `@smastrom/react-rating` and ReUI `rating` are both read-only-fractional or integer-only on click)
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` / `SUPABASE_SECRET_KEY` — replaces `anon`/`service_role`, mandatory on any Supabase project created post-Nov-2025

### Expected Features

**Must have (table stakes):** half-star ratings (1.0–5.0, 0.5 steps, all 5 criteria) with SVG display that actually renders halves; numeric value shown alongside stars (German `4,5` formatting); server-side search/filter/sort/pagination with server-computed facet counts and result counts; removable filter chips + clear-all + empty state; deep-linkable URL-driven list state (already correct — preserve it); full-criteria restaurant detail; curator profile header (avatar, bio, KPIs — needs small `profiles` schema additions); mobile-responsive reading; a deliberate no-photo card variant (imported rows likely have no images); OG image previews per page; permanently-closed handling (`is_closed` already exists — surface it).

**Should have (differentiators):** featured-curator landing with an authored intro (the Eater-38 model — no competitor offers this); transparent 5-criteria scoring kept visually prominent; Overall rating that stays curator-entered, never auto-computed (a deliberate decision, zero code cost); derived Top-25 / Best-by-cuisine views (highest value-per-effort item not required for v1); the existing 40-cuisine taxonomy made a first-class browse axis; a `city` column captured at import time even if the filter UI ships later (schema gap: only free-form `address`, no `city`/`lat`/`lng`/`price_level` today — backfilling 400 rows later is brutal, this is the single highest-leverage decision in the research).

**Defer (v2+):** map view (needs geocoding — high cost); follows/activity feed/comments (comments carry a permanent moderation cost and should be last in any social backlog); pairwise/Beli-style ranking (incompatible with an already-rated 400-entry back catalogue); crowd-averaged ratings (destroys the single-curator premise); gamification; dish-level ratings; multiple tastebooks per user (already out of scope, schema is ready); a repeatable/self-serve import wizard (this import is explicitly one-time and developer-executed).

### Architecture Approach

Three architectural moves subsume the six milestone features: (1) one clean squashed schema migration, since nothing has ever been deployed; (2) one server-side data path — a `server-only` DAL + Server Actions + two `SECURITY INVOKER` RPCs (`search_restaurants`, `tastebook_facets`) replacing today's fetch-all-then-filter-in-JS pattern and the non-transactional multi-call restaurant save; (3) one shared domain module per cross-cutting concern (`lib/rating.ts` for 0.5-step arithmetic, `lib/validation/*.ts` for zod schemas), imported by the UI, the Server Actions, *and* the import script, so half-star logic and validation rules are never re-implemented three times.

**Major components:**
1. `src/lib/dal/**` (`server-only`) — the sole module touching `supabase/server.ts`; every function re-verifies auth; returns DTOs never raw rows; `React.cache()`-memoized session lookup
2. `public.*` RPCs (`SECURITY INVOKER`) — `search_restaurants`, `tastebook_facets`, `save_restaurant`; one round trip each, RLS still applies, directly pgTAP-testable
3. `private.*` functions (`SECURITY DEFINER`, non-exposed schema) — `is_admin()`, `owns_tastebook()`; recursion-free, `SET search_path = ''`, explicit grants
4. `scripts/import/**` — staged pipeline (extract → build-template → [human review] → validate → load) sharing `lib/rating` and `lib/validation` with the app; runs locally with the secret key, never deployed
5. `src/components/rating/**` — a stable-prop-contract `RatingStars`/`RatingInput` pair built once in the schema/UI phase, restyled (not rebuilt) by the later design overhaul

### Critical Pitfalls

1. **Supabase key-format blocker** — new projects (post Nov 2025) issue only `sb_publishable_…`/`sb_secret_…` keys, not `anon`/`service_role`. Three files (`client.ts`, `server.ts`, `middleware.ts`) read `NEXT_PUBLIC_SUPABASE_ANON_KEY` with a non-null assertion and will throw against a fresh project. Fix during the fresh-deployment phase, not last.
2. **Migration filename silently skipped** — `supabase/migrations/001_initial_schema.sql` lacks the required 14-digit `YYYYMMDDHHMMSS_` prefix. `supabase db push` skips it, reports success, and the app deploys against an empty database — surfacing later as opaque `PGRST205` "schema cache" errors, not as a migration error.
3. **RLS-recursion fix is usually incomplete** — the obvious `SECURITY DEFINER is_admin()` fix must replace admin-check subqueries on `profiles`, `tastebooks`, AND `restaurants` (all three currently re-enter `profiles`' own policy set); it must also carry `SET search_path = ''` and explicit grants, or it either resurfaces or becomes a privilege-escalation vector. (The "SQL functions get inlined and lose definer context" blog claim is independently debunked by both the stack and pitfalls researchers via direct PostgreSQL source inspection — `LANGUAGE sql SECURITY DEFINER` is safe.)
4. **Half-star display forces a rating-primitive rebuild** — emoji glyphs (⭐🍽️💁🕯️💶 in `rating-display.tsx`) cannot be half-filled; the fix (two stacked SVGs with an `overflow-hidden` width clip) is exactly what the design overhaul would build anyway. Do this once, not twice — sequence it so the design mockups show the final component.
5. **Pagination silently breaks filter-pill counts and KPI tiles** — they're currently computed client-side from the full in-memory restaurant list (`search-and-filter.tsx`). The moment `.range()` is added, those counts become "counts on this page," not the true count — this is a dealbreaker that pulls a server-side facet-count RPC into the same phase as pagination, not a follow-up.
6. **`NOT NULL` on all 5 rating columns collides with the import** — the PowerPoint's ratings are partly embedded as images and prior extraction attempts only partly worked; some sub-ratings will be genuinely missing. Deciding nullability is a schema-migration-time decision (make it explicitly while the migration is already open), not something to improvise at import time — the alternative is fabricating ratings, which permanently corrupts the colleague's flagship dataset.
7. **German spreadsheet round-trip triple corruption** — German-locale Excel CSV export uses `;` delimiters and `,` decimal separators (`4,5` → naive `parseFloat` → `4`, silently destroying every half-star) plus CP1252/BOM encoding issues that mangle umlauts. Recommendation: parse `.xlsx` directly and refuse CSV; `npm i xlsx` installs a known-vulnerable unpatched package (0.18.5) — use `read-excel-file`/`write-excel-file` instead if Excel is unavoidable.

## Implications for Roadmap

Based on combined research, the milestone decomposes into six roadmap phases. This ordering satisfies the one hard sequencing constraint from PROJECT.md (half-stars before the import) and the "schema squash window is now" urgency by putting all schema-affecting decisions in Phase 1, before the first `db push` makes them permanently expensive.

### Open Questions to Resolve Before / During Phase 1

These are product decisions, not technical ones, but they determine the shape of the squashed schema migration and the import spreadsheet template — a template redesigned after 400 rows are hand-filled costs ~400 manual edits. Surface them for the user/colleague before Phase 1's migration is finalized:

- Do imported entries have photos, or does the no-photo card become the default (not the edge case) in the design phase?
- Single-city or multi-city collection — does `city` need to be a captured column now?
- Should `rating_price` stay "value for money" or split into a separate `price_level` (€–€€€€) column?
- Are ratings ever absent in the source PPTX (drives the nullable-sub-ratings schema decision)?
- Is a "wieder hingehen?" (would-return) signal wanted — cheap now, not later?
- Can restaurants legitimately share a name (chain locations)? Determines the shape of the `(tastebook_id, name)` uniqueness guard.
- Filter-pill semantics under half stars — 5 pills meaning "≥ N stars" vs. 9 exact half-step buckets? (Determines the facet RPC's return shape in Phase 3.)
- Will the colleague deliver Google Sheets (comma/dot, UTF-8) or German-locale Excel (`;`/`,`)? Determines the Phase 4 parser.
- Public vs. private Storage bucket — make this an explicit decision, since a public bucket means SELECT policies are decorative (the CDN serves objects without policy evaluation).
- Vercel↔Supabase Marketplace integration (auto-syncs env vars, billing via Vercel) vs. a standalone Supabase project created directly — research recommends the standalone project given the deliberate fresh-account setup.

### Phase 1: Schema Squash, Security Hardening & Fresh Deployment

**Rationale:** The app has never been deployed — no database anywhere carries the current schema. This is the last moment a migration can be freely edited instead of forward-patched. Every later phase (typed client, half-star UI, server-side filtering, import) depends on this schema being final and correctly applied. The Supabase key-format blocker and the migration-filename bug both live here and must be fixed before the first real `db push`, not discovered during it.

**Delivers:** One correctly-timestamped baseline migration containing: `numeric(2,1)` rating columns with 0.5-step CHECK constraints (nullability of the 4 sub-ratings decided explicitly — keep `rating_overall NOT NULL`, make sub-ratings nullable); recursion-free `private.is_admin()`/`owns_tastebook()` with `SET search_path=''` and explicit grants, applied to all three admin policies; path-scoped storage policies including the currently-missing DELETE; join-table reverse indexes (`cuisine_id`, `style_id`, `tag_id`); a collision-proof signup trigger (slug generated inside the trigger, not raced against it); unique constraints (`owner_id`, case-insensitive `(tastebook_id, name)`); a new Supabase project + new Vercel project deployed and smoke-tested end to end (signup → approval → create tastebook → create restaurant → upload image → public page); env vars migrated to `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`/`SUPABASE_SECRET_KEY`; generated typed client (`supabase gen types`) removing the 27 `any` casts.

**Addresses:** Security/stability foundation requirement, fresh-deployment requirement, the schema half of the half-star requirement, the nullability open question.

**Avoids:** The key-format blocker, the migration-filename skip, the incomplete RLS-recursion fix (all three policies), the `SECURITY DEFINER` mutable search_path vulnerability, storage policy gaps, the signup-trigger rollback bug, permissive-policy semantics (`USING (true)` cannot be narrowed by adding a second policy), RLS per-row cost (unwrapped `auth.uid()`, missing `TO` clauses, join-in-policy cost).

### Phase 2: Data Access Layer & Half-Star UI

**Rationale:** Centralizing auth (Next.js 16 docs: neither layouts nor proxy are a security boundary) and rebuilding the rating primitive both depend only on Phase 1's final schema and types — they can be scoped together since the form's conversion to a Server Action and the rating input's rewrite touch the same files.

**Delivers:** `src/lib/dal/**` (`server-only`, `cache()`-memoized session, `requireUser`/`requireApprovedOwner`/`requireAdmin`); Server Actions for restaurant CRUD and admin approval, routed through a `save_restaurant` RPC (fixes the existing non-transactional 6-call save); `src/lib/rating.ts` as the single owner of 0.5-step arithmetic and German formatting; `RatingStars` (SVG clip-fill display) and `RatingInput` (Base UI `RadioGroup`, large touch targets, keyboard-navigable) with a stable prop contract for the later design pass; `src/lib/validation/restaurant.ts` shared zod schema, framework-free so the import script can import it too.

**Addresses:** Half-star input/display table-stakes requirement; security anti-pattern of client-side privileged writes with RLS as the only check.

**Avoids:** Scattered 0.5-step logic across the codebase (four different rounding behaviors in four files); the `.0` suffix / `i < rating` / hardcoded-integer display bugs; building the rating input twice (once now, once in the design phase).

### Phase 3: Server-Side Filtering, Sort & Pagination

**Rationale:** Needs Phase 1's join-table indexes and Phase 2's DAL. The existing fetch-all-then-filter-in-JS pattern is already degraded at 400 rows and unusable well before 2,000 — and it is the reason today's filter-pill counts are correct only by accident (computed from the fully-fetched list).

**Delivers:** `search_restaurants` and `tastebook_facets` RPCs (`SECURITY INVOKER`) returning a page of rows plus true server-computed counts in one or two round trips; a pagination component with a unique sort tiebreaker (bulk-imported rows will share `created_at` to the microsecond — a documented pagination-breaking trap); sort control (rating ↓ default, recently added, A–Z); filter chips + clear-all + empty state; the filter-pill semantics decision (≥N vs. exact half-step buckets) implemented identically on both the count side and the filter side.

**Addresses:** Server-side search/filter/pagination requirement; explicit sort control; result-count/facet-count consistency; the open question on filter-pill semantics.

**Avoids:** The `!inner`-embedded-filter empty-array trap (filtering an embedded resource doesn't filter the parent by default); the filter-pill-count-vs-filter-result mismatch (`Math.round` vs. `.in()`); the silent 1000-row PostgREST cap; search-as-you-type pushing a browser-history entry per keystroke; everything-is-dynamic (no caching) on the flagship public page.

### Phase 4: Data Import Pipeline

**Rationale:** Hard-blocked on the colleague delivering the PPTX for the extraction stage, but the template/validate/load stages depend only on Phase 1's final schema (for the CSV column contract) and Phase 2's shared zod schema + RPC — so most of the pipeline's code can be built while waiting for the file. This phase cannot start writing real data until Phase 1's schema (especially the nullability decision) is final, satisfying PROJECT.md's hard "half-stars before import" constraint structurally.

**Delivers:** Staged, file-artifact-separated scripts (`1-extract-pptx.ts` → `2-build-template.ts` → [colleague fills the spreadsheet] → `3-validate.ts` → `4-load.ts`); an explicit accuracy gate — hand-verify ~30 randomly sampled extracted ratings before building the full pipeline around vision extraction, and treat extraction as a layout aid (not source of truth) if the error rate exceeds ~5%; `.xlsx`-direct parsing (or strict `;`/`,`/BOM handling with an umlaut canary row if CSV is unavoidable); a single-transaction import RPC with an idempotency key (`import_key`/`import_ref`) so partial failures are resumable and re-runs are no-ops; case-insensitive duplicate/taxonomy guards (importer must never auto-create cuisine/style/tag rows — fail loudly on unmatched values instead); images imported in a second, non-fatal pass after all restaurant rows commit.

**Addresses:** The core-value requirement — the 400+ restaurant import; the featured-curator landing's credibility depends on this data existing.

**Avoids:** Fabricated placeholder ratings; the CSV encoding/delimiter/decimal-comma corruption family; trusting unverified OCR/vision extraction; duplicate restaurants and taxonomy pollution; non-atomic partial-failure states (restaurants with zero cuisines); a permanently-executable import RPC left in the schema after the one-time run.

### Phase 5: Design Overhaul & Featured Landing

**Rationale:** Needs Phase 2's stable `RatingStars`/`RatingInput` contract (restyle, don't rebuild) and Phase 4's real data volume — designing against 400 real restaurants beats designing against 5 seeds, especially for the no-photo card variant and density/grid decisions.

**Delivers:** 2–3 real, clickable mockup routes (not static comps) for the user and colleague to choose between; the winning direction implemented via Tailwind v4 `@theme` tokens; a deliberate no-photo card treatment; the curator profile header (avatar, bio, KPIs — small `profiles` schema addition); the featured-curator landing page (authored intro, headline stats, curated entry points); `next/image` with `remotePatterns` for Storage-hosted photos; OG image generation per route.

**Addresses:** Design-polish requirement; featured-tastebook requirement; curator-profile and no-photo-card table-stakes features; the featured-curator-landing differentiator.

**Avoids:** Rebuilding the star component a second time; a grey-placeholder-photo grid across the majority of imported rows.

### Phase 6: Feature Exploration Deliverable

**Rationale:** A pure documentation deliverable — depends on nothing except understanding the shipped v1 surface, so it can run last with minimal risk, though it could equally run in parallel with Phase 5 if capacity allows.

**Delivers:** A structured social-feature backlog document (follows → activity feed → reactions → cross-curator comparison → taste-match score → collaborative lists → comments, in that cost/risk order) as an idea store for the next milestone.

**Addresses:** The explicit "feature exploration" milestone requirement.

### Phase Ordering Rationale

- **Phase 1 is a true blocker** for everything else: `gen types` output feeds the typed clients that make Phases 2–4 safe to build, and the schema-squash window closes permanently after the first real `db push`.
- **Phases 2 and 3 are architecturally parallelizable** once Phase 1 lands (they touch different files), but Phase 2's form-to-Server-Action conversion should land before Phase 2's rating-input work if sequenced strictly, so the input isn't rewritten twice.
- **Phase 4's code, not its data, can start early** — stages 2–4 need only the CSV column contract fixed by Phase 1's schema; only stage 1 is blocked on the file arriving. Building stages 2–4 during Phases 2–3 means "PPTX arrives" is followed by hours of work, not weeks.
- **Phase 5 is deliberately last** among the build phases because it depends on both a stable rating-component contract (Phase 2) and real data volume (Phase 4) to design against honestly.
- This ordering also resolves PROJECT.md's one hard constraint (half-stars before import) structurally: Phase 1 defines `numeric(2,1)` and Phase 4 cannot begin writing real data before Phase 1 is complete.

### Research Flags

Needs research during planning (`--research-phase`):
- **Phase 2 (half-star input UX):** No canonical solution exists for a half-star click-target/keyboard/touch-accessible input; all three surveyed component libraries were rejected for the input use case.
- **Phase 3 (RPC signatures / facet bucketing):** `returns table(...)` ergonomics with `gen types`, and the ≥N-vs-exact-bucket decision, are implementation choices without a single right answer — needs the open question resolved first.
- **Phase 4 (PPTX extraction accuracy):** Prior extraction attempts only partly worked; OCR-vs-vision-vs-manual-entry tradeoff is genuinely unresolved until the 30-row accuracy sample is measured. This phase's design should not be finalized before that measurement.

Phases with standard, well-documented patterns (research-phase optional):
- **Phase 1:** RLS/migration mechanics are documented against official Supabase/PostgreSQL sources and verified in primary source code; the only MEDIUM-confidence detail (private-schema grant semantics) is a two-line thing to verify against a local `supabase start` instance.
- **Phase 5:** Design exploration, not a technical-research problem.
- **Phase 6:** Pure documentation deliverable.

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | Most recommendations verified against official docs, package registries, or executed locally (Node 24.16.0, Python 3.14.5, macOS arm64). A few MEDIUM items: LibreOffice direct-PNG unreliability (inferred from tooling behavior), Claude-vision-vs-OCR accuracy (reasoned, not benchmarked on this deck), tweakcn/Base UI compatibility (inferred from theming mechanism). |
| Features | MEDIUM-HIGH | Competitor behavior verified across multiple current, mostly official sources (Beli, Letterboxd, Vivino, Google Maps). Half-star UX guidance grounded in W3C/WCAG standards and a documented round-number-bias study. Weaker spots: a single-designer case study on Letterboxd mobile UX (LOW), and the ReUI half-star click-mechanic detail (MEDIUM — docs excerpt less explicit than summary claims). |
| Architecture | HIGH | Core patterns (DAL-not-layout-not-proxy, RLS `SECURITY DEFINER`/`SET search_path`, `!inner` embedding traps, storage path scoping) verified verbatim against official Next.js 16 and Supabase docs, plus direct read of PostgreSQL source for the inlining question. Two MEDIUM items flagged inline: exact generated TS type for `numeric` (verify on first `gen types` run) and `private`-schema grant requirement (consistent with Postgres privilege semantics but not verbatim in Supabase docs). |
| Pitfalls | HIGH for Supabase/Postgres/Next.js mechanics (verified against official docs and, for the SECURITY DEFINER inlining myth, directly against PostgreSQL 17 source at `clauses.c` line 4591-4598). MEDIUM for import/PPTX-extraction pitfalls (community + practitioner sources, no single authoritative reference for a hand-made 400-slide deck's failure modes). | |

**Overall confidence:** HIGH

### Gaps to Address

- **PPTX extraction accuracy is unmeasured.** Every researcher independently flags the same mitigation: hand-verify ~30 randomly sampled extracted ratings before committing to the full pipeline design; if the error rate exceeds ~5%, extraction is a layout aid only and all 400 ratings need human entry. Do this at the start of Phase 4, not after building the pipeline.
- **Ten product decisions are open** (listed above under "Open Questions") — they determine schema columns and the import template shape, and several must be answered before Phase 1's migration is finalized to avoid a second, expensive schema change after 400 rows are hand-filled.
- **Generated TypeScript type for `numeric` columns** should be eyeballed on the very first `supabase gen types` run in Phase 1 — architecture and pitfalls research both mark this MEDIUM confidence (PostgREST serializes `numeric` as a JSON number, but this is worth a one-time verification rather than an assumption).
- **`private`-schema grant semantics** (whether `GRANT USAGE`/`EXECUTE` is strictly required for RLS policies to evaluate helper functions) is corroborated by community reports and Postgres privilege semantics but not stated verbatim in Supabase's own docs — verify against a local `supabase start` instance before the first `db push`.
- **Vercel↔Supabase Marketplace integration vs. standalone project** is a judgment call, not a technical finding — research recommends the standalone project (given the deliberate fresh-account setup) but this should be confirmed with the user before Phase 1.

## Sources

### Primary (HIGH confidence)
- Supabase official docs — API keys & migration timetable, Row Level Security, Storage access control, Database migrations, Import data, pgTAP testing, Custom claims/RBAC, RLS Performance and Best Practices (benchmark numbers)
- Next.js 16 official docs — Authentication guide, Data security guide, Proxy file convention, Caching, Revalidating
- PostgreSQL source, read directly — `src/backend/optimizer/util/clauses.c` (`inline_function()`, REL_17_STABLE lines 4591-4598): confirms `SECURITY DEFINER` SQL functions are never inlined, disproving a widely-circulated blog claim
- `supabase/postgres-meta` source, read directly — `src/server/templates/typescript.ts:894`, confirms `numeric` → TypeScript `number` mapping
- Supabase Discussion #29260 (API key deprecation timetable); GitHub discussions #34270, #36611, #38887 (storage/auth schema restriction behavior)
- ReUI `rating.json` registry source, read directly — confirms no half-star input exists in the evaluated component libraries
- Official product docs/App Store listings — Beli, Letterboxd (incl. CSV import format), Vivino, Google Maps Lists
- Internal repo evidence, read directly — `supabase/migrations/001_initial_schema.sql`, `src/app/[slug]/page.tsx`, `src/components/{restaurant-form,search-and-filter,rating-display}.tsx`, `src/proxy.ts`, `.planning/codebase/{ARCHITECTURE,CONCERNS}.md`, `.planning/PROJECT.md`
- Locally executed verifications (macOS arm64, Node 24.16.0, Python 3.14.5): `.mts` import script pattern, `python-pptx` round-trip, `--env-file` behavior

### Secondary (MEDIUM confidence)
- Datawrapper — "How rating scales shape movie reviews" (round-number bias, Letterboxd 3.5 vs IMDb 7 usage)
- Smashing Magazine — accessible tap target sizes (WCAG 2.5.8, 44×44 practical guidance)
- LogRocket / Smashing Magazine — pagination vs. infinite scroll UX guidance
- GitHub Advisory Database — `xlsx` npm package unpatched HIGH-severity advisories (GHSA-5pgg-2g8v-p4x9, GHSA-4r6h-8v6p-xvw6)
- Locoia / neatcsv — CSV encoding, CP1252/BOM/mojibake practitioner guides
- crumble.me competitor comparison (Beli/Crumble/Truffle/Yummi/Savor feature landscape)
- lib.jucs.org — multi-aspect restaurant rating academic literature (separate-attribute + overall coexistence)

### Tertiary (LOW confidence, flagged for validation)
- Single-designer Medium case study on Letterboxd mobile rating UX (directionally consistent with tap-target research, not independently verified)
- tweakcn Base UI compatibility (inferred from CSS-variable theming mechanism; not stated by the tool itself)
- Google Sheets `export?format=csv&gid=0` URL trick (widely used pattern, not verified against a live sheet in this research session)

---
*Research completed: 2026-08-07*
*Ready for roadmap: yes*
