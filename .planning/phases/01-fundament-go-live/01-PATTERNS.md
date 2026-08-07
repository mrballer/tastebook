# Phase 1: Fundament & Go-Live — Pattern Map

**Mapped:** 2026-08-07
**Files analyzed:** 31 (10 new, 21 modified)
**Analogs found:** 21 / 31 (10 have no analog — see "No Analog Found")

> **Read this first:** This repo is a single-migration, zero-test Next.js 16 app. The strongest analog for most of Phase 1 is *the file being replaced*. Three areas (pgTAP tests, `scripts/`, `.rpc()` calls) have **no precedent at all** — for those, this document records the convention the phase **establishes**, not a pattern to copy.
>
> **The one deliberate convention break:** the new baseline migration intentionally does **not** copy the old file's SQL style (see §M1 "Deliberate deltas"). Every other file follows its analog.

---

## File Classification

### New files

| New file | Role | Data Flow | Closest Analog | Match Quality |
|----------|------|-----------|----------------|---------------|
| `supabase/migrations/20260807000000_initial_schema.sql` | migration | batch DDL | `supabase/migrations/001_initial_schema.sql` | exact (it is the file being squashed) |
| `supabase/tests/_helpers.sql` | test fixture | batch | — | **none** |
| `supabase/tests/010-schema.sql` | test | batch | — | **none** |
| `supabase/tests/020-rls-admin.sql` | test | batch | — | **none** |
| `supabase/tests/030-rls-archived.sql` | test | batch | — | **none** |
| `supabase/tests/040-storage.sql` | test | batch | — | **none** |
| `supabase/tests/050-signup-slug.sql` | test | batch | — | **none** |
| `supabase/tests/060-hygiene.sql` | test (static introspection) | batch | — | **none** |
| `scripts/verify-schema.sql` | script | batch query | — | **none** (source = RESEARCH §11 verification block) |
| `scripts/smoke-concurrent-signup.mts` | script (e2e smoke) | request-response | `src/app/signup/actions.ts:31-40` + `src/lib/supabase/client.ts:1-8` | partial |
| `src/lib/env.ts` | config module | — | `src/lib/utils.ts` (module shape only) | role-match (weak) |
| `src/lib/slug.ts` | utility | transform | `src/lib/utils.ts` + the two duplicated `generateSlug` bodies | role-match |
| `src/types/database.types.ts` | type (generated) | — | `src/types/database.ts` | exact (same `Row`/`Insert`/`Update` shape) |
| `.env.example` | config | — | — | **none** (no dotfile config exists) |
| `.nvmrc` | config | — | — | **none** |
| `supabase/config.toml` | config (CLI-generated) | — | — | **none** — produced by `supabase init`, do not hand-write |

### Modified files

| Modified file | Role | Data Flow | Closest Analog | Match Quality |
|---------------|------|-----------|----------------|---------------|
| `src/lib/supabase/client.ts` | service factory | request-response | itself + `src/lib/supabase/server.ts` | exact |
| `src/lib/supabase/server.ts` | service factory | request-response | itself | exact |
| `src/lib/supabase/middleware.ts` | middleware | request-response | `src/lib/supabase/server.ts` (cookie contract) | exact |
| `next.config.ts` | config | — | itself (7 lines, currently empty) | exact |
| `package.json` | config | — | itself (`scripts` block, lines 5-10) | exact |
| `README.md` | docs | — | — | none (create-next-app boilerplate, full rewrite) |
| `src/app/admin/page.tsx` | route (Server Component) | request-response | itself lines 5-19 (guard) · **`.rpc()` has no analog** | role-match |
| `src/components/admin-user-list.tsx` | component (client) | CRUD | itself lines 11-37 | exact |
| `src/app/signup/page.tsx` | component (client form) | request-response | itself lines 38-55 | exact |
| `src/app/signup/actions.ts` | server action | request-response | `src/app/login/actions.ts:11-20` | exact |
| `src/app/login/page.tsx` | component (client form) | request-response | itself | exact |
| `src/app/[slug]/page.tsx` | route (Server Component) | CRUD read | itself + `src/app/dashboard/page.tsx` | exact |
| `src/app/dashboard/page.tsx` | route (Server Component) | CRUD read | itself + `src/app/[slug]/page.tsx` | exact |
| `src/app/page.tsx` | route (Server Component) | CRUD read | `src/app/[slug]/page.tsx:145-166` | exact |
| `src/app/[slug]/restaurant/[id]/page.tsx` | route (Server Component) | CRUD read | `src/app/[slug]/page.tsx:157-162` | exact |
| `src/app/dashboard/restaurant/[id]/edit/page.tsx` | route (Server Component) | CRUD read | `src/app/[slug]/page.tsx:157-162` | exact |
| `src/components/search-and-filter.tsx` | component (client) | transform | itself lines 8-14, 128-146 | exact |
| `src/components/rating-display.tsx` | component (presentational) | — | itself lines 3-19 | exact |
| `src/components/restaurant-card.tsx` | component (presentational) | — | itself lines 102, 113-119 (prop pass-through only) | exact |
| `src/components/restaurant-form.tsx` | component (client) | CRUD + file-I/O | itself line 288 (`catch (err: any)`) | exact |
| `src/proxy.ts` | middleware entry | request-response | itself (likely untouched) | exact |

