# Feature Research

**Domain:** Personal restaurant-rating collection / "food diary" web platform (single-curator public tastebooks, multi-user capable)
**Researched:** 2026-08-07
**Confidence:** MEDIUM-HIGH (competitor behavior verified across multiple current sources; UX guidance from established a11y/UX standards; some component-library detail is MEDIUM)

---

## Domain Framing

Tastebook sits in an unusual spot in this ecosystem. Almost every comparable product is a **mobile-first, social, crowd-aggregating discovery app** (Beli, Crumble, Truffle, Yummi, Savor, Vivino, Google Maps). Tastebook is a **web-first, single-curator, publicly readable body of work** — closer to Letterboxd's *profile page* or an Eater 38 / Infatuation *guide* than to a discovery app.

That framing drives every recommendation below:

- The reader is mostly **anonymous and not logged in**. Public-page quality is the product.
- The writer is **one person with 400+ entries** who maintains everything by hand.
- The value is a **trusted single palate**, not a crowd average. Features that dilute the single-author voice are anti-features here even though they are table stakes elsewhere.

---

## Feature Landscape

### Table Stakes (Users Expect These)

Features users assume exist. Missing these = product feels incomplete.

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| **Half-star ratings, 1.0–5.0 in 0.5 steps, all 5 criteria** | Every comparable product offers sub-integer granularity: Letterboxd 0.5–5.0, Crumble 0–5 in 0.1 steps, Beli 0–10. Integer-only 1–5 reads as coarse/unfinished. | MEDIUM | Schema is `smallint CHECK BETWEEN 1 AND 5` on 5 columns (`001_initial_schema.sql:43-47`). Must become `numeric(2,1)` + `CHECK (x*2 = floor(x*2))` (or `smallint` 2–10 half-points). **Blocks the import** — sequence per PROJECT constraint. |
| **Half-star *display* that actually renders halves** | A 4.5 that renders as 4 or 5 destroys trust in the whole rating system. | MEDIUM | **Hidden blocker:** current `rating-display.tsx` uses emoji glyphs (⭐🍽️💁🕯️💶). Emoji cannot be reliably half-filled via clip-path/gradient across platforms (color-font rendering varies). Half stars force a move to **SVG icons** — which means the rating primitive gets rebuilt as part of the design overhaul anyway. Treat as one work item, not two. |
| **Numeric value shown alongside stars** | Round-number bias means users read numbers faster than counting glyphs; halves are easy to misread at small sizes. | LOW | German locale: render `4,5` not `4.5` (`Intl.NumberFormat('de-DE')`). App is `lang="de"`. |
| **Server-side search + filter + pagination** | 400+ entries loaded in one payload is slow, and clients from Vivino/Beli/Letterboxd expect instant filtering. | MEDIUM-HIGH | Already flagged in PROJECT. Note the current design filters cuisines/styles **in JS after fetch** (`[slug]/page.tsx:62-76`) — that has to move into SQL, which is the actual hard part, not the `LIMIT/OFFSET`. |
| **Explicit sort control** (rating ↓, recently added, name A–Z, last visited) | Vivino sorts cellars by quantity/vintage/readiness; Beli's core artifact *is* a ranked list; Letterboxd offers ~8 sort orders. A 400-item collection with one fixed order feels broken. | LOW-MEDIUM | Cheap once pagination is server-side. Default should be **rating ↓** — it is a *rating* book. Encode in URL (`?sort=`), consistent with existing URL-state pattern. |
| **Result count + facet counts that reflect current filters** | Faceted-search standard: counts prevent zero-result dead-ends and set expectations. | MEDIUM | **Conflict alert:** filter pill counts are currently computed client-side from the already-fetched list (`search-and-filter.tsx`). Once results are paginated, that source of truth disappears. Counts must be computed server-side (a second aggregate query or a Postgres RPC) — plan for it in the same phase. |
| **Removable filter chips + "Alle Filter zurücksetzen"** | Standard faceted-nav expectation; with 4 filter dimensions users lose track of active state. | LOW | Show applied filters above results with individual × and a clear-all. |
| **Useful empty state** (zero results → "clear filters" CTA) | Multi-facet filtering reliably produces empty sets. | LOW | Currently unaddressed. |
| **Deep-linkable, back-button-safe list state** | Readers share links to "his Italian 5-star picks". | LOW | Already correct — URL search params drive server render. Keep it; do not regress to client-only state. |
| **Restaurant detail with full criteria breakdown, notes, address, photo, links** | Users clicking a 4.5 want to know *why*. | LOW | Exists. Design overhaul should make the 5-criteria breakdown a visual centerpiece, not a footnote. |
| **Curator profile header on the tastebook page** (name, avatar, bio, KPIs) | Letterboxd profiles lead with avatar + bio + favorites + counts; without it a 400-item list has no author and no credibility. | LOW-MEDIUM | KPI tiles exist. Missing: avatar, bio/intro text, "since / last updated". Requires small `profiles` additions (`bio`, `avatar_url`, `location`). |
| **Mobile-responsive reading experience** | Majority of shared-link traffic will be mobile. | MEDIUM | Part of design overhaul. Half-star *input* on mobile is the specific risk (see below). |
| **Photo per restaurant with a sane fallback** | Every competitor is photo-forward (Yummi is explicitly "photo-first"). A grid of grey placeholders looks broken. | LOW | `image_url` exists but 400 imported rows likely have **no images**. Design a deliberate, attractive no-photo card variant (initial letter / cuisine icon / typographic card) — do not leave a grey box. This is a real design requirement, not a nicety. |
| **Shareable link previews (OG image + title/description)** | Core Value is "public and beautiful on the net". A shared link with no preview card undercuts that directly. | LOW-MEDIUM | Next.js 16 `opengraph-image.tsx` per route; can render name + rating + cuisine. Cheap, high perceived polish. |
| **Permanently-closed handling** | Restaurant data rots. Users mistrust lists that send them to closed venues. | LOW | `is_closed` column already exists — surface it visually and let it be filtered/deprioritized rather than hidden. |

