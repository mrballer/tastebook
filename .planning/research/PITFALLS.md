# Pitfalls Research

**Domain:** Multi-user restaurant-rating platform (Next.js 16 App Router + Supabase), brownfield milestone: half-star migration, one-time 400+ row import, RLS hardening, fresh deployment, design overhaul, pagination
**Researched:** 2026-08-07
**Confidence:** HIGH for Supabase/Postgres/Next.js mechanics (verified against official docs and PostgreSQL source). MEDIUM for import/PPTX-extraction pitfalls (community + practitioner sources, no single authoritative reference).

> **Phase numbering below is indicative** — it assumes the ordering implied by `PROJECT.md`:
> P1 Security & Stability Foundation · P2 Half-Star Ratings · P3 Fresh Supabase + Vercel Deployment · P4 Data-Import Pipeline · P5 Performance & Pagination · P6 Design Overhaul · P7 Featured Tastebook & Feature Exploration.
> If the roadmap renumbers, keep the *relative* ordering: RLS fix → half-stars → deploy → import → pagination.

---

## Critical Pitfalls

### Pitfall 1: The RLS-recursion "fix" that doesn't actually fix it

**What goes wrong:**
The obvious fix for `ERROR: infinite recursion detected in policy for relation "profiles"` is to wrap the admin check in a `SECURITY DEFINER` function. Three things routinely make this fix silently incomplete:

1. **Only the `profiles` policy gets fixed.** `001_initial_schema.sql:214-221` also defines admin policies on `tastebooks` and `restaurants` that `SELECT ... FROM public.profiles`. Those subqueries re-enter `profiles`' *own* policy set — including the recursive one. Fixing line 210-213 alone leaves the recursion reachable through two other doors. All three must switch to `is_admin()`.
2. **The function owner still gets RLS applied.** `SECURITY DEFINER` only breaks recursion if the owning role bypasses RLS on `profiles`. In Supabase, migrations run as `postgres`, which *owns* `public.profiles`, and table owners bypass RLS — *unless* someone has run `ALTER TABLE public.profiles FORCE ROW LEVEL SECURITY`. With `FORCE` on, the recursion comes straight back.
3. **The function is created by the wrong role.** If the migration is pasted into the SQL editor under a non-`postgres` role, the function is owned by that role, RLS is not bypassed, and recursion returns.

**Why it happens:**
The error message names only one relation (`profiles`), so developers fix that one policy and see the login flow start working — because the failing path they were testing no longer touches the other two. The other two only blow up later, when an admin edits a restaurant.

**How to avoid:**
Replace *all three* admin policies with a single helper, pinned and plpgsql-bodied:

```sql
create or replace function public.is_admin()
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
end;
$$;

revoke all on function public.is_admin() from public, anon, authenticated;
grant execute on function public.is_admin() to authenticated;
```

Then: `USING ((select public.is_admin()))` in all three policies.

**Myth to ignore (verified false):** Several popular blog posts claim SQL-language `SECURITY DEFINER` functions get inlined by the planner, losing the definer context and reintroducing recursion, so you "must" use plpgsql. This is **not true** in modern PostgreSQL — `inline_function()` in `src/backend/optimizer/util/clauses.c` refuses to inline any function where `prosecdef` is true (verified directly in the PostgreSQL 17 source, line 4593). `language sql` is safe. Use plpgsql if you prefer, but don't burn time chasing this.