---

## Pattern Assignments

### M1. `supabase/migrations/20260807000000_initial_schema.sql` (migration, batch DDL)

**Analog:** `supabase/migrations/001_initial_schema.sql` — the file being deleted. Everything in §1.1 of RESEARCH is copied verbatim from it; everything in §1.2 is deleted from it.

**Copy verbatim — enum + table DDL shape** (analog lines 4, 7-17):

```sql
CREATE TYPE public.user_role AS ENUM ('viewer', 'owner', 'admin');

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text NOT NULL,
  display_name text NOT NULL,
  slug text NOT NULL UNIQUE,
  avatar_url text,
  is_approved boolean NOT NULL DEFAULT false,
  role public.user_role NOT NULL DEFAULT 'viewer',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
```

Column set, FK targets, `ON DELETE CASCADE`, and `created_at`/`updated_at` defaults carry over unchanged for `profiles`, `tastebooks` (20-27), `restaurants` (30-51), `cuisine_categories` (54-58), `style_categories` (61-64), `tags` (67-70), and the three join tables (73-89).

**Copy verbatim — generated FTS column + GIN index** (analog lines 98-103) — but move it *inline into `CREATE TABLE public.restaurants`* per RESEARCH §1.1:

```sql
ALTER TABLE public.restaurants ADD COLUMN fts tsvector
  GENERATED ALWAYS AS (
    setweight(to_tsvector('german', coalesce(name, '')), 'A') ||
    setweight(to_tsvector('german', coalesce(notes, '')), 'B')
  ) STORED;
CREATE INDEX idx_restaurants_fts ON public.restaurants USING gin(fts);
```

**Copy body, add `search_path` — updated_at trigger** (analog lines 106-119):

```sql
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_updated_at_profiles BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_tastebooks BEFORE UPDATE ON public.tastebooks
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_restaurants BEFORE UPDATE ON public.restaurants
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
```

The three `CREATE TRIGGER` statements are copied **exactly**; only `set search_path = ''` is added to the function (RESEARCH §2.4).

**Copy trigger wiring, replace body — `handle_new_user`** (analog lines 122-138). The `CREATE TRIGGER` line is copied unchanged; the function body is fully replaced by RESEARCH §4.3:

```sql
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
```

**Copy verbatim — seed data** (analog lines 141-161, all three blocks). This is the highest-value copy in the phase: 40 cuisines, 6 styles, 5 tags, exact German spellings including `Österreichisch`, `Sri Lankisch`, `Sushi & Fisch`, `Café`. Add `ON CONFLICT (name) DO NOTHING` to each (RESEARCH §1.1):

```sql
INSERT INTO public.cuisine_categories (name) VALUES
  ('Afghanisch'), ('Afrikanisch'), ('Armenisch'), ('Asiatisch'),
  ...
  ('Thailändisch'), ('Tibetanisch'), ('Türkisch'), ('Vietnamesisch');
```

**Copy verbatim — RLS enable block** (analog lines 164-172): all nine `ALTER TABLE public.<t> ENABLE ROW LEVEL SECURITY;` statements carry over unchanged. **Do not add a tenth for `storage.objects`** — RESEARCH §1.3/§5.3 (error 42501).

**Copy shape, replace content — storage bucket + policies** (analog lines 269-276):

```sql
INSERT INTO storage.buckets (id, name, public) VALUES ('restaurant-images', 'restaurant-images', true);

CREATE POLICY "Anyone can view restaurant images" ON storage.objects
  FOR SELECT USING (bucket_id = 'restaurant-images');
```

The bucket id/name `'restaurant-images'` is load-bearing — it is hard-coded in `src/components/restaurant-form.tsx:175` and `:182`. Keep it. Everything else in this block is replaced by RESEARCH §5.2/§5.3.

**DELETE, do not carry over** (RESEARCH §1.2) — these exact analog blocks are the bugs being fixed:

```sql
-- analog lines 210-221: the recursion source. THREE of these.
CREATE POLICY "Admins can do anything on profiles" ON public.profiles
  FOR ALL USING (
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin')
  );

-- analog lines 192-193: BROW-08 violation
CREATE POLICY "Restaurants are publicly readable" ON public.restaurants
  FOR SELECT USING (true);

-- analog lines 273-276: any logged-in user may overwrite any file
CREATE POLICY "Users can update own restaurant images" ON storage.objects
  FOR UPDATE USING (bucket_id = 'restaurant-images' AND auth.uid() IS NOT NULL);

-- analog lines 237-244 (x3): the two-table join inside a policy
CREATE POLICY "Owners can manage restaurant cuisines" ON public.restaurant_cuisines
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.restaurants r
      JOIN public.tastebooks t ON t.id = r.tastebook_id
      WHERE r.id = restaurant_id AND t.owner_id = auth.uid()
    )
  );
```

Also deleted: `idx_profiles_slug` (94), `idx_tastebooks_owner` (95), `idx_restaurants_archived` (93).

**Deliberate deltas from the analog's style — apply consistently across the whole new file:**