---

### Differentiators (Competitive Advantage)

Features that set the product apart. Not required, but valuable.

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| **Featured-curator landing (editorial framing)** | The Eater 38 / Infatuation model: an authored intro, a defined canon, a named critic. No consumer app offers this — they all show crowd averages or your own private log. This *is* the Core Value. | LOW-MEDIUM | Homepage hero: portrait, 2–3 sentence story ("400+ Restaurants, seit 20xx, selbst getestet"), headline numbers, and 3–4 curated entry points (Top 25 / Favoriten / nach Küche / zuletzt getestet) instead of a bare grid link. |
| **Transparent 5-criteria scoring** | Beli, Truffle, Google Maps give one number. Vivino gives one number. Showing Küche/Service/Ambiente/Preis separately makes the verdict *auditable* — this is what makes a curator trustworthy. | LOW (exists) | Elevate in the redesign: a compact 4-bar breakdown on the card, full breakdown on detail. Research on multi-aspect restaurant rating confirms both patterns (separate + overall) coexist in practice. |
| **Overall stays independently rated, not computed** | An auto-computed weighted average would make Overall redundant and would flatten the curator's judgement ("great food, forgive the service"). | ZERO (a decision, not code) | Explicit decision to record. Optionally *display* the arithmetic mean beside the curator's Overall as a secondary signal — the divergence is itself interesting content. |
| **Derived "Top 25" / "Beste je Küche" views** | Beli's entire product is a ranked list; Letterboxd's most-shared artifact is a list. With 400 rated entries these views cost one query and generate the most shareable pages. | LOW | Pure query + route (`/[slug]/top`). Highest value-per-effort item on this table. |
| **Rich taxonomy filtering (40 cuisines × styles × tags)** | Google Maps lists have no taxonomy; Beli has flat tags. A 40-cuisine taxonomy over 400 entries is a genuinely better browse experience. | LOW (exists) | The asset is already built. Make it visible in the redesign — cuisine as a first-class navigational axis, not a filter pill buried in a drawer. |
| **Curator's Favoriten as an editorial "seal"** | A boolean pick from a trusted palate is a stronger signal than a 4.5. | LOW (exists) | Give it distinct visual treatment; make it a top-level entry point from the landing page. |
| **Native German UX + German full-text search** | Beli/Crumble/Letterboxd/Savor are English-first. German FTS config, `4,5` formatting, German taxonomy labels. | LOW (exists) | Already implemented (`fts` with German config). Preserve it — do not let a component library silently reintroduce `4.5`. |
| **List/compact view alongside grid** | At 400 entries a photo grid means endless scrolling; a dense sortable list is how power readers actually scan a large collection (Letterboxd offers density options). | LOW-MEDIUM | Grid = discovery/browse, list = scan/compare. Toggle persisted in URL. Especially valuable given many rows will lack photos. |
| **City / district structured field + filter** | 400 restaurants presumably span multiple cities. "Wo?" is the second question after "Wie gut?". | LOW *if done during import*, HIGH later | **Schema gap:** only free-form `address text` exists — no city, no lat/lng, no price band. Backfilling 400 rows by hand later is brutal. **Add `city` (and optionally `district`, `price_level`) columns to the import spreadsheet template now.** Highest-leverage decision in this document. |
| **Dynamic OG images per restaurant/tastebook** | Turns every shared link into a branded card. | LOW-MEDIUM | See table stakes; listed here because *done well* it is a differentiator versus every competitor's app-store-locked content. |

