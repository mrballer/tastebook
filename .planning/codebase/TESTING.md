# Testing Patterns

**Analysis Date:** 2026-08-06

## Current State: No Tests Exist

This codebase has **zero automated tests**. This is a factual finding, not an oversight to gloss over:

- No test runner installed — `package.json` `devDependencies` contains only `@tailwindcss/postcss`, `@types/node`, `@types/react`, `@types/react-dom`, `eslint`, `eslint-config-next`, `tailwindcss`, `typescript`. No `jest`, `vitest`, `@testing-library/*`, `playwright`, or `cypress`.
- No test config files anywhere in the repo — no `jest.config.*`, `vitest.config.*`, `playwright.config.*`.
- No test scripts in `package.json` — the `scripts` block only has `dev`, `build`, `start`, `lint`.
- `find . -name "*.test.*" -o -name "*.spec.*"` (excluding `node_modules`) returns no matches in `src/`.
- No `__tests__/` directories anywhere in `src/`.
- `.gitignore` includes `/coverage`, suggesting coverage tooling was anticipated at project scaffold time but never added.

**Practical implication for planning/execution:** any phase that touches business logic (rating calculations, slug generation, filter logic, form validation, Supabase RLS-dependent authorization checks) currently has no regression safety net. Manual verification (dev server + browser) is the only existing verification method. Treat "add tests for X" as new setup work, not "extend existing suite" work — there is no existing suite or pattern to follow.

## Recommended Testing Setup (Not Yet Implemented)

Given the stack — Next.js 16 App Router, React 19, Server Components, Server Actions, Supabase (`@supabase/ssr`), Tailwind v4, TypeScript — a sensible testing setup would be:

**Unit / Component tests: Vitest + React Testing Library**
- Vitest is the natural fit over Jest for a Vite-adjacent, ESM-first, TypeScript project — faster, minimal config, works well with Next.js's `moduleResolution: "bundler"` already set in `tsconfig.json`.
- Install: `vitest`, `@vitejs/plugin-react`, `@testing-library/react`, `@testing-library/jest-dom`, `@testing-library/user-event`, `jsdom` (or `happy-dom`).
- Config: `vitest.config.ts` at repo root, `environment: "jsdom"`, path alias mirroring `tsconfig.json`'s `"@/*": ["./src/*"]`.
- Scope: pure logic first — the slug-sanitization logic duplicated in `src/app/signup/actions.ts:9-14` and `src/app/signup/page.tsx:17-24` (`generateSlug`), rating/average calculations in `src/app/dashboard/page.tsx:93-101` and `src/app/[slug]/page.tsx:91-97`, and filter-count logic in `src/components/search-and-filter.tsx:128-146`. These are prime candidates because they are currently un-extracted, inline, and duplicated — extracting them to `src/lib/` with unit tests would both fix the duplication and establish the first test pattern.
- Component tests: `"use client"` components with local state and no Supabase dependency are the easiest starting point — `src/components/rating-display.tsx` (pure props → render, no I/O) is the lowest-friction first component test candidate in the codebase.

**Server Actions & Supabase-dependent logic: mocking strategy needed**
- `src/lib/supabase/client.ts`, `src/lib/supabase/server.ts`, and `src/lib/supabase/middleware.ts` call `createBrowserClient` / `createServerClient` directly against `process.env.NEXT_PUBLIC_SUPABASE_URL!` / `NEXT_PUBLIC_SUPABASE_ANON_KEY!` with no seam for substitution. Testing Server Actions (`src/app/login/actions.ts`, `src/app/signup/actions.ts`) or client mutations (`src/components/restaurant-form.tsx`, `src/components/admin-user-list.tsx`) would require either:
  - Mocking the `@supabase/ssr` / `@supabase/supabase-js` module boundary with `vi.mock("@/lib/supabase/server")` / `vi.mock("@/lib/supabase/client")`, or
  - Running against a real local Supabase instance (`supabase start`, using the CLI config in `supabase/migrations/`) for integration-style tests.
- Given the app is thin-wrapper-over-Supabase (most components call `.from(table).select/insert/update` directly with no repository/service layer), integration tests against a local Supabase instance would likely catch more real bugs than heavily-mocked unit tests — the risk surface is in query shape (`select("id, title, ...")` joins) and RLS policies (`supabase/migrations/`), not in isolated business logic.

**E2E: Playwright**
- Given login/signup/approval flows, RLS-gated dashboard access, and multi-step forms (`src/components/restaurant-form.tsx`), Playwright against a local dev server + local Supabase would be the highest-value addition once unit coverage exists — it would exercise the actual auth cookie flow through `src/lib/supabase/middleware.ts` / `src/proxy.ts`, which is difficult to unit test in isolation.
- Not currently justified as a first investment given zero existing tests; start with unit tests on extracted pure logic, then component tests, then E2E for the 2-3 critical flows (login → dashboard, create restaurant, admin approval).

**Type checking as a partial safety net:**
- `strict: true` is set in `tsconfig.json`, which provides some regression protection today, but is undermined by the 27 `any` usages documented in `.planning/codebase/CONVENTIONS.md` (Code Style section) — primarily from untyped Supabase clients. Passing the `Database` generic to `createBrowserClient<Database>` / `createServerClient<Database>` in `src/lib/supabase/client.ts` and `src/lib/supabase/server.ts` would meaningfully increase the value of `tsc --noEmit` as a pre-merge check, independent of adding a test runner.
- There is currently no `npm run typecheck` script; `next build` runs type checking as part of the build, but there's no fast standalone command. Adding `"typecheck": "tsc --noEmit"` to `package.json` would be a low-cost, high-value first step before investing in a full test runner.

## Suggested First Steps (Priority Order)

1. Add `"typecheck": "tsc --noEmit"` script; fix or type-annotate the 27 `any` sites incrementally (see `CONVENTIONS.md`).
2. Install Vitest + React Testing Library; add `"test": "vitest run"` and `"test:watch": "vitest"` scripts.
3. Extract and unit-test pure logic currently inline in components: slug generation, average-rating calculation, search/filter counting.
4. Add component tests for presentational components with no external I/O (`rating-display.tsx` first).
5. Evaluate local Supabase (`supabase start` — config present under `supabase/migrations/`) for integration testing of Server Actions and RLS-dependent queries before investing in heavy mocking.
6. Add Playwright for the 2-3 critical user journeys (auth, create/edit restaurant, admin approval) once unit/component coverage exists.

## Test Framework

**Runner:** Not installed.

**Assertion Library:** Not installed.

**Run Commands:**
```bash
# None exist today. No `npm test` / `npm run test` script in package.json.
```

## Test File Organization

Not applicable — no tests exist to establish a pattern. If/when adopted, co-locating `*.test.ts(x)` next to source files (Vitest convention) is recommended over a separate `__tests__/` tree, to keep logic and its test near the small, single-purpose files already established in `src/lib/` and `src/components/`.

## Coverage

**Requirements:** None enforced (no tooling installed). `.gitignore` reserves `/coverage` for future use.

---

*Testing analysis: 2026-08-06*