| Aspect | Analog (`001_initial_schema.sql`) | New baseline | Why |
|--------|-----------------------------------|--------------|-----|
| Keyword case | `CREATE TABLE`, `USING (true)` | lowercase `create table`, `using (true)` | All DDL in RESEARCH §1-§5 is lowercase; mixing the two inside one file is worse than either |
| Index naming | `idx_restaurants_tastebook` (line 92) | `restaurants_tastebook_id_idx` | Postgres-native suffix form, matches RESEARCH §1.7 |
| Policy naming | `"Restaurants are publicly readable"` (192) | `"restaurants_select_active"` | `<table>_<cmd>_<scope>`, greppable, matches RESEARCH §3 |
| Constraint naming | anonymous inline `CHECK (...)` (43-47) | named `constraint restaurants_rating_overall_check check (...)` | `GET STACKED DIAGNOSTICS constraint_name` in the slug retry loop (RESEARCH §1.6) needs stable names |
| `auth.uid()` | bare (178, 186, 198, ...) | `(select auth.uid())` or `(select private.x())` | FOUND-05 |
| `TO` clause | absent everywhere | mandatory on every policy | FOUND-05, asserted by `060-hygiene.sql` |
| `WITH CHECK` on UPDATE | absent everywhere (178, 189, 201) | mandatory | Otherwise an owner can move a row to a foreign `owner_id`/`tastebook_id` |

The planner should state this style switch once, in the migration plan, so no reviewer "restores consistency" with the deleted file.

---

### M2. `src/lib/supabase/server.ts` (service factory, request-response)

**Analog:** itself. This is the canonical cookie contract in the repo; `middleware.ts` is its sibling variant. Preserve the `getAll`/`setAll` block and the German-context comment exactly — only the two argument expressions and the generic change.

**Current, full file (27 lines) — the part that must NOT change:**

```ts
import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";

export async function createClient() {
  const cookieStore = await cookies();

  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,        // <- replaced
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,   // <- replaced
    {
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options)
            );
          } catch {
            // Called from Server Component — ignored, proxy handles session refresh.
          }
        },
      },
    }
  );
}
```

**Three deltas, identical in all three factories** (RESEARCH §7.2, §8.1, §9.2):

1. `import type { Database } from "@/types/database.types";` + `import { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY } from "@/lib/env";`
2. `createServerClient` → `createServerClient<Database>`
3. `process.env.X!` → `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`

**Naming/export pattern to preserve:** all three modules export a function literally named `createClient` (`client.ts:3`, `server.ts:4`) — 15+ call sites import it as `createClient` from one of two paths. Do not rename, do not add a default export (CONVENTIONS: named exports only outside `page.tsx`/`layout.tsx`).

**Import-order pattern for the new imports** (`src/app/dashboard/page.tsx:1-18`): external libs → `@/*` internal → icons last. Type-only imports use the explicit `type` keyword (`src/proxy.ts:1`, `src/components/header.tsx:16`).

---

### M3. `src/lib/supabase/client.ts` (service factory, request-response)

**Analog:** `src/lib/supabase/server.ts` (sibling) — same three deltas, no cookie block.

**Full current file (8 lines):**

```ts
import { createBrowserClient } from "@supabase/ssr";

export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
  );
}
```

Note it is **sync** while `server.ts` is `async` — callers differ (`const supabase = createClient()` in `admin-user-list.tsx:23` vs `const supabase = await createClient()` in `admin/page.tsx:6`). Keep both signatures as-is.

---

### M4. `src/lib/supabase/middleware.ts` (middleware, request-response)

**Analog:** `src/lib/supabase/server.ts` for the cookie contract; itself for the response-rebuild pattern.

**Current `setAll` — the shape the `@supabase/ssr` 0.12.4 `headers` parameter is added to** (lines 15-23):

```ts
setAll(cookiesToSet) {
  cookiesToSet.forEach(({ name, value }) =>
    request.cookies.set(name, value)
  );
  supabaseResponse = NextResponse.next({ request });
  cookiesToSet.forEach(({ name, value, options }) =>
    supabaseResponse.cookies.set(name, value, options)
  );
},
```

Per RESEARCH §8.3 this becomes `setAll(cookiesToSet, headers)` with an added `Object.entries(headers).forEach(...)` — it is additive, the three existing statements stay.