---

### Anti-Features (Commonly Requested, Often Problematic)

Features that seem good but create problems.

| Feature | Why Requested | Why Problematic | Alternative |
|---------|---------------|-----------------|-------------|
| **Beli-style pairwise comparison ranking** | It is the buzziest mechanic in the space and produces a clean ordered list. | Requires ~O(n log n) comparisons — roughly 3,400 head-to-head decisions to seed 400 existing entries. Fundamentally incompatible with an already-rated back catalogue and with a multi-criteria model. | Derive ranked lists from the existing rating columns (sort by `rating_overall`, tie-break on `rating_cuisine`). Same artifact, zero data entry. |
| **Crowd-averaged ratings / public reviews from other users** | "More reviews = more trust", the Yelp/Google reflex. | Destroys the entire premise. The product's value is *one* named palate. A crowd average makes it a worse Google Maps. | Multiple *separate* tastebooks per user (already the model). Cross-user comparison belongs in the social milestone, never as an averaged score. |
| **Infinite scroll on public list pages** | Feels modern, matches mobile apps. | Breaks back-button, breaks deep-linking to a position, hurts crawlability, and prevents "seeing the whole collection". UX guidance is explicit: infinite scroll suits aimless discovery, pagination suits organization and precision — a rating reference book is the latter. | Server-paginated pages with URL state, optionally a "Mehr laden" button that still updates the URL. |
| **Full CSV import wizard (upload → map columns → validate → commit)** | It is the documented best-practice import UX. | That best practice is for *recurring, self-serve, many-user* imports. This is a **one-time, developer-executed, 400-row** load explicitly scoped as non-repeatable. A wizard is weeks of work used once. | The **spreadsheet template *is* the schema contract** (Letterboxd's own importer works this way: match the expected headers). Build a dry-run-capable script + an admin-only trigger, a validation report listing bad rows, and an `external_ref` column for idempotency so re-runs don't duplicate. |
| **Dish-level ratings** | Crumble and Savor do it; it is the obvious "more detail" ask. | Multiplies data-entry burden across 400 restaurants for a curator who already has to hand-fill a spreadsheet. Source PowerPoint almost certainly lacks it. | Free-text `notes` (exists) carries "unbedingt die Ente bestellen" at zero cost. Revisit only if the curator asks. |
| **Auto-computed weighted overall score** | Looks rigorous; standard in multi-criteria academic systems. | Overrides the curator's judgement and makes the most important number un-editable. Weights would be arbitrary. | Keep Overall curator-entered; optionally display the mean as a secondary, clearly-labelled figure. |
| **Gamification (XP, streaks, levels, leaderboards)** | Beli and Crumble both use it and it drives their engagement. | Their goal is daily logging by many users. Tastebook's goal is a finished, beautiful reference work by one expert. Streaks on a curated book are noise, and there is nobody to compete with. | Meaningful stats instead: total tested, average rating, cuisine distribution, "seit X Jahren". |
| **Public comments on restaurants** | Natural "engagement" ask. | Comments are the point where moderation, spam, and abuse-reporting obligations begin — a permanent operational cost, on a product with no moderation capacity. | Defer to social milestone, and even there prefer reactions over free text initially. |
| **Map view with pins, in this milestone** | Google Maps and Beli both centre on maps; users will ask. | No `lat`/`lng` in the schema → requires geocoding 400 free-form addresses (cost, rate limits, error rate), a map library, tile provider billing, and marker clustering at 400 pins. HIGH complexity for a browse mode that competes with the ranked list. | Ship `google_maps_url` (already in schema) as a per-restaurant "Auf Google Maps öffnen" link. Capture `city` during import so a *later* map is cheap. Reassess post-launch. |
| **Multiple tastebooks per user** | Schema already allows it. | Already Out of Scope in PROJECT.md; adds routing/ownership/UI surface for zero current users. | One tastebook per user in v1; keep the schema flexibility. |
| **Repeatable/syncing import** | "What if the PowerPoint changes?" | Explicitly out of scope; a sync path implies conflict resolution against online edits, which is the hardest part of import. | One-way, one-time, then online-only maintenance. |
| **Quarter-star or 0.1-step ratings** | Crumble uses 0.1 increments; "more precision must be better". | Directly contradicts observed behavior: Letterboxd users already *under-use* half stars versus a 10-point scale (round-number bias). Finer steps yield noise, not signal, and make touch input hopeless. | 0.5 steps, full stop. |

---

## Feature Dependencies

```
[Half-star schema migration (numeric/half-point + CHECK)]
    └──BLOCKS──> [400+ restaurant import]            (PROJECT constraint: avoid double migration)
    └──requires──> [SVG-based rating primitive]
                       └──couples-with──> [Design overhaul]   (emoji cannot render halves)

[Server-side filtering + pagination]
    └──requires──> [Cuisine/style filtering moved from JS into SQL]
    └──BREAKS──> [Client-computed facet pill counts]
                       └──requires──> [Server-side facet count query / RPC]
    └──enables──> [Sort controls]
    └──enables──> [List/grid density toggle]

[Import spreadsheet template design]
    └──DETERMINES──> [city / district / price_level availability]
                       └──enables──> [Location filter]
                       └──enables──> [Map view (much later)]
    (capturing these costs ~0 now, ~400 manual edits later)

[Import executed]
    └──enables──> [Featured-curator landing looking credible]
    └──enables──> [Derived Top 25 / Beste-je-Küche views]

[profiles.bio / avatar_url]
    └──enables──> [Curator profile header]
                       └──enables──> [Featured-curator landing]

[Public identity + slugs]  (already exists)
    └──enables──> [Follows]  ──> [Activity feed]  ──> [Reactions]  ──> [Comments]
                                     └──requires──> [Moderation capability]  (cost cliff)

[Crowd-averaged ratings] ──CONFLICTS──> [Single-curator trust model]
[Pairwise comparison ranking] ──CONFLICTS──> [Existing 5-criteria absolute ratings]
[Infinite scroll] ──CONFLICTS──> [Deep-linkable/shareable list state]
```

### Dependency Notes

- **Half stars block the import:** re-migrating 400 rows after the fact is the exact cost PROJECT.md is avoiding. Non-negotiable ordering.
- **Half stars couple to the design overhaul:** the current emoji-glyph rating primitive physically cannot render a half fill. Rebuilding it as SVG is *required* for half stars and *also* what the redesign would do. Doing them in separate phases means building the primitive twice. Sequence half-star display work so it lands with (or immediately before) the visual direction is chosen — otherwise the mockups will show a component that has to be rebuilt.
- **Pagination breaks facet counts:** the existing filter pills derive their counts from the fully-fetched restaurant array. The moment results are paginated, those counts silently become wrong (they'll count only the current page). This must be handled in the same phase, not discovered afterward.
- **The import template is a one-shot schema decision:** any field not captured in the spreadsheet costs ~400 manual edits to add later. Decide `city`, `district`, `price_level`, `last_visited_at`, `is_favorite`, and `external_ref` *before* the template goes to the colleague.
- **Expect partial extraction:** PROJECT notes ratings are embedded as images in the PowerPoint and prior extraction attempts only partly worked. The template needs an explicit "needs manual entry" state and the import needs to tolerate incomplete rows (or the curator will be blocked on a 400-row spreadsheet).
- **Comments are the moderation cost cliff:** follows and feeds are cheap and low-risk; free-text public comments are where ongoing operational burden begins. Order the social backlog accordingly.

---

## Half-Star UX: Specific Guidance

**Input (dashboard form) — the risky part**

- Dominant pattern: **two click targets per star** (left half = `.5`, right half = the whole value). Used by ReUI's Base-UI rating and Reka UI (`step={0.5}`).
- **Touch is the failure mode.** A 24px star split in half yields 12px targets — below WCAG 2.5.8 AA (24×24 CSS px) and far below the 44×44 practical guidance; sub-44px targets show materially higher error rates. Mitigation: render the *input* stars large (≥44px tall, halves ≥24px wide) even though *display* stars are small. Large input stars are also a legitimate design flourish.
- Provide a non-star fallback for the edit form (a `Select`/segmented control with the 10 values, or +/− steppers). This is cheap insurance and helps a curator entering 400 values.
- **Accessibility:** `role="radiogroup"` with 10 radios and per-option `aria-label` ("3,5 Sterne"), arrow-key navigation, focus lands on the checked option (W3C APG Radio Group pattern). Native `<input type=radio>` in a `<fieldset>` gets most of this for free.
- Consider `clearable` semantics carefully: schema has `NOT NULL` ratings, so "no rating" is not currently representable. Do not add a clear affordance unless nullable ratings are intended.

**Display (public pages)**

- SVG icons with a clipped/gradient half fill, plus the numeric value (`4,5`) adjacent. Do not rely on emoji.
- Ensure the half-fill direction is correct and visually unambiguous at card size (~16px) — if it isn't, drop to number-plus-single-star at small sizes.
- Keep the 4 sub-criteria's distinct icons if the design supports it, but they must become SVG too.

**Expectation setting**

- Documented **round-number bias**: Letterboxd's 3.5 option is used far less than IMDb's equivalent 7/10, despite identical granularity. Expect most entries to stay on whole values. Half stars are about *permitting* nuance for the handful of "not quite a 5" cases — not about producing a new distribution. Don't over-invest in features that assume heavy half-star usage.

---

## Social Feature Exploration Backlog (v2+ — for the brainstorming deliverable only)

Explicitly **not** in this milestone. Captured because PROJECT.md asks for an idea store.

**How comparable products do it**

| Product | Social model |
|---------|--------------|
| **Beli** | Friend feed of recent logs; "Match Score" (taste compatibility between two users); friend-weighted recommendations; leaderboards/streaks; friend-visible maps. |
| **Crumble** | Private-by-default, friends-only visibility; three distinct rating signals shown per venue (friends / platform / public); XP levels, weekly challenges. |
| **Letterboxd** | Follow graph; activity feed; likes and comments on reviews/lists; "friends' ratings" shown on every film page; public lists as the primary social artifact. |
| **Google Maps** | Shared lists via link, optional co-editing by invitees — collaboration without a follow graph. |
| **Vivino** | Community-average score plus followable users; largely aggregate-first. |

**Suggested progression (cheapest and safest first)**

1. **Follow** — `follows(follower_id, followee_id)` + follower/following counts on the profile. Nearly free.
2. **Activity feed** — new/updated ratings from followed curators. **Deliberately use fanout-on-read** (a single SQL join against `follows`): the fanout-on-write / celebrity-problem architecture is for millions of users and is pure over-engineering at this scale. Revisit only if a feed query becomes slow with real data.
3. **Reactions** (a single "Gefällt mir" on a rating) — social signal without moderation burden.
4. **Cross-curator comparison on a restaurant** — "3 Kuratoren haben hier bewertet: 4,5 / 4,0 / 3,5". The natural multi-user payoff that *doesn't* collapse into a crowd average, and structurally the most distinctive social idea available here.
5. **Taste-match score** (Beli-style) — computable from overlapping restaurants with the existing 5-criteria data; genuinely differentiating.
6. **Collaborative / shared lists** (Google Maps model) — "unsere Berlin-Liste".
7. **Comments** — last, because moderation, spam handling, and reporting become permanent obligations.

**Explicitly park:** streaks, XP, leaderboards, check-ins, DMs, stories, algorithmic ranking of the feed.

---

## MVP Definition

### Launch With (v1 — this milestone)

- [ ] **Half-star schema + input + SVG display across all 5 criteria** — blocks the import; also the visible "this got better" signal
- [ ] **Security/stability fixes (RLS recursion, storage scoping, slug collisions, typed client)** — cannot deploy without them
- [ ] **Fresh Supabase + Vercel deployment** — nothing is real until it's live
- [ ] **One-time import of 400+ restaurants** — the Core Value *is* the 400 entries
- [ ] **Server-side filter/sort/pagination + server-side facet counts** — 400 entries make the current all-at-once load untenable
- [ ] **Sort control (rating ↓ default, recently added, A–Z)** — trivial once pagination exists; a rating book needs a rating order
- [ ] **Design overhaul incl. no-photo card variant and 5-criteria breakdown treatment** — most imported rows will have no image
- [ ] **Featured-curator landing with profile header (avatar, bio, stats)** — the homepage promise in PROJECT.md
- [ ] **Filter chips + clear-all + empty state** — 4 filter dimensions without these is a dead end
- [ ] **Feature-exploration document (social backlog)** — explicit milestone deliverable

### Add After Validation (v1.x)

- [ ] **Derived Top 25 / Beste je Küche views** — trigger: the collection is live and people share links. Best value-per-effort item not in v1.
- [ ] **List/compact density toggle** — trigger: feedback that scrolling 400 cards is tedious
- [ ] **Dynamic OG images** — trigger: first time a link is shared and looks bland
- [ ] **City/district filter** — trigger: import data actually contains structured location (decide the *column* in v1, ship the *filter* in v1.x)
- [ ] **Curator "last updated" / recently added strip** — trigger: returning readers ask "what's new"
- [ ] **Own domain** — trigger: ready to promote publicly

### Future Consideration (v2+)

- [ ] **Follows + activity feed** — defer: needs more than one active curator to mean anything
- [ ] **Cross-curator comparison per restaurant** — defer: same reason; strongest social idea when it arrives
- [ ] **Taste-match score** — defer: needs a follow graph and multiple populated tastebooks
- [ ] **Map view with clustering** — defer: needs geocoding; high cost, competes with the ranked list
- [ ] **Multiple tastebooks per user** — defer: already Out of Scope; schema is ready
- [ ] **Comments** — defer: moderation cost, no capacity
- [ ] **Public/self-serve import** — defer: explicitly a one-time operation

---

## Feature Prioritization Matrix

| Feature | User Value | Implementation Cost | Priority |
|---------|------------|---------------------|----------|
| Half-star schema + input + SVG display | HIGH | MEDIUM | P1 |
| Security/RLS fixes + deployment | HIGH (blocking) | MEDIUM | P1 |
| Import of 400+ restaurants | HIGH | HIGH | P1 |
| Server-side filter/sort/pagination + facet counts | HIGH | MEDIUM-HIGH | P1 |
| Design overhaul (incl. no-photo cards) | HIGH | MEDIUM-HIGH | P1 |
| Featured-curator landing + profile header | HIGH | LOW-MEDIUM | P1 |
| Sort control | MEDIUM-HIGH | LOW | P1 |
| Filter chips / clear-all / empty state | MEDIUM | LOW | P1 |
| `city` / `price_level` columns in import template | HIGH (later) | LOW (now) | **P1 — decide now, ship filter later** |
| Social feature exploration doc | MEDIUM | LOW | P1 (milestone deliverable) |
| Derived Top 25 / Beste-je-Küche views | HIGH | LOW | P2 |
| List/grid density toggle | MEDIUM | LOW-MEDIUM | P2 |
| Dynamic OG images | MEDIUM | LOW-MEDIUM | P2 |
| City/district filter (UI) | MEDIUM-HIGH | LOW (if column exists) | P2 |
| Follows + activity feed | MEDIUM | MEDIUM | P3 |
| Cross-curator comparison | HIGH (at scale) | MEDIUM | P3 |
| Map view | MEDIUM | HIGH | P3 |
| Comments | LOW | HIGH (ongoing) | P3 / never |

---

## Competitor Feature Analysis

| Feature | Beli | Letterboxd | Vivino | Google Maps Lists | **Tastebook approach** |
|---------|------|------------|--------|-------------------|------------------------|
| Rating scale | 0–10 via pairwise comparison | 0.5–5.0 stars, half steps | 1–5 with decimals, community avg | 1–5 integer stars | **1.0–5.0 in 0.5 steps, absolute** |
| Multi-criteria | No (single score) | No | No | No | **Yes — 5 criteria, independently rated** ← key differentiator |
| Overall score | Derived from ranking | User-entered | Community average | Community average | **Curator-entered, never computed** |
| Primary artifact | Personal ranked top-100 | Profile + diary + lists | Personal cellar | Saved list | **Public tastebook page** |
| Browse at scale | Ranked list + map | Paginated grid, many sorts, density options | Filter by region/grape/vintage/pairing; sort by quantity/vintage/readiness | Map + flat list | **Paginated grid/list, sort + taxonomy facets** |
| Map | Yes, core | No | No | Yes, core | **Deferred — `google_maps_url` link only** |
| Profile page | Stats, rank, lists | Avatar, bio, top-4 favorites, stats, diary, lists, followers | Cellar overview by type/grape/region | None | **Avatar, bio, KPIs, favorites, top lists** |
| Import | No | Yes — CSV, IMDb-compatible headers, into account/list/watchlist | No | No | **One-time spreadsheet→CSV script, admin-only** |
| Export | No | Pro only ($35/yr) — 5 CSVs | No | Limited | **Not in v1; cheap goodwill feature later** |
| Social | Friend feed, match score, leaderboards, streaks | Follow, feed, likes, comments, lists | Follow + community averages | Shared/collaborative lists | **None in v1; explicit backlog** |
| Gamification | Heavy | Light (stats) | Light | None | **None — deliberate anti-feature** |
| Platform | iOS/Android | Web + apps | Web + apps | Web + apps | **Web-first, mobile-responsive** ← structural advantage for public shareability |
| Privacy default | Social | Public | Public | Private | **Public — the whole point** |

---

## Sources

**Competitor / domain analysis**
- Restaurant ranking apps comparison, July 2026 (Beli, Crumble, Truffle, Yummi, Savor, Google Maps rating systems and features) — https://crumble.me/guides/restaurant-ranking-apps — MEDIUM (vendor-authored comparison; corroborated for Beli by App Store listing)
- Beli App Store listing (ranked lists, maps, friend newsfeed, Match Score, tags, filters) — https://apps.apple.com/us/app/beli/id1478375386 — HIGH (official)
- Letterboxd FAQ / Welcome / Pro (profile favorites, diary, stats, lists, followers) — https://letterboxd.com/about/faq/, https://letterboxd.com/about/pro/ — HIGH (official)
- Letterboxd importing data (CSV, IMDb-compatible headers, import targets) — https://letterboxd.com/about/importing-data/ — HIGH (official)
- Vivino Cellar feature (filters: region/grape/vintage/pairing; sorts: quantity/vintage/readiness) — https://www.vivino.com/en/wine-news/discover-vivinos-wine-cellar-feature — HIGH (official)
- Google Maps Lists (list types, custom lists, map overview per list, private/shared/collaborative) — https://blog.google/products-and-platforms/products/maps/keep-track-your-favorite-places-and-share-them-friends/, https://support.google.com/maps/answer/7280933 — HIGH (official)
- Personal restaurant tracker landscape (Yummi, Eatlist, Bite Logs, Bitetrail, Restaurant Ratings) — app store listings via search — MEDIUM
- Eater 38 / The Infatuation editorial guide format — https://www.theinfatuation.com/all/guides — MEDIUM

**Rating scale & half-star UX**
- "How rating scales shape movie reviews", Datawrapper, 2025-07-03 (round-number bias; Letterboxd 3.5 vs IMDb 7; ceiling effect; narrow vs wide scales) — https://www.datawrapper.de/blog/movie-reviews-rating-scales — HIGH
- W3C WAI-ARIA APG Radio Group pattern + Rating Radio Group example — https://www.w3.org/WAI/ARIA/apg/patterns/radio/ — HIGH (standard)
- Reka UI Rating (`step` prop for half/quarter, Radio Group underneath, hoverable/clearable, disabled display mode) — https://reka-ui.com/docs/components/rating — HIGH (official docs)
- ReUI Rating for shadcn on Base UI (`@base-ui/react`, half-star mode splitting each star into two click targets, readonly/editable, install via `shadcn add @reui/rating`) — https://reui.io/docs/components/base/rating — MEDIUM (docs excerpt on half-star click mechanics was less explicit than the summary listing; verify before adopting)
- Accessible tap target sizes (WCAG 2.5.8 = 24×24 AA; 44×44 practical; error rates for undersized targets) — https://www.smashingmagazine.com/2023/04/accessible-tap-target-sizes-rage-taps-clicks/ — HIGH
- Letterboxd mobile rating UX critique (small stars, half-star affordance not discoverable) — https://medium.com/@paufuertesvila/the-optimization-of-an-app-290ae79a4b93 — LOW (single designer case study; directionally consistent with tap-target research)

**Browsing / filtering at scale**
- Pagination vs infinite scroll guidance (precision vs discovery; URL state; virtualization) — https://blog.logrocket.com/ux-design/pagination-vs-infinite-scroll-ux/, https://www.smashingmagazine.com/2022/03/designing-better-infinite-scroll/ — MEDIUM-HIGH
- Faceted search best practices (dynamic facet counts, removable chips, clear-all, most-discriminating facet first) — https://www.fact-finder.com/blog/faceted-search/ — MEDIUM
- Map UI patterns for list/detail and marker clustering at city scale — https://mapuipatterns.com/list-details/ — MEDIUM

**Import UX**
- Spreadsheet import UX flow (file → map → validate → submit; template CSV; row-level errors; client + server validation) — https://blog.csvbox.io/spreadsheet-import-ux/, https://dromo.io/blog/ultimate-guide-to-csv-imports — MEDIUM

**Social architecture (backlog context)**
- Activity feed pattern and fanout-on-write vs fanout-on-read tradeoffs (celebrity problem is a scale-driven concern) — https://uxpatterns.dev/patterns/social/activity-feed, https://www.techinterview.org/post/3233476400/designing-a-news-feed-where-fanout-falls-apart/ — MEDIUM

**Multi-criteria rating**
- Multi-aspect restaurant rating: separate attribute ratings coexisting with an overall score; weighted composites — https://lib.jucs.org/article/78240/download/pdf/816276 — MEDIUM

**Internal (read directly)**
- `/Users/mrballer/dev/tastebook/.planning/PROJECT.md`
- `/Users/mrballer/dev/tastebook/.planning/codebase/ARCHITECTURE.md`
- `/Users/mrballer/dev/tastebook/supabase/migrations/001_initial_schema.sql` (lines 29–51: confirms `address text` free-form with no `lat`/`lng`/`city`/`price_level`; `visit_count`, `last_visited_at`, `is_favorite`, `is_closed`, `google_maps_url` all present; ratings are `smallint CHECK BETWEEN 1 AND 5`)

---

## Open Questions for Requirements

1. **Do imported entries have photos?** If not, the no-photo card design becomes a P1 design requirement, not an edge case.
2. **Is the collection single-city or multi-city?** Determines whether `city` is a must-capture import column or a nice-to-have.
3. **Should `rating_price` remain "value for money" or become a price band (€–€€€€)?** They are different things and users read the star as price level. A separate `price_level` column would resolve the ambiguity — and must be decided before the import template ships.
4. **Are ratings ever absent in the source data?** Schema is `NOT NULL` on all five; if the PowerPoint has partial ratings, either the columns become nullable or the curator must fill gaps manually before import.
5. **Is a "wieder hingehen?" (would return) signal wanted?** Common in trackers, cheap to add — but only cheap *before* the import template is finalized.

---
*Feature research for: personal restaurant-rating collection / public curated tastebook*
*Researched: 2026-08-07*