**Corollary (useful):** Because `SECURITY DEFINER` already disables inlining, adding `SET search_path = ''` costs you *nothing* extra in this function — the usual "pinning search_path kills inlining" tradeoff (supabase/supabase#33131) does not apply here. Pin it.

**Warning signs:**
- Grep for `FROM public.profiles` inside any `CREATE POLICY` body — should be zero occurrences after the fix.
- Test as an *actual admin user*, not as `postgres` in the SQL editor (the SQL editor bypasses RLS and will never reproduce the bug).
- `select * from pg_policies where schemaname='public'` and read every `qual` column.

**Phase to address:** P1 (Security & Stability Foundation) — hard blocker for P3 deployment.

---

### Pitfall 2: `SECURITY DEFINER` functions with a mutable `search_path` (already present today)

**What goes wrong:**
`handle_new_user()` (`001_initial_schema.sql:122-135`) is `SECURITY DEFINER` with **no `SET search_path`**. It runs with the privileges of its owner on every signup. Any role that can create objects in a schema earlier in the resolved `search_path` can shadow `public.profiles` (or a function/operator the body resolves) and get the definer's privileges. Supabase's Security Advisor flags this as `function_search_path_mutable` (lint 0011).

**Why it happens:**
`SECURITY DEFINER` is copy-pasted from a tutorial to solve the "supabase_auth_admin can't write outside the auth schema" problem, and the `SET search_path` half of the pattern is omitted because everything works without it.

**How to avoid:**
Add `SET search_path = ''` to *every* `SECURITY DEFINER` function and schema-qualify every identifier inside the body (`public.profiles`, not `profiles`). This is the single most common Supabase security-lint failure and it is a two-line fix.

```sql
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$ ... insert into public.profiles ... $$;
```

**Warning signs:**
- Supabase Dashboard → Advisors → Security shows `function_search_path_mutable`.
- `select proname, prosecdef, proconfig from pg_proc where pronamespace = 'public'::regnamespace and prosecdef;` returns rows with `proconfig IS NULL`.
- Any unqualified table reference inside a `SECURITY DEFINER` body.

**Phase to address:** P1. Re-verify in P3 by running the Advisors on the fresh project before go-live.

---

### Pitfall 3: Storage policies that can't be applied on a fresh 2026-era Supabase project

**What goes wrong:**
The migration inserts into `storage.buckets` and creates policies on `storage.objects` (`001_initial_schema.sql:268-276`). Since Supabase's **21 April 2025 restriction of the `auth`, `storage`, and `realtime` schemas**, the `postgres` role no longer owns those tables. Common failure: `ERROR: 42501: must be owner of table objects` — most often triggered by an `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY` line (RLS is already enabled there by default, and the `ALTER` is now rejected). Creating *policies* on `storage.objects` is still permitted; creating tables/functions/indexes in those schemas is not.

Second, subtler failure: the bucket is created with `public: true`. **On a public bucket, SELECT policies are irrelevant** — object URLs are served by the CDN without policy evaluation. So `"Anyone can view restaurant images"` is decorative, and any "hardening" of the read path via policies is a no-op. If you actually want read control, the bucket must be private and the app must use signed URLs.

Third: there is **no DELETE policy** at all. Deleting a restaurant leaves its image orphaned in the bucket forever, and the owner cannot remove it.

**Why it happens:**
The migration was written against older Supabase behaviour (or generated by an LLM trained on it), and public buckets make the read policy *look* like it's working.

**How to avoid:**
- Never `ALTER TABLE storage.objects ...` in a migration. Only `CREATE POLICY`.
- Guard the bucket insert: `insert into storage.buckets (id, name, public) values (...) on conflict (id) do nothing;`
- Scope writes by path segment, matching the app's `${tastebookId}/${restaurantId}.${ext}` convention:

```sql
create policy "owners_write_own_tastebook_images" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'restaurant-images'
    and exists (
      select 1 from public.tastebooks t
      where t.id::text = (storage.foldername(name))[1]
        and t.owner_id = (select auth.uid())
    )
  );
```
Repeat for `update` (with both `using` and `with check`) and add a matching `delete` policy.
- Decide explicitly: public bucket (fast, CDN, no read control) vs. private bucket + signed URLs. For a public restaurant directory, public is the right call — just don't pretend the SELECT policy does anything.
- Add server-side MIME/size validation. `accept="image/*"` on the file input (`restaurant-form.tsx:329`) is client-side only. Set `allowed_mime_types` and `file_size_limit` on the bucket row — those *are* enforced by the Storage API.

**Warning signs:**
- Migration aborts with `42501` on the fresh project (P3).
- A logged-in, *unapproved* `viewer` can `PUT` to any path in the bucket — test this explicitly.
- Bucket object count grows monotonically while restaurant count doesn't.

**Phase to address:** P1 (write the policies), verified during P3 (they must actually apply on the new project), stress-tested in P4 (400 image uploads).

---

### Pitfall 4: Migration filename doesn't match Supabase CLI's pattern — `db push` silently skips it

**What goes wrong:**
The one migration is named `001_initial_schema.sql`. The Supabase CLI requires `<timestamp>_<name>.sql` with a 14-digit `YYYYMMDDHHMMSS` prefix and **skips files that don't match**, printing `Skipping migration ... (file name must match pattern "<timestamp>_name.sql")`. `supabase db push` against the brand-new project reports success, applies nothing, and the app deploys against an empty database. The failure surfaces as opaque PostgREST 404/`PGRST205` errors ("Could not find the table 'public.profiles' in the schema cache") rather than as a migration error.

**Why it happens:**
The file was hand-written or LLM-generated with a `001_`-style prefix (common in other migration tools: Flyway, node-pg-migrate, golang-migrate). The skip message scrolls past in CI output.

**How to avoid:**
- Rename to `20260807120000_initial_schema.sql` (or run `supabase migration new initial_schema` and paste the body in) **before** the fresh-project setup.
- After `db push`, assert: `supabase migration list` must show the migration as applied both locally and remotely, and `select count(*) from public.cuisine_categories;` must return 40.
- Add a post-deploy smoke check to the phase's success criteria, not just "push succeeded".

**Warning signs:**
- `supabase db push` finishes in under a second.
- `supabase migration list` shows an empty `Remote` column.
- App returns `PGRST205` / "schema cache" errors on every query.

**Phase to address:** P3 (Fresh Supabase + Vercel Deployment). Rename during P1 so it's fixed before the first real push.

---

### Pitfall 5: Editing `001` in place after it has been applied → permanent migration drift

**What goes wrong:**
Because the new Supabase project starts empty, it is tempting to fold the half-star column types and RLS fixes directly into `001_initial_schema.sql`. If `001` has already been pushed anywhere (local dev container, a scratch project, a preview branch), the CLI's `supabase_migrations.schema_migrations` table records a hash/version for it and every subsequent `db push` fails with "The remote database's migration history is not in sync", forcing `supabase migration repair` archaeology.

Conversely, if you *do* add `002_half_star_ratings.sql` as a forward migration, a different trap appears: it must be written to run against a database that already has the smallint columns *and* be re-runnable, and it must `DROP POLICY IF EXISTS` before recreating the admin policies (a bare `CREATE POLICY` on an existing name errors).

**Why it happens:**
"The DB is empty anyway" is true for the *production* project and false for every dev/local instance.

**How to avoid:**
Pick one strategy explicitly in the roadmap and write it down:
- **Recommended:** treat the schema as un-deployed, squash everything (RLS fix, half-stars, storage scoping, unique constraints) into a **single new baseline** `2026xxxxxxxxxx_initial_schema.sql`, delete `001_*`, and reset every local instance (`supabase db reset`) so no history exists anywhere. This is legitimate *only* because nothing is in production yet — and this milestone is the last moment it's legitimate.
- If any environment already has `001` applied: never touch it; add forward migrations only, always with `DROP ... IF EXISTS` / `ON CONFLICT DO NOTHING` guards.

Either way, after this milestone: **no schema changes via the Dashboard SQL editor or Table Editor.** Those bypass migration history and are the #1 cause of drift.

**Warning signs:**
- `supabase migration list` shows a version present remotely but not locally (or vice versa).
- `supabase db diff` returns a non-empty diff against a supposedly clean checkout.
- Anyone says "I just fixed it quickly in the dashboard".

**Phase to address:** P1 (decide + squash), enforced from P3 onward.

---

### Pitfall 6: The `auth.users` trigger breaks signup on the fresh project

**What goes wrong:**
`on_auth_user_created` fires `handle_new_user()` inside the same transaction as the `auth.users` INSERT. Any failure in the trigger — a permission error, or the `profiles.slug` UNIQUE violation from the known TOCTOU race — **rolls back the user creation entirely**. GoTrue surfaces this as `unexpected_failure` / "Database error saving new user". Users see a raw error and no account is created, even though the email/password were valid.

On a fresh project, two additional failure modes:
- The trigger runs as `supabase_auth_admin`, which has no privileges outside the `auth` schema. Without `SECURITY DEFINER` (present here) *and* without a `search_path` pin (absent here), it can fail in confusing ways.
- Creating the trigger requires running the migration as `postgres`. `supabase db push` and the Dashboard SQL editor both do this correctly; ad-hoc connections with a different role hit `42501: must be owner of table users`.

**Why it happens:**
The trigger works perfectly on the happy path and is never tested against a collision or a permission-restricted role. Signup is also the *first* thing anyone does on a brand-new project, so this fails in front of the colleague on day one.

**How to avoid:**
- Make the trigger collision-proof rather than collision-fragile. Generate a unique slug inside the trigger instead of trusting `raw_user_meta_data`:

```sql
-- pseudocode inside handle_new_user()
base := coalesce(new.raw_user_meta_data->>'slug', ...);
candidate := base;  n := 1;
while exists (select 1 from public.profiles where slug = candidate) loop
  n := n + 1; candidate := base || '-' || n;
end loop;
```
  This removes the TOCTOU race entirely — the check and the insert are now in the same transaction with the same snapshot. Keep the `UNIQUE` constraint as the backstop.
- Also catch `unique_violation` in `signup()` (`src/app/signup/actions.ts`) and return a friendly `{ error }` in German rather than the raw Postgres message.
- Explicitly grant what the trigger needs, and re-run the Advisors after deploying.
- **Test signup with two concurrent identical slugs** before go-live. This is a 10-line script and it is the highest-value test in the whole milestone.

**Warning signs:**
- "Database error saving new user" in any log.
- A row in `auth.users` with no matching `public.profiles` row (should be impossible; if it happens, the trigger silently failed).
- Signup works for you and fails for the colleague.

**Phase to address:** P1 (make trigger robust) + P3 (verify on the fresh project as a go-live gate).

---

### Pitfall 7: Choosing the wrong rating representation — and the trap that makes `real` look fine

**What goes wrong:**
Three candidate representations for 0.5-step ratings:

| Option | Verdict |
|--------|---------|
| `real` / `double precision` | **Avoid.** |
| `smallint` storing doubled values (2–10) | Workable but wrong for this project. |
| `numeric(2,1)` + step CHECK | **Recommended.** |

The `real` trap is specifically insidious: **0.5 steps are exactly representable in IEEE-754 binary**, so `rating = 4.5` equality comparisons and `.in('rating_overall', [4.5])` filters *will* work correctly. Everything passes in testing. The floating-point damage only shows up later — in `AVG()` results, in JSON round-tripping of aggregates, and the moment anyone wants 0.1-step granularity or a weighted score. You get a habit that is correct by accident and a schema that has no enforceable step constraint.

The integer-doubling trap: it's storage-efficient and exact, but it pushes a `/2` into *every* read path (5 columns × ~8 query sites, plus filters, plus sorts, plus the CSV import, plus the type definitions), and PostgREST/`.order()`/`.in()` all then operate in the doubled domain, so URL query params like `?rating=9` become unreadable. For 400 rows the storage saving is meaningless.

**Why it happens:**
`numeric` gets a reputation for being "slow" (true at millions of rows and irrelevant at 400), and `real` is the default reflex for "a number with a decimal".

**How to avoid:**

```sql
alter table public.restaurants
  drop constraint restaurants_rating_overall_check;
alter table public.restaurants
  alter column rating_overall type numeric(2,1) using rating_overall::numeric(2,1);
alter table public.restaurants
  add constraint restaurants_rating_overall_check
  check (rating_overall >= 1 and rating_overall <= 5
         and (rating_overall * 2) = trunc(rating_overall * 2));
-- repeat for cuisine, service, ambiance, price
```

Notes that matter:
- `numeric(2,1)` = 2 total digits, 1 decimal → range ±9.9. 1.0–5.0 fits with room to spare. Do **not** write `numeric(1,1)` (that's ±0.9).
- Drop and re-add the CHECK explicitly rather than relying on the type change to re-derive it.
- PostgREST returns `numeric` as an unquoted JSON number, and `supabase gen types` maps it to TypeScript `number` — no string-parsing surprises at this magnitude. (Precision loss on `numeric`→JS `number` is a real PostgREST issue, but only for values beyond `Number.MAX_SAFE_INTEGER`.)
- The generated `fts` column depends on `name` and `notes` only, so the rating type change doesn't collide with it. If ratings are ever added to `fts`, the generated column must be dropped and recreated first.

**Warning signs:**
- Any `float`/`real`/`double precision` in the migration diff.
- A `CHECK` that only bounds 1–5 without the half-step assertion (lets `3.7` through from the import).
- `Math.round()` or `parseFloat()` appearing in the write path.

**Phase to address:** P2 (Half-Star Ratings) — must land before P4 import.

---

### Pitfall 8: Half-stars silently break the existing display and filter code (three concrete latent bugs)

**What goes wrong:**
The current UI has three places that hard-assume integers. None of them will throw; all three will render wrong numbers.

1. **`rating-display.tsx:41`** renders `{rating}.0` — a hardcoded `.0` suffix. A 4.5 rating renders as **"4.5.0"**.
2. **`rating-display.tsx:34`** fills stars via `i < rating ? "opacity-100" : "opacity-20"`. For `rating = 4.5`, `i < 4.5` is true for i = 0…4, so **4.5 renders as five full stars** — visually identical to 5.0.
3. **`search-and-filter.tsx:136`** buckets rating counts with `Math.round(r.rating_overall)`, while `[slug]/page.tsx:53-54` filters with `.in("rating_overall", ratings)` — **exact** equality. After the migration, the "4 ⭐" pill will show a count of every restaurant between 3.5 and 4.49, then filtering by it returns only the exact-4.0 ones. Users see "37" on the pill and 12 results on the page.

Bug 3 is the dangerous one: it's the kind of inconsistency the colleague will notice immediately across 400 restaurants, and it's invisible in a 10-row test dataset.

**Why it happens:**
The migration is scoped as "a database change plus a new star widget", and the count/filter logic lives in a third file that nobody opens.

**How to avoid:**
- Decide the pill semantics up front and implement *both* sides from the same rule. Recommended: pills become **9 half-step buckets** (1.0, 1.5, …, 5.0) or **5 range buckets** (`gte 3.5 and lt 4.5`) — not `Math.round` on one side and `.in()` on the other.
- If range buckets: filtering must become `.gte()/.lt()`, not `.in()`.
- Render partial fill with CSS `clip-path`/width-overlay or two stacked SVG layers; `i < rating` is not salvageable. Formatting: `rating.toFixed(1)` and drop the literal `.0`.
- Grep for `rating` across `src/` before declaring P2 done — every hit is a candidate.

**Warning signs:**
- Filter pill count ≠ number of cards rendered after clicking it. **Make this an explicit acceptance test.**
- Any `.0`, `Math.round`, or `i < rating` still in the tree.
- A 4.5 and a 5.0 restaurant look identical side by side.

**Phase to address:** P2, with the pill/filter consistency check re-verified in P5 (pagination changes the filter path again).

---

### Pitfall 9: `NOT NULL` on all five rating columns collides head-on with the import

**What goes wrong:**
All five rating columns are `NOT NULL` (`001_initial_schema.sql:43-47`). The source data is a PowerPoint where **ratings are partly embedded as images** and earlier extraction attempts "only partly worked". Realistically, a meaningful fraction of the 400 restaurants will be missing at least one of the five sub-ratings. With `NOT NULL`, the import has exactly three options — all bad if decided in a hurry:

- Fabricate a value (e.g. default everything missing to 3) → **permanently corrupts the colleague's dataset with invented ratings**, and it's unrecoverable because there's no marker distinguishing invented from real.
- Drop those restaurants → the flagship tastebook is incomplete.
- Block the import until the colleague manually fills every gap in the spreadsheet → schedule risk.

**Why it happens:**
The nullability decision is made at schema-design time (when there's no data) and re-encountered at import time (when it's expensive to change). It sits between P2 and P4 and belongs to neither.

**How to avoid:**
Make this an explicit decision in **P2**, while the migration is already open:
- Keep `rating_overall NOT NULL` (it's the primary sort/filter key and the colleague certainly has it for every entry).
- Make the four sub-ratings **nullable**, and teach the UI to render "keine Bewertung" instead of a zero-star row.
- Never fabricate. If a placeholder is unavoidable, add a `rating_source` / `needs_review boolean` column so the colleague can find and fix them online later — the whole post-import model is "he maintains it himself".

**Warning signs:**
- The import script contains any `?? 3` / `|| 3` / `COALESCE(rating, 3)`.
- The spreadsheet template has no "unbekannt" option for ratings.
- A histogram of imported ratings shows a suspicious spike at one value.

**Phase to address:** P2 (nullability decision, in the same migration), consumed by P4.

---

### Pitfall 10: German CSV round-trip destroys the data (delimiter, decimal comma, and encoding)

**What goes wrong:**
The colleague will fill a spreadsheet and export CSV, almost certainly from Excel on a German locale. Three simultaneous corruptions:

1. **Delimiter is `;`, not `,`.** German-locale Excel writes semicolon-separated files and *calls them CSV*. A parser configured for `,` reads each row as one giant field.
2. **Decimal separator is `,`.** A 4.5 rating exports as `4,5`. Combined with `;` delimiters this parses "correctly" and then `Number("4,5")` → `NaN` → the NOT NULL insert fails, or worse, `parseFloat("4,5")` → `4` and the half-star is **silently truncated across the whole dataset**.
3. **Encoding is CP1252 or UTF-8-with-BOM.** `Café Grün` becomes `CafÃ© GrÃ¼n` (UTF-8 bytes read as CP1252) or `Caf? Gr?n` (CP1252 bytes read as UTF-8). With a BOM, the first header cell becomes `<BOM>name` (U+FEFF prefix) and every lookup on `row["name"]` returns `undefined` — for the *first column only*, which makes it look like a data problem rather than an encoding problem.

Umlauts are pervasive here: 40 seeded cuisine categories include `Französisch`, `Österreichisch`, `Südafrikanisch`, `Thailändisch`, `Türkisch`, and Berlin restaurant names are full of them.

**Why it happens:**
Everything looks fine in Excel. The corruption is introduced by the export, and the "the file opens fine on my machine" test always passes.

**How to avoid:**
- **Don't accept CSV.** Ask for the spreadsheet as `.xlsx` and parse it directly (`xlsx`/`exceljs`) — this sidesteps delimiter, decimal separator, and encoding in one move. This is the single highest-leverage decision in P4.
- If CSV is unavoidable: mandate **UTF-8 with BOM**, sniff the BOM and strip it, sniff the delimiter from the header line, and treat `,` in numeric fields as a decimal separator explicitly.
- Provide the template **pre-formatted with a locked rating column** as a dropdown of `1,0 / 1,5 / … / 5,0` so free text can't get in.
- Validate on ingest: assert that a known-umlaut fixture row (`Café Grün`, `Österreichisch`) survives byte-identical. Put a canary row in the template.
- Normalise to NFC (`String.prototype.normalize("NFC")`) — macOS produces NFD (`u` + combining diaeresis), which compares unequal to NFC `ü` and breaks both duplicate detection and the German FTS index.

**Warning signs:**
- Any `Ã¤`, `Ã¶`, `Ã¼`, `ï»¿`, or `?` in imported names — grep the DB after import: `select name from restaurants where name ~ '[ÃÂ?]'`.
- Ratings distribution has zero values ending in `.5`.
- The first column of every row is `undefined`.

**Phase to address:** P4 (Data-Import Pipeline) — build the validator first, the importer second.

---

### Pitfall 11: Trusting OCR'd ratings from the PowerPoint

**What goes wrong:**
Ratings are partly embedded as images. Extracting them means either OCR or star-glyph counting, and both are ambiguous in exactly the way that matters: **a half star is easy to miss or to hallucinate.** 4.0 vs 4.5, and "4 filled + 1 greyed" vs "4 filled + 1 half" are the two hardest distinctions in the whole dataset — and they're the entire point of this milestone.

Secondary PPTX failure modes worth planning for:
- Text inside **grouped shapes** is not returned by naive `python-pptx` shape iteration (you must recurse into `GroupShape.shapes`).
- Text inside **tables** lives in `shape.table.rows[].cells[].text_frame`, not `shape.text_frame`.
- **SmartArt** text is not exposed by `python-pptx` at all — you'd need to read the underlying `diagramData` XML or a commercial library.
- Slide order ≠ any meaningful record order; a restaurant may span two slides, or two restaurants share one.
- Images extracted from `presentation.part.related_parts` come back with no association to the slide/shape they belonged to unless you walk the relationships — so restaurant↔photo mapping is easy to get off-by-one across 400 records.

**Why it happens:**
The extraction "mostly works" on a sample of five slides, and the failure rate on the remaining 395 is assumed to be similar. It isn't — the long tail of layout variation across a hand-made 400-entry deck is enormous.

**How to avoid:**
- **Position the extraction as a draft, never as the source of truth.** The spreadsheet review step already in the plan is the control — protect it. Every OCR-derived rating goes into the sheet with a `confidence`/`geprüft` flag the colleague must clear.
- Extract to the sheet with the *raw evidence* alongside: the slide number and the cropped rating image, so verification is a glance rather than a re-read of the deck.
- Sort the review sheet by confidence ascending so the colleague's attention goes where it's needed.
- Measure before committing: hand-verify a random sample of 30 rows and report the actual error rate. If it's above ~5% on ratings, the extraction is a *layout aid* only and all 400 ratings need human entry — better to know that in week 1 than week 4.
- Run text extraction with group recursion + table handling + notes; dump *everything* per slide, unclassified, then classify — rather than pattern-matching during extraction.

**Warning signs:**
- Extracted rating distribution has almost no `.5` values (systematic half-star blindness) or almost all `.5` values (systematic over-detection).
- Restaurant count from extraction ≠ slide count and nobody can explain the delta.
- Images and names drift out of sync somewhere in the middle of the deck.

**Phase to address:** P4. Add an explicit "measure extraction accuracy on a 30-row sample" gate *before* building the full pipeline.

---

### Pitfall 12: Duplicate restaurants, and a taxonomy that explodes on import

**What goes wrong:**
Two independent problems, both triggered by the same 400-row insert:

**Duplicates.** A 400-entry hand-maintained deck almost certainly contains the same restaurant twice (revisits, renames, a "Top 10" summary slide repeating earlier entries). There is **no unique constraint on `(tastebook_id, name)`**, so the import happily creates both. Post-import dedup across 400 rows with join-table children is painful.

**Taxonomy explosion.** `"Authenticated users can add cuisines"` (`001_initial_schema.sql:226-227`) lets *any* authenticated user insert into the global `cuisine_categories` table, with `UNIQUE(name)` on the exact string only. If the importer auto-creates cuisines from free-text spreadsheet values, you get `Italienisch` / `italienisch` / `Italienisch ` / `Italien` as four distinct global categories, polluting the filter UI for every future user of the platform — not just this tastebook. The same applies to styles and tags.

**Why it happens:**
"Create the category if it doesn't exist" is the natural importer implementation, and exact-string `UNIQUE` gives a false sense that duplicates are handled.

**How to avoid:**
- Add a case/whitespace-insensitive uniqueness guard **before** the import:
  ```sql
  create unique index restaurants_tastebook_name_uniq
    on public.restaurants (tastebook_id, lower(btrim(name)));
  create unique index cuisine_categories_name_uniq
    on public.cuisine_categories (lower(btrim(name)));
  ```
  Note this needs a decision on whether two genuinely different restaurants can share a name (a chain with two locations) — if so, key on `(tastebook_id, lower(name), lower(coalesce(address,'')))`.
- **The importer must not create cuisines.** Validate every cuisine/style/tag value in the spreadsheet against the existing 40/6/5 seeded rows and **fail the whole import** on any unknown value, with a report of unmatched values. Unknowns get resolved by a human mapping step (or an explicit, reviewed addition to the seed list) — never auto-created.
- Ship a **dry-run mode** that produces a duplicate report (fuzzy match on normalised name + address) before anything is written.
- Restrict the cuisine INSERT policy to approved owners while you're in there (`is_approved = true`), and normalise on write via a trigger.

**Warning signs:**
- `select lower(btrim(name)), count(*) from restaurants group by 1 having count(*) > 1` returns rows.
- `cuisine_categories` count > 40 after import.
- The cuisine filter dropdown has visually near-identical entries.

**Phase to address:** P1 (add the unique indexes + tighten the cuisine INSERT policy), P4 (dry-run report + strict validation).

---

### Pitfall 13: Partial-failure recovery — the import isn't one transaction, even though it looks like one

**What goes wrong:**
PostgREST wraps **each HTTP request** in a single transaction, so `supabase.from('restaurants').insert([...400 rows])` really is all-or-nothing. That's the good news, and it's why the naive mental model ("it's atomic") forms.

The bad news: a restaurant is not one row. It's a `restaurants` row + N `restaurant_cuisines` + M `restaurant_styles` + K `restaurant_tags` + a Storage object. Those are **separate requests, hence separate transactions**. A failure after request 1 leaves 400 restaurants with no cuisines — and since the app requires at least one cuisine (validated only client-side, `restaurant-form.tsx:191-194`), the data is in a state the UI can't produce and doesn't expect. The existing `handleSubmit` has exactly this bug at N=1 (documented in CONCERNS.md as "Multi-step restaurant save is not transactional"); the import repeats it at N=400.

Chunking to stay under payload/`max_rows` limits makes it worse: 8 chunks of 50 = 8 independent transactions, and a failure at chunk 5 leaves 250 rows committed with no way to tell the importer "resume from here" unless it's idempotent.

**Why it happens:**
supabase-js gives no client-side transaction handle. There is no `BEGIN`. The only way to get a real multi-statement transaction is a Postgres function.

**How to avoid:**
- **Write the import as one `plpgsql` RPC** that takes the whole payload as `jsonb` and does restaurants + all join rows in a single transaction. One `supabase.rpc('import_restaurants', { payload })` call. 400 rows of JSON is a trivially small payload.
- Make it **idempotent** regardless: add a nullable `import_key text` column (stable hash of source slide + normalised name), unique per tastebook, and `on conflict (tastebook_id, import_key) do update`. Then re-running the import is safe and "resume" is free. Drop or keep the column afterwards — it costs nothing.
- **Images last, separately, and non-fatally.** Storage is not transactional with Postgres. Import all rows first, then upload images in a second idempotent pass keyed by `${tastebookId}/${restaurantId}`. A failed image must not roll back a restaurant.
- Run the import **against a throwaway Supabase branch/local instance first**, diff the result, then run it once against production.

**Warning signs:**
- `select count(*) from restaurants r where not exists (select 1 from restaurant_cuisines rc where rc.restaurant_id = r.id)` > 0.
- The import script has a `for (const chunk of chunks)` loop with no resume logic.
- Re-running the import creates duplicates instead of being a no-op.

**Phase to address:** P4. The RPC-in-one-transaction pattern also fixes the existing `restaurant-form.tsx` fragility — consider extracting it in P1 and reusing it.

---

### Pitfall 14: Vercel env vars — `NEXT_PUBLIC_` is baked in at build, and missing vars fail silently

**What goes wrong:**
Four distinct traps, all live in this project:

1. **Silent `undefined`.** `src/lib/supabase/client.ts:5-6`, `server.ts:8-9`, and `middleware.ts:8-9` all use `process.env.NEXT_PUBLIC_SUPABASE_URL!` with a non-null assertion. If the var is unset in Vercel, the build **succeeds**, `undefined` is inlined into the client bundle, and the failure surfaces at runtime as an opaque `TypeError` or `fetch failed` deep inside `@supabase/ssr`. On a brand-new Vercel project this is the most likely go-live failure.
2. **Build-time inlining.** `NEXT_PUBLIC_*` values are substituted into the JS bundle at build time. Changing the value in the Vercel dashboard does nothing until you **redeploy**. Teams change the Supabase URL, see the old one, and conclude the var "didn't save".
3. **Environment scoping.** Vercel scopes vars to Production / Preview / Development independently. Setting them for Production only means every preview deployment (i.e. every branch you show the colleague) is broken; setting them for Preview only means production is broken. There are also reported cases of a promoted preview build carrying preview values into production until a cache-free redeploy.
4. **Leaking the wrong key.** If the import or any admin tooling needs the `service_role` key, prefixing it `NEXT_PUBLIC_` publishes a **full RLS-bypassing database credential in the client bundle**, readable by anyone who opens devtools. Same for any future SMTP/API secret.

**Why it happens:**
The non-null assertions turn a loud config error into a silent one, and Next.js's env model (build-time inline for public, runtime for server) is genuinely non-obvious.

**How to avoid:**
- Add a tiny `src/lib/env.ts` that validates at module load and **throws a descriptive German/English error naming the missing variable**, imported by all three Supabase client factories. Missing config should break the build, not the user.
- Set both vars for **all three** Vercel environments at once, before the first deploy.
- After any env change: redeploy **without build cache**.
- **Never** create a `NEXT_PUBLIC_` variable holding a service_role key. Run the one-time import from a local machine via CLI with the key in a gitignored `.env.local`, not from a deployed route. Add `SUPABASE_SERVICE_ROLE_KEY` to `.gitignore`-covered files only, and rotate it after the import.
- Confirm `.env*` is gitignored before the first commit of the import tooling.

**Warning signs:**
- Client bundle grep: `grep -r "supabase.co" .next/static` should show the *new* project ref and nothing else.
- Any `process.env` reference that isn't behind the validation module.
- `service_role` appearing anywhere outside `.env.local`.

**Phase to address:** P3 (env validation module + Vercel setup), re-checked in P4 (service-role handling).

---

### Pitfall 15: Pagination without a stable sort — and the 1000-row cliff nobody sees

**What goes wrong:**
Adding `.range()` to the existing query without a **unique tiebreaker** in `.order()` produces duplicated and missing rows across pages. The current sort is `.order("created_at", { ascending: false })`. If 400 restaurants are bulk-imported in a single transaction, **hundreds of them will share the same `created_at` to the microsecond** — the worst possible case for offset pagination. Page 2 will overlap page 1 in an unpredictable way, and the colleague will report "some of my restaurants are missing" with no reproducible pattern.

Separately: Supabase caps API responses at **1000 rows by default** (`max_rows`), applied as a Range header. The query **succeeds** — no error, no warning, no exception. Today's full-table fetch pattern (`[slug]/page.tsx:35-59`) is under the cap at 400 restaurants but the *embedded* join rows are not counted the same way, and the moment the colleague passes 1000 entries the page silently starts showing a truncated tastebook. Which, per PROJECT.md, is the one thing that must not fail.

**Why it happens:**
Offset pagination looks correct in manual testing because test data has distinct timestamps. The 1000-row cap is invisible by design.

**How to avoid:**
- Always append a unique tiebreaker: `.order("rating_overall", { ascending: false }).order("id", { ascending: true })`. Every sort option in the UI needs one.
- Prefer **keyset pagination** (`.gt('id', lastId)` on the composite sort key) over `.range()` if infinite scroll is chosen — offset pagination degrades and is not stable under concurrent writes. At 400 rows `.range()` is fine; just don't build the API shape so that switching later is a rewrite.
- Use `{ count: 'exact' }` for the total (fine at this scale; switch to `'estimated'` only if it ever hurts).
- **Never rely on the absence of an error to mean "all rows returned".** Assert `data.length < pageSize` or compare against `count`.
- Set an explicit `.limit()` everywhere, so truncation is intentional rather than ambient.

**Warning signs:**
- A restaurant appears on both page 1 and page 2.
- `count` and the sum of page lengths disagree.
- Any query returning exactly 1000 rows.

**Phase to address:** P5 (Performance & Pagination).

---

### Pitfall 16: Moving cuisine/style filtering into the query — `!inner` and the empty-array trap

**What goes wrong:**
The plan is to replace in-JS filtering (`[slug]/page.tsx:61-76`) with server-side filtering. The natural PostgREST translation is wrong by default: filtering on an embedded resource **does not filter the parent rows**. `select=*,restaurant_cuisines(cuisine_categories(name))&restaurant_cuisines.cuisine_categories.name=eq.Italienisch` returns **all 400 restaurants**, with an empty `restaurant_cuisines: []` on the non-matching ones. Paired with `.range(0, 23)`, page 1 then shows 24 restaurants of which perhaps 3 are Italian and 21 render as blank cards.

You must add `!inner` — `restaurant_cuisines!inner(cuisine_categories!inner(name))` — to make it an inner join that actually restricts the top level. And when you do, a second effect appears: an inner join through an m:n table **multiplies parent rows** when a restaurant has two matching cuisines, so counts and `.range()` offsets go wrong unless the filter matches at most one child.

Also relevant: `restaurant_cuisines` has PK `(restaurant_id, cuisine_id)` and **no index on `cuisine_id` alone**. Filtering by cuisine across the join will not have a usable index.

**Why it happens:**
The embedded-filter syntax reads like a WHERE clause on the parent. It isn't.

**How to avoid:**
- Use `!inner` for every filter that must restrict the parent, and verify with a filter you know matches ~5 of 400 rows — the result must be 5 rows, not 400.
- For m:n filters, prefer a **Postgres view or RPC** (`restaurants_filtered(tastebook_id, cuisine, style, q, ...)`) that does the join, dedup, filter, sort, and `count` in one place. This also removes the "duplicated select strings across 4 files" fragility flagged in CONCERNS.md.
- Add `create index on public.restaurant_cuisines (cuisine_id);` (and the style/tag equivalents).
- Move the KPI tiles to an aggregate query — do not compute them by fetching all rows. That's the whole point of the phase and it's the easiest thing to leave half-done.
- Keep the German FTS path consistent: `websearch_to_tsquery('german', ...)` must use the same config as the generated column (`'german'`). It already does — don't let a refactor drop the `config: "german"` option, or search silently degrades to English stemming and stops matching German inflections.

**Warning signs:**
- Filtered pages render cards with empty cuisine chips.
- Result count for a filter equals the unfiltered count.
- `explain analyze` on the filtered query shows a Seq Scan on `restaurant_cuisines`.

**Phase to address:** P5.

---

### Pitfall 17: RLS policy cost multiplied by row count

**What goes wrong:**
Every policy in the current schema calls `auth.uid()` **unwrapped**, inside a correlated `EXISTS`, with no `TO` clause:

```sql
using (exists (select 1 from public.tastebooks t
               where t.id = tastebook_id and t.owner_id = auth.uid()))
```

Three compounding costs, per Supabase's own benchmarks:
- **Unwrapped `auth.uid()`** is re-evaluated **per row**. Wrapping it as `(select auth.uid())` promotes it to an InitPlan evaluated once per statement. Supabase measures 179ms → 9ms on this change alone.
- **No `TO authenticated`** means the policy is evaluated even for anonymous visitors who can never satisfy it. Supabase measures 170ms → <0.1ms for anon access after adding the clause.
- **Joins inside policies** (the three join-table policies at lines 237-266 each do a two-table join per row) are the most expensive shape. Supabase measures 178,000ms → 12ms when replaced by a wrapped `SECURITY DEFINER` function.

At 400 restaurants × ~2 cuisines + ~1 style + ~2 tags, the dashboard's write/read path evaluates that join thousands of times. It is *fine* today at a dozen rows and it is the thing that makes the dashboard feel broken after the import.

Note the public read path is currently saved by accident: `USING (true)` is constant-folded, so `true OR <expensive>` short-circuits. That protection disappears the moment anyone narrows the public policy (see Pitfall 18).

**Why it happens:**
RLS is written once, for correctness, against an empty table. Nobody profiles it.

**How to avoid:**
- Wrap every `auth.uid()` as `(select auth.uid())` in every policy. Mechanical, zero-risk, large win.
- Add `TO authenticated` (or `TO anon, authenticated`) to every policy.
- Replace the three join-table `EXISTS ... JOIN` policies with a wrapped `SECURITY DEFINER` helper: `using ((select public.owns_restaurant(restaurant_id)))`.
- Index every column referenced by a policy: `tastebooks.owner_id` (exists), `restaurants.tastebook_id` (exists), `restaurant_cuisines.cuisine_id` (**missing**).
- Keep app-level filters even though RLS would enforce them — `.eq('tastebook_id', id)` lets the planner build a better plan than RLS alone (171ms → 9ms in Supabase's benchmark).

**Warning signs:**
- `explain (analyze, buffers)` on the dashboard query shows the policy subquery in a per-row loop.
- Dashboard latency scales with total restaurant count rather than page size.
- `select qual from pg_policies` contains a bare `auth.uid()`.

**Phase to address:** P1 (write policies correctly the first time — this is nearly free while you're already rewriting them for the recursion fix) and re-verified in P5 with real 400-row data.

---

### Pitfall 18: `USING (true)` cannot be narrowed by adding another policy (archived restaurants stay public)

**What goes wrong:**
Multiple permissive policies on the same table/command are combined with **OR**. `"Restaurants are publicly readable" FOR SELECT USING (true)` therefore permits *everything*, and adding a second, stricter policy like `USING (archived_at IS NULL)` changes nothing — `true OR (archived_at IS NULL)` is still `true`. Developers add the new policy, see archived rows still visible, and conclude RLS is broken.

This is the mechanism behind the known bug "archived restaurants remain publicly viewable via direct link" (CONCERNS.md). It is also a trap that will recur when the design overhaul or a future moderation feature tries to hide content.

**Why it happens:**
Every other authorization system in the world is deny-by-default-with-additive-grants. Postgres permissive RLS is the same, but the intuition "add a policy to restrict" is backwards.

**How to avoid:**
Two correct approaches:
- **Rewrite** the permissive SELECT policy so its `USING` expression contains the full rule:
  ```sql
  drop policy "Restaurants are publicly readable" on public.restaurants;
  create policy "restaurants_public_read" on public.restaurants
    for select to anon, authenticated
    using (archived_at is null
           or (select public.owns_restaurant(id))
           or (select public.is_admin()));
  ```
- Or add an **`AS RESTRICTIVE`** policy, which is AND-ed with the permissive set. Use sparingly — restrictive policies are easy to forget and hard to debug.

Also: adding the owner/admin escape hatch is mandatory, otherwise the owner loses the ability to view and un-archive their own archived restaurants.

**Warning signs:**
- You added a policy and behaviour didn't change.
- `select polpermissive, polqual from pg_policy` shows multiple permissive SELECT policies on one table where one is `true`.
- Direct-link access to an archived restaurant renders normally.

**Phase to address:** P1.

---

### Pitfall 19: Every route is dynamic, so nothing about the public tastebook page can be cached

**What goes wrong:**
`src/proxy.ts` matches essentially every request and calls `updateSession()`, which reads cookies. Every page additionally calls `supabase.auth.getUser()`. With `cacheComponents` **off** (the default in Next.js 16 — it is opt-in, and this project's `next.config.ts` is empty), reading cookies or `searchParams` opts the whole route into dynamic rendering. So `/[slug]` — the flagship, publicly-shareable, 400-restaurant page that PROJECT.md says must work above all else — is rendered from scratch, with several sequential Supabase round trips, on every single visit, for every anonymous visitor. No CDN caching, no ISR.

Additionally, `supabase-js` requests are not fetch-cached (Next.js 15+ no longer caches `fetch` by default), so there is no Data Cache safety net either. And `revalidatePath`/`revalidateTag` are irrelevant to this app because there's nothing cached to invalidate — but that also means that if P5 or P6 introduces `use cache`, **`router.refresh()` will not invalidate it**, and the colleague's edits will appear not to save.

**Why it happens:**
The middleware/proxy matcher is copy-pasted from the Supabase SSR quickstart, which is written for auth-gated apps, not public directories.

**How to avoid:**
- Narrow the `proxy.ts` matcher to routes that actually need session refresh (`/dashboard`, `/admin`, `/login`, `/signup`, and the auth callback), excluding public read routes. Take the opportunity to add the missing route-level auth gate at the same time (CONCERNS.md flags that every page re-implements its own check).
- Make the public page's auth read optional: fetch user/profile in `layout.tsx` and pass to `Header` as props (this also fixes the documented auth-flicker), and don't call `getUser()` in the public tastebook page at all if the render doesn't depend on it.
- Wrap `React.cache()` around the server-side `getUser()`/profile fetch so the duplicated per-request round trips collapse.
- **If P5 or P6 adopts `cacheComponents` / `use cache`:** cached functions cannot read `cookies()`, `headers()`, or `searchParams` — extract those outside and pass them in as arguments. And pair every write path with `updateTag`/`revalidatePath` from a Server Action; `router.refresh()` alone is not sufficient. Given that all mutations currently happen from **client components via the anon-key browser client**, there is no Server Action to hang revalidation on — adopting `use cache` would require moving writes to Server Actions first. Treat "adopt Cache Components" as its own decision, not a side effect of the design phase.

**Warning signs:**
- Vercel analytics show TTFB scaling with restaurant count on the public page.
- `x-vercel-cache: MISS` on every request to `/[slug]`.
- After the colleague edits a restaurant, the change doesn't appear until a hard reload.

**Phase to address:** P5 (matcher narrowing + `React.cache`), with an explicit go/no-go on Cache Components rather than a drift into it.

---

### Pitfall 20: Search-as-you-type pushes a history entry per keystroke

**What goes wrong:**
`search-and-filter.tsx` debounces input and then calls `router.push(...)` with the new `searchParams`. Every debounced keystroke adds a **browser history entry**. After typing "Italienisch" the user presses Back and has to press it nine more times to escape the page. On a fully dynamic route, each push is also a full server round trip re-fetching all 400 restaurants.

Related: `useSearchParams()` in a client component requires a `<Suspense>` boundary when the route is statically rendered, or the build fails with a `useSearchParams() should be wrapped in a suspense boundary` prerender error. This currently doesn't bite (everything is dynamic), and will bite the moment Pitfall 19's fix makes the public route static.

**Why it happens:**
`router.push` is the documented way to update searchParams; the history side effect isn't mentioned.

**How to avoid:**
- Use `router.replace(url, { scroll: false })` for search/filter updates. Reserve `push` for navigations the user should be able to go Back from.
- Keep the debounce, and reset pagination (`page=1`) whenever a filter changes — otherwise filtering while on page 5 shows an empty page.
- Wrap any `useSearchParams()` consumer in `<Suspense>` proactively.

**Warning signs:**
- Back button requires many presses.
- Page scrolls to top on every keystroke.
- Filtering produces an empty result set that "fixes itself" when you click page 1.

**Phase to address:** P5.

---

## Technical Debt Patterns

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| Fix only the `profiles` admin policy, leave `tastebooks`/`restaurants` | Login works again in 5 min | Recursion resurfaces on the first admin edit, in production, in front of the colleague | **Never** |
| `real`/`float` for ratings instead of `numeric(2,1)` | One-word change; half-steps *appear* to work (they're exactly representable in binary) | No enforceable step constraint; `AVG()` and any future 0.1-step or weighted score go wrong; the "float equality is fine" habit spreads | **Never** |
| Auto-create cuisine categories from the import CSV | Import doesn't fail on unmatched values | Pollutes the **global** taxonomy for every future user with case/spelling variants; irreversible without manual cleanup | Never — fail loudly and map by hand |
| Backfill missing sub-ratings with a default value | Import completes; NOT NULL satisfied | Fabricated data indistinguishable from real data in the colleague's flagship dataset | Only with a `needs_review` marker column |
| Chunked import loop with no idempotency key | Simple to write | A failure at chunk 5 of 8 leaves an unresumable half-import of a 400-row hand-curated dataset | Never for a one-shot import of irreplaceable data |
| Keep `: any` on Supabase clients through the rating migration | No refactor needed to ship half-stars | The compiler cannot catch the `smallint`→`numeric` type change at any of 27 call sites; every rating bug becomes a runtime bug found by the colleague | Only if the `Database` generic lands in the *same* phase |
| Skip pagination until after the import | Import ships sooner | The colleague's first look at his own 400-restaurant tastebook is the slowest the product will ever be — that's the moment that sets his opinion | Acceptable *if* P5 immediately follows P4 and the demo is deferred |
| Squash migrations into a new baseline | Clean single-file schema for the fresh project | Only safe because nothing is in production. Doing it again post-launch destroys history | This milestone only — it's the last window |
| Edit schema in the Dashboard SQL editor | Instant fix | Permanent migration drift; every future `db push` fails | Never after P3 |

---

## Integration Gotchas

| Integration | Common Mistake | Correct Approach |
|-------------|----------------|------------------|
| Supabase migrations (CLI) | `001_initial_schema.sql` naming — silently **skipped** by `db push` | Rename to `YYYYMMDDHHMMSS_name.sql`; assert with `supabase migration list` + a data smoke check |
| Supabase `storage` schema | `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY` in a migration → `42501: must be owner of table objects` | Omit it (RLS is on by default); only `CREATE POLICY` |
| Supabase `storage.buckets` | Bare `INSERT` fails on re-run / on an existing bucket | `insert ... on conflict (id) do nothing`; set `file_size_limit` + `allowed_mime_types` on the row |
| Supabase `auth.users` trigger | Trigger failure rolls back user creation → "Database error saving new user" | `SECURITY DEFINER` + `SET search_path = ''`; make slug generation collision-proof *inside* the trigger; test concurrent signup |
| Supabase Storage (public bucket) | Assuming SELECT policies gate reads | Public buckets bypass policies on read — treat all uploaded images as world-readable, or go private + signed URLs |
| Supabase Storage (upsert) | `upsert: true` to a fixed path + `getPublicUrl()` with no version → CDN serves the stale image | Version the path or append a cache-busting query param on update |
| supabase-js writes | Assuming multi-step writes are atomic | One HTTP request = one transaction. Multi-table writes need a plpgsql RPC |
| PostgREST embedded filters | `restaurant_cuisines.name=eq.X` without `!inner` returns **all** parents with empty child arrays | Add `!inner`; verify a known-narrow filter returns the expected small count |
| PostgREST row cap | Silent 1000-row truncation with no error | Explicit `.limit()`/`.range()` + compare `data.length` against `count` |
| Excel → CSV (German locale) | Assumes `,` delimiter, `.` decimals, UTF-8 | Accept `.xlsx` directly; if CSV: `;` delimiter, `,` decimals, UTF-8+BOM, strip BOM, NFC-normalise |
| python-pptx | Naive `slide.shapes` iteration misses grouped shapes, tables, and SmartArt entirely | Recurse into `GroupShape.shapes`; read `shape.table` separately; SmartArt needs raw XML or a commercial lib |
| Vercel env vars | Setting only the Production scope; expecting a dashboard edit to take effect without redeploy | Set all three scopes before first deploy; redeploy without cache after any change |
| Vercel + service_role key | Prefixing it `NEXT_PUBLIC_` | Never deploy it. Run the import locally from `.env.local`; rotate the key afterwards |
| Next.js 16 `use cache` | Adopting it while all writes go through the anon-key browser client | Cached entries are not invalidated by `router.refresh()`. Move writes to Server Actions first, or don't adopt it this milestone |

---

## Performance Traps

| Trap | Symptoms | Prevention | When It Breaks |
|------|----------|------------|----------------|
| Full-table fetch + in-JS filtering (`[slug]/page.tsx:35-76`) | TTFB grows with total restaurants, not page size; large RSC payload | Server-side filter + `.range()` + aggregate KPIs via view/RPC | Already degraded at 400; unusable well before 2 000 |
| Silent 1000-row API cap | Tastebook shows exactly 1000 entries and no error | Explicit `.limit()`; assert `data.length` vs `count` | At 1 001 restaurants — plausible within a year for an active tester |
| Unwrapped `auth.uid()` in every policy | Dashboard latency scales with row count | `(select auth.uid())` everywhere (Supabase: 179ms → 9ms) | Noticeable at ~400, severe at ~5 000 |
| Policies with no `TO` clause | Anonymous visitors pay for owner-policy evaluation | `TO authenticated` / `TO anon` on every policy (Supabase: 170ms → <0.1ms for anon) | Immediately, on the public page — the highest-traffic path |
| `EXISTS ... JOIN` inside join-table policies | Cascading cost on every join-row read/write | Replace with a wrapped `SECURITY DEFINER` helper (Supabase: 178 000ms → 12ms) | At 400 restaurants × ~5 join rows each |
| Missing index on `restaurant_cuisines.cuisine_id` | Seq scan on every cuisine filter | `create index on restaurant_cuisines (cuisine_id)` | As soon as filtering moves server-side (P5) |
| Duplicated `auth.getUser()` per server component + client `Header` | Several auth round trips per page view; auth-state flicker | `React.cache()` + pass user down from `layout.tsx` | Already; worsens with every new page |
| Offset pagination on a non-unique sort key | Rows duplicated/missing across pages | Unique tiebreaker in `.order()`; prefer keyset for infinite scroll | Immediately after a bulk import (identical `created_at`) |
| `router.push` per debounced keystroke on a dynamic route | Full 400-row refetch and a history entry per keystroke | `router.replace(..., { scroll: false })` + server-side filtering | Already |
| Raw `<img>` for 400 restaurant photos | Full-size originals over the wire; CLS; no WebP/AVIF | `next/image` + `images.remotePatterns` for the Supabase Storage host | At the moment the grid renders 400 photos |
| `count: 'exact'` on every page load | Full COUNT per request | Fine at 400; switch to `'estimated'` if it ever shows up in traces | ~100 000 rows |

---

## Security Mistakes

| Mistake | Risk | Prevention |
|---------|------|------------|
| `SECURITY DEFINER` without `SET search_path` (`handle_new_user()` today; `is_admin()` if added carelessly) | `search_path` hijacking → privilege escalation to the function owner | `SET search_path = ''` + fully schema-qualify every identifier inside the body; re-run Supabase Security Advisor |
| Storage write policy checking only `auth.uid() IS NOT NULL` (current state) | Any signed-in user — including an **unapproved viewer** — can overwrite any other user's restaurant image, or dump arbitrary files into the public bucket | Path-scope with `(storage.foldername(name))[1]` against a tastebook the requester owns; add a matching DELETE policy; set MIME/size limits on the bucket |
| Global `cuisine_categories` INSERT open to any authenticated user | Unapproved users pollute the shared taxonomy shown to every visitor; a vandalism/spam vector once signup is public | Restrict INSERT to `is_approved = true` owners; normalise names via trigger; case-insensitive unique index |
| `service_role` key in a `NEXT_PUBLIC_` var or committed to the repo for the import | Full RLS bypass on the production database, readable in the client bundle / on GitHub | Import runs locally from gitignored `.env.local`; rotate the key after the import completes |
| Trusting client-side validation only (all writes go through the browser anon client) | `website` / `google_maps_url` rendered into `href` with no scheme check → `javascript:` URI injection; unbounded field lengths | Validate scheme (`http`/`https` only) before storing *and* before rendering; add length CHECKs; move writes to Server Actions or an RPC |
| Assuming SELECT policies protect a **public** Storage bucket | Every uploaded image is world-readable by URL regardless of policy | Decide public-vs-private explicitly; if any image is ever sensitive, the bucket must be private + signed URLs |
| No route-level auth gate (`proxy.ts` only refreshes the session) | A new protected page added later fails open at the UI level | Centralise gating in `proxy.ts` matcher logic or a `requireUser()`/`requireAdmin()` helper — fail closed by default |
| Adding a permissive policy expecting it to restrict | Archived/unpublished content stays public forever | Rewrite the permissive `USING` expression, or use `AS RESTRICTIVE` |
| Import RPC left in the schema with `SECURITY DEFINER` after the one-time import | A permanent RLS-bypassing write endpoint callable by any authenticated user | `REVOKE EXECUTE ... FROM public, anon, authenticated`, or drop the function in a follow-up migration once the import is done |

---

## UX Pitfalls

| Pitfall | User Impact | Better Approach |
|---------|-------------|-----------------|
| Filter pill count ≠ number of results after clicking it (the `Math.round` vs `.in()` mismatch) | Destroys trust in the numbers on the flagship page; looks like data loss | Derive counts and filters from the same bucketing rule; assert equality in a test |
| `4.5` rendered as five full stars (`i < rating`) | 4.5 and 5.0 are visually indistinguishable — the entire point of the milestone is invisible | Partial-fill rendering (clip-path / layered SVG) |
| `{rating}.0` hardcoded suffix | Literally renders "4.5.0" | `rating.toFixed(1)` |
| Averages rounded down instead of to nearest half | A 3.4 average shows as 3.0; consistently unfair to higher-rated entries | Round to nearest half: `Math.round(x * 2) / 2`. Show the exact value next to the stars |
| Rounded display hiding real differences | 4.25 and 4.26 display as 4.0 and 4.5 — a hairline apart, a half-star different visually | Always show the numeric value alongside the stars; never let the glyphs be the only signal |
| Half-star input that requires precise pixel targeting | Frustrating on touch; the colleague enters wrong ratings 400 times | Large hit targets, keyboard arrows (`←`/`→` = ±0.5), a visible numeric readout, and an explicit "keine Bewertung" state |
| Fabricated placeholder ratings from the import | The colleague sees ratings he never gave on his own restaurants — the fastest way to lose the flagship user | Nullable sub-ratings + "noch nicht bewertet" state + a review queue |
| Mojibake in restaurant names (`CafÃ© GrÃ¼n`) | The public showcase looks broken; German search stops matching | Encoding validation gate on import with an umlaut canary row |
| Losing filters/scroll position when paginating | Re-filtering from scratch on every page change | Keep all filter state in `searchParams`; `scroll: false`; reset to page 1 only when filters change |
| Search input that pushes a history entry per keystroke | Back button is unusable | `router.replace` |
| Silent mutation failures (`admin-user-list.tsx`, image upload) | Approve button appears to work and doesn't; image upload silently keeps the old photo | Destructure `{ error }` on every mutation and surface it — especially during a 400-row import |
| Design overhaul before the star component is settled | The star widget gets built twice | Build the half-star primitive in P2 as a token-driven component so P6 restyles rather than rebuilds |

---

## "Looks Done But Isn't" Checklist

- [ ] **RLS recursion fix:** often only `profiles` is fixed — verify **zero** occurrences of `FROM public.profiles` inside any policy body (`select qual from pg_policies`), and test as a real admin user, not in the SQL editor.
- [ ] **`is_admin()`:** often missing `SET search_path = ''` and the `REVOKE`/`GRANT` pair — verify `proconfig IS NOT NULL` in `pg_proc`.
- [ ] **Storage policies:** often missing the **DELETE** policy and the path scoping — verify an unapproved viewer cannot `PUT` to another tastebook's folder, and that deleting a restaurant can delete its image.
- [ ] **Half-star migration:** often stops at the DB + input widget — verify `rating-display.tsx` partial fill, the `.0` suffix, and the `search-and-filter.tsx` count/filter consistency.
- [ ] **Half-star migration:** often forgets `.in()` → range filters — verify clicking every rating pill returns exactly the count shown on it.
- [ ] **Sub-rating nullability:** often deferred to import time — verify the decision is made *and migrated* in P2, and that the UI has a "keine Bewertung" state.
- [ ] **Migration files:** often still `001_*` — verify `supabase migration list` shows them applied **remotely**, and that `cuisine_categories` has 40 rows on the new project.
- [ ] **Fresh Supabase project:** often missing the go-live smoke test — verify signup → admin approval → create tastebook → create restaurant → upload image → public page, end to end, on the real deployed URL.
- [ ] **Signup:** often untested under collision — verify two concurrent signups with the same derived slug both succeed with distinct slugs.
- [ ] **Vercel env vars:** often set for Production only — verify a preview deployment also works, and grep `.next/static` for the correct Supabase project ref.
- [ ] **Env validation:** often skipped because the app "works" — verify that unsetting a var produces a named, descriptive error rather than a runtime `TypeError`.
- [ ] **Import:** often validated only on a 5-row sample — verify the full 400-row dry run reports zero unknown cuisines, zero duplicates, zero encoding anomalies, and zero missing required fields *before* any write.
- [ ] **Import:** often not idempotent — verify running it twice produces the same row count.
- [ ] **Import:** often leaves orphans — verify `restaurants` with zero `restaurant_cuisines` = 0, and that every non-null `image_url` resolves to an existing object.
- [ ] **Import RPC:** often left executable — verify `EXECUTE` is revoked (or the function dropped) after the import.
- [ ] **Pagination:** often lacks a tiebreaker — verify no restaurant appears on two pages after a bulk import with identical `created_at`.
- [ ] **Server-side filtering:** often missing `!inner` — verify a narrow cuisine filter returns a small count, not 400 rows with empty chips.
- [ ] **Archived restaurants:** often "fixed" by adding a policy — verify a direct link to an archived restaurant 404s for anonymous visitors *and* still renders for its owner.
- [ ] **German search:** often loses `config: "german"` in a refactor — verify searching `Cafés` matches `Café` and that a compound/inflected German term still matches.
- [ ] **Security Advisor:** often never run on the new project — verify zero ERROR-level findings in Dashboard → Advisors before go-live.

---

## Recovery Strategies

| Pitfall | Recovery Cost | Recovery Steps |
|---------|---------------|----------------|
| RLS recursion reaches production | LOW | It's a policy-only fix. `DROP POLICY` + recreate with `is_admin()` in a forward migration. No data affected. Minutes of downtime for admin flows only. |
| Migration silently skipped, app deployed against empty DB | LOW | Rename the file, `supabase db push`, verify with `migration list`. The app was never functional, so no data to lose. |
| Migration drift after a dashboard edit | MEDIUM | `supabase db diff` to capture the delta into a proper migration, then `supabase migration repair --status applied`. If unrecoverable: `supabase db dump` a new baseline and clear `supabase_migrations.schema_migrations`. Avoid — this is why "no dashboard edits" is a rule. |
| Wrong rating type (`real`) shipped before import | LOW | `ALTER COLUMN ... TYPE numeric(2,1)` while the table is still small/empty. **Cost jumps to HIGH after the 400-row import** — do it in P2. |
| Half-stars imported as truncated integers (decimal-comma bug) | HIGH | The `.5` information is **gone** — it's not in the database and not recoverable from it. Requires re-running the import from the source spreadsheet. Mitigation: keep the source spreadsheet and the raw extraction output as versioned artifacts, and never let the import be the only copy. |
| Encoding corruption (mojibake) in imported names | MEDIUM | Recoverable if the corruption is a clean single round-trip (`Buffer.from(s,'latin1').toString('utf8')`), unrecoverable if it's lossy (`?` substitution). Re-import is safer. Keep the import idempotent so re-import is cheap. |
| Taxonomy polluted with duplicate cuisines | MEDIUM | Merge script: pick canonical rows, repoint `restaurant_cuisines.cuisine_id`, delete duplicates, then add the case-insensitive unique index. Tedious but mechanical. |
| Partial import (restaurants without cuisines) | MEDIUM if idempotent, HIGH if not | With `import_key` upsert: delete the partial rows and re-run. Without it: manual reconciliation against the spreadsheet across 400 rows. **This is the single strongest argument for the idempotency key.** |
| Fabricated placeholder ratings committed | HIGH | Indistinguishable from real data unless a `needs_review` marker was added. Recovery = the colleague re-reviews 400 restaurants. Prevention is the only real answer. |
| `service_role` key leaked (committed or `NEXT_PUBLIC_`) | MEDIUM | Rotate immediately in the Supabase dashboard, purge from git history (`git filter-repo`), redeploy. Assume the old key is compromised. |
| Storage bucket vandalised (unscoped write policy) | MEDIUM | Objects are overwritten in place with `upsert: true` — originals are gone unless versioning is on. Re-upload from the source PPTX. Fix the policy first. |
| Pagination duplicates/missing rows | LOW | Add the tiebreaker to `.order()`. Display-only bug, no data impact. |
| Adopted `use cache`, edits appear not to save | MEDIUM | Either move writes to Server Actions with `updateTag`/`revalidatePath`, or revert `cacheComponents`. Revert is one config line — which is why this should be an explicit decision, not a drift. |

---

## Pitfall-to-Phase Mapping

| Pitfall | Prevention Phase | Verification |
|---------|------------------|--------------|
| RLS recursion (incomplete fix) | P1 | Zero `FROM public.profiles` in any `pg_policies.qual`; admin CRUD on profiles/tastebooks/restaurants works as a real admin user |
| `SECURITY DEFINER` mutable `search_path` | P1 (re-check P3) | `pg_proc.proconfig IS NOT NULL` for all `prosecdef` functions; Security Advisor clean |
| Storage policy scoping + missing DELETE | P1 (applied P3) | Unapproved viewer cannot write to a foreign path; owner can delete own image |
| Permissive-policy semantics (archived stays public) | P1 | Anonymous direct link to an archived restaurant 404s; owner still sees it |
| RLS per-row cost (`auth.uid()`, `TO`, joins, indexes) | P1 (re-verified P5 with 400 rows) | No bare `auth.uid()` in `pg_policies`; `explain analyze` shows an InitPlan, not a per-row loop |
| Duplicate restaurants / taxonomy explosion | P1 (constraints) + P4 (validation) | Case-insensitive unique indexes exist; `cuisine_categories` count still 40 after import |
| `auth.users` trigger / signup slug collision | P1 (robust trigger) + P3 (go-live gate) | Two concurrent same-slug signups both succeed with distinct slugs |
| Migration drift / squash-vs-forward decision | P1 (decide) + P3 (enforce) | `supabase db diff` empty against a clean checkout; documented "no dashboard edits" rule |
| Rating type choice (`numeric(2,1)`) | P2 | Column type + step CHECK present; `insert ... 3.7` rejected by the database |
| Sub-rating nullability decision | P2 | Migration reflects the decision; UI has a "keine Bewertung" state; import needs no fabricated values |
| Half-star display/filter latent bugs | P2 (re-verified P5) | 4.5 renders as 4.5 stars and "4,5"; every filter pill's count equals its result count |
| Migration filename / `db push` skip | P3 | `supabase migration list` shows applied remotely; `cuisine_categories` = 40 rows |
| Vercel env var scoping / inlining / leakage | P3 | Preview and Production both work; `.next/static` contains the correct project ref; no `service_role` anywhere in the bundle or repo |
| Env validation (silent `undefined`) | P3 | Removing a var produces a named error, not a runtime `TypeError` |
| CSV encoding / delimiter / decimal comma | P4 | Umlaut canary row survives byte-identical; imported ratings include `.5` values |
| PPTX/OCR rating ambiguity | P4 (accuracy gate before building the pipeline) | Measured error rate on a 30-row hand-verified sample, reported before the full run |
| Import atomicity / partial failure | P4 | Single-transaction RPC; running the import twice is a no-op; zero restaurants without cuisines |
| Image import (non-transactional, chicken-and-egg) | P4 | Second idempotent pass; every non-null `image_url` resolves; failed uploads don't roll back rows |
| Import RPC left executable | P4 (cleanup) | `EXECUTE` revoked or function dropped in a follow-up migration |
| Pagination stability (tiebreaker, 1000-row cap) | P5 | No row on two pages; explicit `.limit()` everywhere; `data.length` asserted against `count` |
| Embedded filter without `!inner` | P5 | Narrow cuisine filter returns the expected small count, not 400 |
| Everything dynamic / no caching / `use cache` adoption | P5 | Narrowed `proxy.ts` matcher; `React.cache()` on auth reads; explicit go/no-go on Cache Components |
| Search-as-you-type history spam | P5 | Back button returns to the previous page in one press |
| Star component rebuilt twice | P2 → P6 | P6 restyles the P2 primitive via tokens; no new star implementation |

---

## Sources

**Official documentation (HIGH confidence)**
- [Supabase — Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security) — policy semantics, `TO` clause, security definer guidance
- [Supabase — RLS Performance and Best Practices](https://supabase.com/docs/guides/troubleshooting/rls-performance-and-best-practices-Z5Jjwv) — benchmark numbers (179ms→9ms, 170ms→<0.1ms, 178 000ms→12ms, 9 000ms→20ms)
- [Supabase — Errors when creating / updating / deleting users](https://supabase.com/docs/guides/troubleshooting/dashboard-errors-when-managing-users-N1ls4A) — `supabase_auth_admin` permission model, "Database error saving new user"
- [Supabase — Database Migrations](https://supabase.com/docs/guides/deployment/database-migrations) and [CLI: migration repair](https://supabase.com/docs/reference/cli/supabase-migration-repair) — `<timestamp>_name.sql` requirement, drift repair
- [Supabase — Performance and Security Advisors](https://supabase.com/docs/guides/database/database-advisors) — `function_search_path_mutable`
- [Supabase — JS `range()`](https://supabase.com/docs/reference/javascript/range) / [`limit()`](https://supabase.com/docs/reference/javascript/limit) — row cap behaviour
- [PostgREST — Resource Embedding](https://docs.postgrest.org/en/v12/references/api/resource_embedding.html) — `!inner` and the empty-array default
- [PostgREST — Transactions](https://docs.postgrest.org/en/v12/references/transactions.html) — one transaction per request
- [Next.js 16 — Caching](https://nextjs.org/docs/app/getting-started/caching) — `cacheComponents` is opt-in; runtime APIs (`cookies`/`headers`/`searchParams`) cannot be read inside `use cache`
- [Next.js 16 — Revalidating](https://nextjs.org/docs/app/getting-started/revalidating) — `updateTag` vs `revalidateTag` vs `revalidatePath`
- [Vercel — Environment variables](https://vercel.com/kb/guide/how-to-add-vercel-environment-variables) — build-time inlining, per-environment scoping

**Primary source verification (HIGH confidence)**
- PostgreSQL `src/backend/optimizer/util/clauses.c`, `inline_function()` — verified directly (REL_17_STABLE, line 4591-4598) that `prosecdef` and a non-null `proconfig` each independently disqualify a function from inlining. This **disproves** the widely-repeated blog claim that SQL-language `SECURITY DEFINER` functions get inlined and lose their definer context.

**Community / issue trackers (MEDIUM confidence)**
- [supabase/supabase — Restricting Access on Auth, Storage, and Realtime Schemas (21 Apr 2025)](https://github.com/orgs/supabase/discussions/34270) — what `postgres` may and may not do in those schemas
- [supabase/supabase — Cannot Update Storage RLS: "must be owner of table objects" (#36611 / #36418)](https://github.com/orgs/supabase/discussions/36611) — `ALTER TABLE storage.objects` now rejected
- [supabase/supabase — postgres role lacks ownership of auth.users, cannot CREATE TRIGGER (#38887)](https://github.com/orgs/supabase/discussions/38887) — resolution: run as `postgres`
- [supabase/supabase — Fixing Function Search Path Mutable prevents inlining (#33131)](https://github.com/supabase/supabase/issues/33131) — the security/perf tension (not applicable to `SECURITY DEFINER` functions, per the source-code verification above)
- [supabase/cli — `db push` migration version mismatches (#6036)](https://github.com/supabase/cli/issues/6036) — filename/version handling
- [PostgREST — numeric type in JSON output (#2596)](https://github.com/PostgREST/postgrest/discussions/2596) and [supabase/cli #582](https://github.com/supabase/cli/issues/582) — `numeric` → JS `number` precision limits
- [vercel/next.js — searchParams receiving stale cached values with Cache Components (#88535)](https://github.com/vercel/next.js/discussions/88535) and [use cache + revalidateTag inconsistencies (#91785)](https://github.com/vercel/next.js/discussions/91785)
- [vercel/community — build uses preview ENV variables when merging into production (#4916)](https://github.com/vercel/community/discussions/4916)
- ["Why your Supabase query stops at exactly 1000 rows (and never tells you)"](https://dev.to/michelfaure/why-your-supabase-query-stops-at-exactly-1000-rows-and-never-tells-you-4g57) — silent truncation
- [mozilla/addons-frontend — Average star ratings should be rounded to the nearest half star (#4784)](https://github.com/mozilla/addons-frontend/issues/4784) — rounding-direction pitfall
- ["Impact of rounded rating display and confidence cues", EJIS 34(5), 2025](https://www.tandfonline.com/doi/full/10.1080/0960085X.2025.2471074) — display-rounding distorts user expectations
- [Locoia — Working with CSV files in Excel (Umlaute und Sonderzeichen)](https://docs.locoia.com/best-practice-guides/working-with-csv-files-in-excel-umlaute-and-special-characters) and [neatcsv — CSV Encoding Explained](https://neatcsv.com/blog/csv-encoding-explained) — CP1252/BOM/mojibake
- python-pptx extraction practitioner writeups on grouped shapes, tables, and SmartArt limits

**Project-specific (HIGH confidence — read directly)**
- `supabase/migrations/001_initial_schema.sql` — schema, policies, triggers, seeds
- `.planning/codebase/CONCERNS.md` — existing bugs, tech debt, security findings
- `src/app/[slug]/page.tsx`, `src/components/search-and-filter.tsx`, `src/components/rating-display.tsx`, `src/proxy.ts`, `next.config.ts`, `package.json`

---
*Pitfalls research for: multi-user restaurant-rating platform (Next.js 16 + Supabase), brownfield half-star / import / hardening / deployment milestone*
*Researched: 2026-08-07*
</content>
</invoke>