Line 28 `await supabase.auth.getUser();` is the `getClaims()` candidate (RESEARCH §8.2, Claude's Discretion). Whatever is chosen, the surrounding `let supabaseResponse` / `return supabaseResponse` frame (lines 5, 30) must survive — it is the only session-refresh path in the app (`src/proxy.ts:4-6`).

---

### M5. `src/lib/env.ts` (config module, NEW)

**Analog:** `src/lib/utils.ts` — the only non-Supabase module in `src/lib/`, and the shape reference: no directive, no default export, plain named exports.

```ts
import { clsx, type ClassValue } from "clsx"
import { twMerge } from "tailwind-merge"

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}
```

**Anti-pattern being removed** — the exact 6 lines this module exists to delete (`client.ts:5-6`, `server.ts:8-9`, `middleware.ts:8-9`):

```ts
process.env.NEXT_PUBLIC_SUPABASE_URL!,
process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
```

`grep -rn "process.env" src/` currently returns exactly these 6 hits and nothing else — after the change it must return zero hits outside `src/lib/env.ts`. That is a directly verifiable gate (RESEARCH §9.2).

**Body:** copy RESEARCH §9.2 Ebene 2 verbatim. The literal `process.env.NEXT_PUBLIC_*` access form is mandatory (Next.js inlining rule) — no loop, no object map, no destructuring. Error strings follow the repo's German-user-facing convention (CONVENTIONS "Language / Localization"), prefixed `[tastebook]`.

---

### M6. `src/lib/slug.ts` (utility, transform, NEW)

**Analog:** the two duplicated bodies that get deleted into it. They are currently byte-identical.

`src/app/signup/actions.ts:9-14`:
```ts
const slug = (formData.get("slug") as string)
  .toLowerCase()
  .replace(/[^a-z0-9\s-]/g, "")
  .replace(/\s+/g, "-")
  .replace(/-+/g, "-")
  .trim();
```

`src/app/signup/page.tsx:17-24`:
```ts
function generateSlug(name: string) {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .replace(/\s+/g, "-")
    .replace(/-+/g, "-")
    .trim();
}
```

CONVENTIONS calls this out explicitly: *"duplicated in `src/app/signup/actions.ts:9-14` and `src/app/signup/page.tsx:17-24`. When touching slug logic, keep both copies in sync or extract to `src/lib/utils.ts`."* RESEARCH §4.4 requires extraction **and** behaviour alignment with `public.slugify()` (umlauts: `Müller` → `mueller`, not `mller`).

Module placement follows STRUCTURE "Shared Utilities": top-level `src/lib/` for cross-cutting helpers.

---

### M7. `src/types/database.types.ts` (generated types, NEW) / `src/types/database.ts` (DELETED)

**Analog:** `src/types/database.ts` — identical `Row`/`Insert`/`Update` shape, which is exactly what `supabase gen types` emits.

```ts
export interface Database {
  public: {
    Tables: {
      profiles: {
        Row: {
          id: string;
          email: string;
          display_name: string;
          slug: string;
          avatar_url: string | null;
          is_approved: boolean;
          role: UserRole;
          created_at: string;
          updated_at: string;
        };
        Insert: { ... };
        Update: { ... };
      };
```

**Verified fact the planner can rely on:** `grep -rn "types/database" src/` returns **zero hits**. The hand-written type is imported by no file. Deleting it is a pure removal with no call-site fallout; every consumer appears only *after* the generic is threaded through the factories.

`export type UserRole = "viewer" | "owner" | "admin";` (line 9) is likewise unreferenced — the generated file expresses it as `Database["public"]["Enums"]["user_role"]`.

---

### M8. The 27 `any` sites (7 files) — DEPL-05

**Analog:** none needed. The pattern is subtractive: once `createClient<Database>()` is in place, deleting the annotation lets inference do the work. Exact grep-verified inventory (2026-08-07):

| File | Lines | Shape |
|------|-------|-------|
| `src/app/dashboard/page.tsx` | 78, 80, 85, 91, 97, 103, 201, 204, 283 | `filter`/`reduce`/`map` over query rows |
| `src/app/[slug]/page.tsx` | 64, 66, 71, 73, 90, 94, 145, 158, 161 | same |
| `src/app/dashboard/restaurant/[id]/edit/page.tsx` | 86, 89, 92 | join-table mapping |
| `src/app/[slug]/restaurant/[id]/page.tsx` | 59, 63, 67 | join-table mapping |
| `src/app/page.tsx` | 36 | `tastebooks.map((tb: any) => ...)` |
| `src/components/search-and-filter.tsx` | 13 | `restaurants: any[]` prop |
| `src/components/restaurant-form.tsx` | 288 | `catch (err: any)` |

**Canonical before/after — nested join mapping** (`src/app/[slug]/page.tsx:63-76`, the densest cluster):

```ts
if (sp.cuisine) {
  filtered = filtered.filter((r: any) =>
    r.restaurant_cuisines?.some(
      (rc: any) => rc.cuisine_categories?.name === sp.cuisine
    )
  );
}
```

The `?.` / `?.some()` / `.filter(Boolean)` defensive chain (see also `:157-162`) stays — it is the established shape for PostgREST embedded rows and remains correct under generated types.

**`catch (err: any)` at `restaurant-form.tsx:288` is the one exception.** CONVENTIONS: *"acceptable for catch blocks … but prefer `catch (err) { const message = err instanceof Error ? err.message : "..." }` in new code."* RESEARCH §12 also exempts `catch` from the DEPL-05 grep gate. Existing German fallback to preserve:

```ts
} catch (err: any) {
  setError(err.message || "Ein Fehler ist aufgetreten.");
  setLoading(false);
}
```

**`search-and-filter.tsx:13` is different from the other 26** — it is a *prop* type, not an inferred callback param, so it needs an explicit type derived from the generated `Database`, not a deletion:

```ts
interface SearchAndFilterProps {
  slug: string;
  cuisines: { id: string; name: string }[];
  styles: { id: string; name: string }[];
  currentParams: { [key: string]: string | undefined };
  restaurants: any[];   // <- needs a named type, not just removal
}
```

The sibling props in that same interface (`cuisines`, `styles`) show the house style: inline structural types, `PascalCase` interface named `<Component>Props` (CONVENTIONS "Types/Interfaces").

---

### M9. The four nullable-rating break sites — FOUND-03 fallout

**Analog for the "no value" render:** the repo already has the exact convention — the en-dash `"–"`. `src/app/[slug]/page.tsx:97` and `src/app/dashboard/page.tsx:101` both already fall back to `: "–"` when the count is zero. Reuse that literal for null ratings; do not invent `"n/a"`, `"—"` (em dash) or `0`.

**Break site 1 — `src/app/[slug]/page.tsx:88-97`:**

```ts
// KPIs based on filtered results
const filteredCount = filtered.length;
const filteredFavorites = filtered.filter((r: any) => r.is_favorite).length;
const filteredAvg =
  filteredCount > 0
    ? (
        filtered.reduce((sum: number, r: any) => sum + r.rating_overall, 0) /
        filteredCount
      ).toFixed(1)
    : "–";
```

**Break site 2 — `src/app/dashboard/page.tsx:90-101`** (structurally identical, keep them structurally identical after the fix):

```ts
const allActive = restaurants?.filter((r: any) => !r.archived_at) || [];
const totalRestaurants = allActive.length;
const avgRating =
  totalRestaurants > 0
    ? (
        allActive.reduce(
          (sum: number, r: any) => sum + r.rating_overall,
          0
        ) / totalRestaurants
      ).toFixed(1)
    : "–";
```

Fix per RESEARCH §7.3: filter nulls out of **numerator and denominator**. **Never `?? 0`** — it corrupts the average (RATE-05).

**Break site 3 — `src/components/search-and-filter.tsx:132-137`:**

```ts
const ratingCounts: Record<number, number> = { 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 };

for (const r of restaurants) {
  if (r.is_favorite) favoriteCount++;
  const rounded = Math.round(r.rating_overall);
  if (rounded >= 1 && rounded <= 5) ratingCounts[rounded]++;
```

The `if (rounded >= 1 && rounded <= 5)` guard is already the right shape — a null-guard slots in ahead of it.

**Break site 4 — `src/components/rating-display.tsx`, the props** (lines 3-10, 51-59, 65-77):

```ts
interface RatingDisplayProps {
  rating: number;      // -> number | null
  emoji: string;
  max?: number;
  size?: "sm" | "md" | "lg";
  label?: string;
  showValue?: boolean;
}
```

Two places inside the component consume `rating` and both need the null branch:

```ts
<span key={i} className={i < rating ? "opacity-100" : "opacity-20"}>   // line 35
...
{showValue && (
  <span className="ml-1.5 text-sm font-semibold text-foreground">
    {rating}.0                                                          // line 43
  </span>
)}
```

Line 43's hard-coded `.0` suffix is a second, separate bug once ratings become `numeric(2,1)` (`3.5` would render `3.5.0`). Fix it here; the half-star widget itself is Phase 2.

**Six call sites that must keep compiling** (widening the prop is source-compatible, but verify each):
`src/components/restaurant-card.tsx:102` (`OverallRating`), `:113-119` (`SubRatings`), `src/app/[slug]/restaurant/[id]/page.tsx:107`, `:123-129`, `src/app/dashboard/page.tsx:227-231`, `src/app/[slug]/page.tsx:152-156` (passes all five ratings through `RestaurantCard`).

**Note, do not fix:** `src/components/restaurant-form.tsx:116-128` uses `restaurant?.rating_overall || 3` — invents a `3`. Harmless in Phase 1 (no data yet), Phase 2 list item (RESEARCH §7.3).

---

### M10. `src/app/admin/page.tsx` (route, request-response) — email-exposure fix

**Analog for the guard (copy this shape, it stays):** itself, lines 5-19 — the canonical auth+authz guard in the repo, also mirrored at `src/app/dashboard/page.tsx:24-43` and `src/app/dashboard/restaurant/[id]/edit/page.tsx:9-44`.

```ts
export default async function AdminPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .single();

  if (profile?.role !== "admin") redirect("/dashboard");
```

**The line that changes** (21-24) — `select("*")` on `profiles` is exactly what the column-GRANT revoke breaks:

```ts
  const { data: users } = await supabase
    .from("profiles")
    .select("*")
    .order("created_at", { ascending: false });

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-bold">Admin Panel</h1>
      <AdminUserList users={users || []} />
    </div>
  );
```

**⚠️ No analog for `.rpc()`.** `grep -rn "\.rpc(" src/` returns **zero hits** — this phase introduces the first RPC call in the codebase. The convention being established:

- Call site keeps the repo's `const { data } = await supabase.rpc("admin_list_profiles")` destructure-and-discard-error shape (CONVENTIONS "Server Components": *"`const { data } = await supabase.from(...)` discards `error` entirely"*). Consistent, but the planner may choose to check `error` here since it is a new call site — either is defensible; say which in the plan.
- Fallback stays `users || []` — the established null-guard for list props (`admin/page.tsx:29`, `[slug]/page.tsx:62`, `dashboard/page.tsx:78`).
- The RPC lives in `public` (PostgREST-exposed) while the *check* helper lives in `private` — RESEARCH §2.1/§10.1 R1.

---

### M11. `src/components/admin-user-list.tsx` (component, CRUD)

**Analog:** itself. The prop interface at lines 11-19 is the type contract that must match the new RPC's return shape:

```ts
interface UserProfile {
  id: string;
  email: string;          // now only reachable via the admin RPC
  display_name: string;
  slug: string;
  is_approved: boolean;
  role: string;
  created_at: string;
}

export function AdminUserList({ users }: { users: UserProfile[] }) {
  const router = useRouter();
  const supabase = createClient();
```

**Mutation pattern (unchanged by this phase, but note the gap):**

```ts
async function approveUser(id: string) {
  await supabase
    .from("profiles")
    .update({ is_approved: true, role: "owner" })
    .eq("id", id);
  router.refresh();
}

async function toggleAdmin(id: string, currentRole: string) {
  const newRole = currentRole === "admin" ? "owner" : "admin";
  await supabase.from("profiles").update({ role: newRole }).eq("id", id);
  router.refresh();
}
```

CONVENTIONS flags this explicitly: these *"do not check the returned `error` … failures fail silently"*. Relevant to Phase 1 because RLS UPDATE denial returns **0 rows and no error** (RESEARCH P-4) — a non-admin clicking these buttons would see a silent no-op. Not required by any Phase-1 requirement; record it, do not expand scope.

**German UI + `de-DE` date pattern to preserve** (lines 47, 59-60, 65, 98):

```tsx
<CardTitle>Ausstehende Freigaben ({pending.length})</CardTitle>
...
Slug: {u.slug} | Registriert:{" "}
{new Date(u.created_at).toLocaleDateString("de-DE")}
```

---

### M12. `src/app/signup/page.tsx` (client form) — R8 copy rewording

**Analog:** itself, lines 38-55. Only the paragraph text changes.

```tsx
if (success) {
  return (
    <div className="flex min-h-[60vh] items-center justify-center">
      <Card className="w-full max-w-md">
        <CardContent className="space-y-4 p-6 text-center">
          <h2 className="text-xl font-semibold">Registrierung erfolgreich!</h2>
          <p className="text-muted-foreground">
            Bitte bestätige deine E-Mail-Adresse. Sobald ein Admin dein Konto
            freigibt, kannst du dein Tastebook erstellen.
          </p>
          <Link href="/login" className={buttonVariants({})}>
            Zur Anmeldung
          </Link>
        </CardContent>
      </Card>
    </div>
  );
}
```

Sentence 1 is now false (confirmations disabled, RESEARCH R8); sentence 2 stays true. German copy, informal *du*, exclamation-mark heading — match that register.

---

### M13. `src/app/signup/actions.ts` (server action) — `.single()` → `.maybeSingle()`

**Analog:** `src/app/login/actions.ts:5-21` — the repo's server-action error contract in full:

```ts
"use server";

import { createClient } from "@/lib/supabase/server";

export async function login(formData: FormData) {
  const supabase = await createClient();

  const email = formData.get("email") as string;
  const password = formData.get("password") as string;

  const { data, error } = await supabase.auth.signInWithPassword({
    email,
    password,
  });

  if (error) {
    return { error: error.message };
  }

  return { success: true };
}
```

Contract: `"use server"` first line · `formData.get(...) as string` · `{ error: string } | { success: true }` · **never throw** (CONVENTIONS "Server Actions").

**The block that changes** (`signup/actions.ts:20-29`):

```ts
// Check slug uniqueness
const { data: existing } = await supabase
  .from("profiles")
  .select("id")
  .eq("slug", slug)
  .single();

if (existing) {
  return { error: "Dieser Slug ist bereits vergeben." };
}
```

Per RESEARCH §4.4: `.single()` → `.maybeSingle()`, and the hard `return { error: ... }` becomes a non-blocking hint. German error strings stay German.

---

### M14. `src/app/login/page.tsx` — R9, one-line deletion

**Analog:** itself. Line 19 only:

```ts
async function handleSubmit(formData: FormData) {
  setError("");
  setLoading(true);
  const result = await login(formData);
  console.log("[LOGIN CLIENT] Result:", JSON.stringify(result));   // <- delete
  if (result?.error) {
```

CONVENTIONS: *"leftover debugging code, not an established pattern … remove it before considering a change complete."* Nothing else in the file changes — the `window.location.href = "/dashboard"` full-page nav at line 25 with its comment is deliberate.

---

### M15. `next.config.ts` (config) — build-time env gate

**Analog:** itself. Entire current file:

```ts
import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  /* config options here */
};

export default nextConfig;
```

RESEARCH §9.2 Ebene 1 keeps this exact frame (`import type { NextConfig }`, `const nextConfig: NextConfig`, `export default nextConfig`) and inserts the `REQUIRED`/`missing`/`throw` block above the declaration. This is the one place in the codebase where dynamic `process.env[k]` indexing is correct (not bundled).

---

### M16. `package.json` (config)

**Analog:** itself, lines 1-10. New scripts append to this block; keep the existing four verbatim.

```json
{
  "name": "tastebook-temp",
  "version": "0.1.0",
  "private": true,
  "scripts": {
    "dev": "next dev",
    "build": "next build",
    "start": "next start",
    "lint": "eslint"
  },
```

Changes: `name` → `tastebook` (R10) · add `"engines": { "node": ">=22.18" }` · add `db:types`, `db:push`, `db:test`, `db:advisors`, `typecheck`, `smoke` (RESEARCH §12 Wave 0) · add `supabase@^2.111` to `devDependencies` (currently absent — `node_modules/.bin` has no `supabase`).

Note `"lint": "eslint"` with no path — that is intentional flat-config behaviour, do not "fix" it to `eslint .`.

`.nvmrc`: local Node is **v24.16.0**, npm 11.16.0. RESEARCH's `>=22.18` floor is compatible; pin `.nvmrc` to whatever the plan targets, and note `scripts/smoke-concurrent-signup.mts` relies on native `.mts` + `--env-file` (Node 24 ✓).

---

## Shared Patterns

### S1. Server Component auth/authz guard
**Source:** `src/app/admin/page.tsx:5-19` (canonical); duplicated at `src/app/dashboard/page.tsx:24-43`, `src/app/dashboard/restaurant/[id]/edit/page.tsx:9-44`
**Apply to:** any Server Component touched in this phase

```ts
const supabase = await createClient();
const { data: { user } } = await supabase.auth.getUser();
if (!user) redirect("/login");

const { data: profile } = await supabase
  .from("profiles").select("role").eq("id", user.id).single();
if (profile?.role !== "admin") redirect("/dashboard");
```

Fetch user → `redirect` → fetch profile/ownership → `redirect`/`notFound`. CLAUDE.md is explicit that these are **UX-only**; the real boundary is RLS. Do not let a plan present an app-layer guard as satisfying FOUND-04/BROW-08.

> Centralising this triplicated helper is **deferred to Phase 2** (CONTEXT `<deferred>`: server-only DAL). Do not extract it in Phase 1.

### S2. Server Action error contract
**Source:** `src/app/login/actions.ts:11-20`
**Apply to:** `src/app/signup/actions.ts`

```ts
const { data, error } = await supabase.auth.signInWithPassword({ email, password });
if (error) {
  return { error: error.message };
}
return { success: true };
```

Return objects, never throw. Consumed as `result?.error` / `result?.success` (`login/page.tsx:20-23`, `signup/page.tsx:30-35`).

### S3. Supabase client construction, one factory per context
**Source:** `src/lib/supabase/client.ts` (browser, sync) · `src/lib/supabase/server.ts` (RSC/actions, async) · `src/lib/supabase/middleware.ts` (proxy only)
**Apply to:** every file that talks to Supabase, including `scripts/smoke-concurrent-signup.mts`

Client Components: `const supabase = createClient();` from `@/lib/supabase/client` (`admin-user-list.tsx:5,23`).
Server Components/Actions: `const supabase = await createClient();` from `@/lib/supabase/server` (`admin/page.tsx:2,6`).
No memoisation, fresh client per call (CLAUDE.md "Global state").

### S4. Import order and path alias
**Source:** `src/app/dashboard/page.tsx:1-18`

```ts
import { redirect } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { OverallRating } from "@/components/rating-display";
import { Plus, Edit, Eye, Heart, UtensilsCrossed, Star, Archive } from "lucide-react";
```

External → `@/*` internal → `lucide-react` icons last. `@/*` → `./src/*` is the only alias in `tsconfig.json:21-23`; relative `../../` imports appear nowhere in `src/`.

### S5. German UI copy, English identifiers
**Source:** everywhere; e.g. `signup/actions.ts:17` `"Bitte einen gültigen Slug eingeben."`, `restaurant-form.tsx:289` `"Ein Fehler ist aufgetreten."`, `dashboard/page.tsx:55` `"Warte auf Freigabe"`
**Apply to:** `.env.example` comments, `src/lib/env.ts` messages, `next.config.ts` throw message, `README.md`, reworded signup copy

Dates always `new Date(x).toLocaleDateString("de-DE")` (`admin-user-list.tsx:60`). Column names, function names, SQL identifiers stay English.

### S6. Storage path convention — already correct, do not touch
**Source:** `src/components/restaurant-form.tsx:168-185`

```ts
const ext = imageFile.name.split(".").pop();
const path = `${tastebookId}/${restaurantId}.${ext}`;

const { error } = await supabase.storage
  .from("restaurant-images")
  .upload(path, imageFile, { upsert: true });
```

RESEARCH §5.1 verified this: `<tastebook_id>/<restaurant_id>.<ext>` is exactly what `(storage.foldername(name))[1]` scopes to. **No app change for FOUND-06** — only the policy. And `{ upsert: true }` at line 176 is why the broad storage SELECT policy must stay (RESEARCH §5.3).

### S7. Null-guard fallback style
**Source:** `admin/page.tsx:29` `users || []` · `[slug]/page.tsx:62` `restaurants || []` · `dashboard/page.tsx:78` `restaurants?.filter(...) || []` · `[slug]/page.tsx:97` `: "–"`
**Apply to:** every new null-handling site in M9 and M10

Empty-array coalesce for lists, `"–"` (en dash) for absent scalars. Do not introduce a third idiom.

### S8. Inline sub-component extraction
**Source:** `RatingInput` in `restaurant-form.tsx:50-87`, `FilterPill`/`ScrollableRow` in `search-and-filter.tsx:16-115`, `CreateTastebookButton` in `dashboard/page.tsx:306-328`
**Apply to:** any helper needed while fixing M9/M10

Private, non-exported, same file, above/below the main export. Promote to its own file only on second consumer (`rating-display.tsx` earned its file with 4+ callers).

---

## No Analog Found

The planner must fall back to RESEARCH.md for these. Do **not** let a plan imply an existing pattern is being followed.

| File(s) | Role | Data Flow | Reason | Authoritative source |
|---------|------|-----------|--------|----------------------|
| `supabase/tests/_helpers.sql`, `010-schema.sql`, `020-rls-admin.sql`, `030-rls-archived.sql`, `040-storage.sql`, `050-signup-slug.sql`, `060-hygiene.sql` | test | batch | **The repo has zero tests of any kind.** No test dir, no test framework, no `test` script in `package.json`, no config. There is no analog and inventing one would be false | RESEARCH §6.2, §6.3, §6.4 |
| `scripts/verify-schema.sql` | script | batch query | No `scripts/` directory exists | RESEARCH §11 verification block |
| `scripts/smoke-concurrent-signup.mts` | script (e2e) | request-response | No `scripts/`, no `.mts` file, no Node-script precedent | RESEARCH §12; partial shape from `signup/actions.ts:31-40` |
| `.env.example` | config | — | No dotfile config committed. `.gitignore:34` already covers `.env*`, so `.env.example` needs an explicit negation or rename check before the first commit | RESEARCH §9.3 |
| `.nvmrc` | config | — | Repo pins no runtime version today | RESEARCH §12 Wave 0 |
| `supabase/config.toml` | config | — | Does not exist; produced by `npx supabase init`, not hand-written | RESEARCH §11 step 6 |
| `supabase.rpc("admin_list_profiles")` call in `src/app/admin/page.tsx` | route | request-response | `grep -rn "\.rpc(" src/` → **zero hits**. First RPC call in the codebase | RESEARCH §10.3 R1 |
| `private.*` SECURITY DEFINER helpers | migration section | — | The existing migration has one SECURITY DEFINER function (`handle_new_user`, line 135) and no `private` schema, no grants block, no pinned `search_path` | RESEARCH §2.2, §2.3 |

### Convention established by `supabase/tests/*.sql` (no analog — this is new ground)

Since there is nothing to copy from, the phase defines the convention. Planner should state it once and apply it to all six files:

- **Location:** `supabase/tests/`, flat, numeric prefix `NNN-kebab-name.sql` (`010-schema.sql` … `060-hygiene.sql`). `pg_prove` runs `--ext .pg --ext .sql -r` over the directory, so the numeric prefix is the only ordering mechanism.
- **Transaction frame — every file, no exceptions** (this is also what makes the Docker-free fallback safe against the production project):
  ```sql
  BEGIN;
  SELECT plan(N);
  -- assertions
  SELECT * FROM finish();
  ROLLBACK;
  ```
- **Helpers are copy-pasted per file, not imported.** `pg_prove` shares no state between files; `pg_temp.act_as` / `act_as_anon` / `act_as_postgres` / `make_user` live in the transaction and vanish on `ROLLBACK` (RESEARCH §6.3). `_helpers.sql` is a source-of-truth copy, not an include.
- **No external dependency** — `basejump-supabase_test_helpers` explicitly rejected (would pull `pg_tle` + `http` + `dbdev`).
- **pgTAP itself is not in the migration** — the CLI creates and drops the extension around the run (RESEARCH §0 K-2).
- **Two assertion styles, both used:** static introspection against `pg_policies`/`pg_proc` (`020`, `060`) and dynamic role impersonation (`020`-`050`). The static ones are the ones that make a whole bug class untestable-to-reintroduce.
- **RLS denial on UPDATE/DELETE returns 0 rows, not an error** — assert with `is(count, 0::bigint)`, not `throws_ok` (RESEARCH §6.4, P-4). Only INSERT denial raises `42501`.
- **Language:** SQL comments in German (matching RESEARCH's DDL) or English — pick one in the plan. Test *descriptions* (third arg of pgTAP assertions) in RESEARCH are German; follow that.

---

## Metadata

**Analog search scope:** `src/` (44 files), `supabase/migrations/` (1 file), repo root config files
**Files scanned:** 51 · **Files read in full or in targeted excerpts:** 24
**Greps run:** `: any|as any|any[]` (27 hits, matches RESEARCH §7.3 exactly) · `.rpc(` (0 hits) · `process.env` (6 hits, all in `src/lib/supabase/`) · `types/database` (0 import sites) · `OverallRating|SubRatings|RatingDisplay` (6 call sites)
**Environment facts verified:** Node v24.16.0, npm 11.16.0, no `supabase` binary in `node_modules/.bin`, no `scripts/`, no `supabase/tests/`, no `supabase/config.toml`, no `.env.example`, no `.nvmrc`
**Pattern extraction date:** 2026-08-07
