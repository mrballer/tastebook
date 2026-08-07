# Google Maps Auto-Fill: Feasibility & Terms of Service

**Question:** Can Tastebook search a restaurant via Google Maps and pull all its data into our database — for free?
**Mode:** Feasibility
**Researched:** 2026-08-07
**Verdict:** **Viable with severe constraints — but NOT for the thing that was actually asked.**
**Confidence:** HIGH (pricing and ToS quoted verbatim from Google's current official pages)

---

## TL;DR

| Question | Answer |
|----------|--------|
| Is it technically possible? | Yes, trivially. Places API (New) returns every field we want. |
| Is it free at our scale? | **Yes, $0.00** for 400 one-time + 10/month. Verified against the current SKU price list. |
| Can we store the data? | **No.** Only `place_id` (forever) and lat/lng (30 days). Name, address, website, phone, hours, rating, price level, photos: **storage is contractually forbidden.** |
| So is it usable? | Only as (a) a place-ID resolver and (b) a live-rendered widget. Not as an auto-fill for our own database. |
| What should we do instead? | **OpenStreetMap.** Free, permanent storage explicitly permitted, measured coverage for Hamburg is good, no billing account needed. |

The cost question turns out to be the wrong question. Google is free at our scale. Google is also contractually unable to do what the user wants, and the compliant workaround (re-fetch everything on every page render, because caching is banned) costs roughly **$8 per page view** of the 400-restaurant grid. The blocker is legal, and the economics of the legal design make it worse, not better.

---

## 1. Which Google API, and which fields

**Places API (New)** — three relevant methods, all under `https://places.googleapis.com/v1/`:

| Method | Use |
|--------|-----|
| **Autocomplete (New)** | Type-ahead in the restaurant form. Returns suggestions + `placeId`. |
| **Text Search (New)** | Batch resolve `"Bullerei Hamburg"` → `placeId`. The bulk-import path. |
| **Place Details (New)** | `GET /v1/places/{placeId}` with an `X-Goog-FieldMask` header. Returns the actual data. |

Every field the user asked about exists. Billing is by **field mask tier**, and — critically — *"You are then billed at the highest SKU applicable to your request."*

| Wanted field | API field | Place Details SKU tier |
|--------------|-----------|------------------------|
| place_id | `id` | Essentials (IDs Only) — **free, unlimited** |
| photo references | `photos` | Essentials (IDs Only) — **free, unlimited** |
| Formatted address | `formattedAddress` | Essentials |
| City / postcode / street | `addressComponents`, `postalAddress` | Essentials |
| Coordinates | `location` | Essentials |
| Types (e.g. `italian_restaurant`) | `types` | Essentials |
| **Name** | `displayName` | **Pro** |
| Business status (closed?) | `businessStatus` | Pro |
| Google Maps deep link | `googleMapsUri` | Pro |
| **Website** | `websiteUri` | **Enterprise** |
| **Phone** | `internationalPhoneNumber` | Enterprise |
| **Opening hours** | `regularOpeningHours` | Enterprise |
| **Price level** | `priceLevel`, `priceRange` | Enterprise |
| **Google star rating** | `rating` | Enterprise |
| **Review count** | `userRatingCount` | Enterprise |
| Reviews, editorial summary | `reviews`, `editorialSummary` | Enterprise + Atmosphere |
| Photo bytes | Place Photos endpoint | separate **Place Details Photos** SKU |

Note the trap: `displayName` (the restaurant's name) is **Pro**, and `websiteUri` is **Enterprise**. Asking for name + address + website + hours + rating in one call bills the whole call at **Place Details Enterprise** — the tier with only **1,000 free calls/month**.

Source: [Place Data Fields](https://developers.google.com/maps/documentation/places/web-service/data-fields) (last updated 2026-08-06), [Usage and Billing](https://developers.google.com/maps/documentation/places/web-service/usage-and-billing).

---

## 2. What it costs in 2026

### The March 2025 change — confirmed

> *"To help you identify, evaluate, and test our Services, we are modifying the USD $200 monthly recurring credit by offering a free monthly usage threshold for each Core Services SKU."*
> — [Google Maps Platform pricing FAQ](https://developers.google.com/maps/billing-and-pricing/faq)

Effective **1 March 2025**. The old $200 credit applied "until February 28, 2025."

**Free monthly threshold, per SKU, recurring:**

| Tier | Free billable events / month / SKU |
|------|-----------------------------------|
| Essentials | **10,000** |
| Pro | **5,000** |
| Enterprise | **1,000** |

Some SKUs are marked "Unlimited" free.

### Relevant SKUs (Places API New, global price list, last updated 2026-07-31)

| SKU | Code | Free cap/mo | $ / 1,000 (first paid tier) |
|-----|------|-------------|------------------------------|
| Text Search Essentials (IDs Only) | 635D-A9DD-C520 | **Unlimited** | — |
| Place Details Essentials (IDs Only) | 5C36-E272-E88F | **Unlimited** | — |
| **Autocomplete Session Usage** | EEA3-417B-DBA1 | **Unlimited** | — |
| Autocomplete Requests | 4EF4-B17C-B31A | 10,000 | $2.83 |
| Place Details Essentials | 6E05-E1C3-8D85 | 10,000 | $5.00 |
| Place Details Pro | 4ED6-464A-2AFC | 5,000 | $17.00 |
| Text Search Pro | 4FDA-34B1-A910 | 5,000 | $32.00 |
| **Place Details Enterprise** | 2D9A-3DE0-3766 | **1,000** | **$20.00** |
| Place Details Enterprise + Atmosphere | EB23-5ECC-F753 | 1,000 | $25.00 |
| Place Details Photos | DCD1-FE97-8C71 | 1,000 | $7.00 |
| Places UI Kit Query | 0678-4F72-DA7C | 10,000 | $1.00 |
| Places UI Kit Pro | 42AB-1FB3-B56A | 5,000 | $5.00 |
| Places UI Kit — Autocomplete Per Session | 924B-2797-26F1 | 10,000 | $10.00 |

Source: [Core services pricing list](https://developers.google.com/maps/billing-and-pricing/pricing)

### Session-based autocomplete billing — yes, still applies, and it's free

> *"An Autocomplete (New) session includes one or more Autocomplete (New) requests, and a Place Details (New) request... If a session is abandoned, meaning no Place Details (New) request or Address Validation request is made, Autocomplete (New) requests are charged as if no session token was provided."*

A completed session (user types, then picks a suggestion → we call Place Details) bills every keystroke request under **Autocomplete Session Usage = unlimited free**. Only abandoned sessions fall back to the $2.83 per-request SKU (with 10,000/month free). Pass a UUID session token on every autocomplete request and reuse it for the follow-up Place Details call; then start a new token.

### Concrete cost for Tastebook

**(a) One-time enrichment of 400 restaurants**

| Step | Calls | SKU | Cost |
|------|-------|-----|------|
| Resolve `name + city` → place_id via Text Search, `fieldMask=places.id` | 400 | Text Search Essentials (IDs Only) — unlimited free | **$0.00** |
| Fetch full details (name, address, city, coords, website, phone, hours, price, rating) | 400 | Place Details Enterprise — 400 of 1,000 free | **$0.00** |
| Photos (one per restaurant) | 400 | Place Details Photos — 400 of 1,000 free | **$0.00** |
| **Total** | | | **$0.00** |

Worst case if every free cap were already exhausted: 400 × $20/1,000 = **$8.00**. Still trivial.

**(b) Ongoing ~10 new restaurants/month**

| Step | Calls | Cost |
|------|-------|------|
| Autocomplete, completed sessions (~10) | ~80–120 requests | **$0.00** (Autocomplete Session Usage) |
| Autocomplete, abandoned sessions | <200 requests, cap 10,000 | **$0.00** |
| Place Details Enterprise | 10, cap 1,000 | **$0.00** |
| **Total** | | **$0.00 / month** |

**Verdict on cost: genuinely free at our scale.** Two caveats:

1. A Google Cloud **billing account with a credit card is mandatory** even to consume the free tier. Mitigate with API key restrictions (HTTP referrer + API allowlist), per-day quota caps in the Cloud console, and a budget alert — a leaked key is the only realistic way to get a bill.
2. **The write path is free. The read path is not** — see below.

### (c) The trap that kills it: the ToS-compliant design costs $8 per page view

Because we may not store the data (Section 3), a compliant public page has to re-fetch from Google on every render:

| Scenario | Billable events | Cost |
|----------|-----------------|------|
| One view of the 400-restaurant grid | 400 Place Details Enterprise | free cap = **2.5 page views/month**, then **$8.00 per view** |
| …with one photo per card | +400 Place Details Photos | +**$2.80 per view** |
| 1,000 monthly visitors browsing the grid | ~400,000 events | **≈ $8,000 / month** |

Caching would fix this instantly. Caching is exactly what the contract forbids. **This is the decisive economic finding: Google Places is cheap to write and impossible to read at Tastebook's shape.**

The only affordable compliant surface is a **single Places UI Kit element on the restaurant detail page** (1 billable event per view, 5,000–10,000 free/month, then $1–$5 per 1,000). Never on the grid.

---

## 3. Terms of Service — the decisive question

### The prohibition (Google Maps Platform Terms of Service, §3.2.3)

> **(a) No Scraping.** Customer will not export, extract, or otherwise scrape Google Maps Content for use outside the Services. For example, Customer will not: (i) pre-fetch, index, store, reshare, or rehost Google Maps Content outside the services; (ii) bulk download Google Maps tiles, Street View images, geocodes, directions, distance matrix results, roads information, **places information**, elevation values, and time zone details; **or (iii) copy and save business names, addresses, or user reviews**; or (iv) use Google Maps Content with text-to-speech services.
>
> **(b) No Caching.** Customer will not cache Google Maps Content except as expressly permitted under the Maps Service Specific Terms.

— [cloud.google.com/maps-platform/terms](https://cloud.google.com/maps-platform/terms)

Clause (iii) is a near-verbatim description of what the user proposed. In plain terms: **copying a restaurant's name and address out of Google Maps into our own database is the specific example Google gives of a prohibited act.**

### The complete list of exceptions

There are exactly two, and no others.

**Exception 1 — Place IDs, permanent** (Service Specific Terms §A.3, identical in the EEA version):

> **Google ID Caching.** Customer may cache the Google ID values from the Services that return such field and allow caching, in accordance with its Documentation. For example, Customer may cache (a) **place_id from Places API**, Directions API, Geolocation API and Routes API...

And the Places API policy page states it plainly:

> Note that the place ID, used to uniquely identify a place, is **exempt from the caching restrictions. You can therefore store place ID values indefinitely.**

— [Policies and attributions for Places API](https://developers.google.com/maps/documentation/places/web-service/policies)

**Exception 2 — Latitude/longitude, 30 days** (Service Specific Terms §14.3 non-EEA / §15.4 EEA):

> **Caching.** Customer may temporarily cache **latitude and longitude values** from the Places API for up to **30 consecutive calendar days**, after which Customer must delete the cached latitude and longitude values.

— [Maps Service Specific Terms](https://cloud.google.com/maps-platform/terms/maps-service-terms) / [EEA Service Specific Terms](https://cloud.google.com/terms/maps-platform/eea/maps-service-terms)

That is the entire caching allowance for Places. **Name, formatted address, city, postcode, website, phone, opening hours, price level, rating, review count, reviews, types, photos — none of these have any caching permission at all.** Not 30 days. Zero.

### Photos: no, they may not be re-hosted

Two independent prohibitions:

- §3.2.3(a)(i) forbids "rehost[ing] Google Maps Content outside the services" — downloading a Google photo into Supabase Storage is precisely that.
- The Place Photos docs add: *"**Caution: You cannot cache a photo name.** Also, the name can expire. Ensure you always get the name from a response to a request to Place Details (New), Nearby Search (New), or Text Search (New). For more info, see the caching restrictions in Section 3.2.3(b)(No Caching)."* — [Place Photos (New)](https://developers.google.com/maps/documentation/places/web-service/place-photos)

So we may not store the image, and we may not even store the pointer to the image. Every render is a fresh Place Details call plus a fresh Photo call. Google explicitly *"recommends loading photos on demand"* and returns HTTP 429 if you request many at once.

### Displaying the Google rating: allowed, with attribution

Yes — outside a Google Map is fine (non-EEA §14.1: *"Customer may use Google Maps Content from the Places API in Customer Applications without a corresponding Google Map"*). Requirements:

- Google Maps attribution. **"Powered by Google" is the legacy wording.** Current guidance: the Google Maps logo, or the text **"Google Maps"** where space is limited. Google's own note: *"The following updated attribution requirements now use 'Google Maps' instead of only 'Google'... For new implementations, use 'Google Maps'."*
- Attribution must be clearly visible, never obscured, and visually differentiated from our own content — Google's docs literally illustrate this with *"two approaches to differentiating Google Maps Content (the place rating) from other content."* Our curator's 4.5 stars and Google's 4.2 stars must be unmistakably distinguishable.
- If reviews are shown: author attribution (avatar, name, profile link), a link to the source review on Google Maps via `googleMapsUri`, a notice describing how reviews are ordered/filtered, and a notice about Google's review-verification policy.
- Places API results shown *on a map* must be shown on a **Google** map (non-EEA §14.2 bans use with a non-Google map).

### The "the user typed it anyway" argument does NOT work for restaurants

There is a real exception for end-user-typed addresses, and it explicitly excludes our use case:

> When an end user uses Autocomplete functionality within your Customer Application to type ahead a **street address**... the end user's selected address is then not subject to the Google Maps Content restrictions... This exception applies only to the street address selected by the end user and solely for that end user's specific transaction; it does not apply to the list of suggested addresses... **This exception does not apply to any POI or address lookup functionality offered by other Google Maps Platform Services.**

A restaurant is a POI. The exception does not apply. — [Places API policies](https://developers.google.com/maps/documentation/places/web-service/policies)

### EEA: a second, harder wall (this applies to us — German billing address)

Effective **8 July 2025**, projects created after that date under an EEA billing account fall under the **EEA Terms of Service**. A brand-new Google Cloud project with a German billing address — which is what Tastebook would create — is squarely in scope.

**EEA Service Specific Terms §15.1 — No Use With any Map:**
> Other than latitude, longitude, and place_id, Customer **must not use Google Maps Content from the Places API With any Map** — including a Google map, or next to, or visually associated with, or linked to any map.

**EEA Service Specific Terms §15.2 — Permitted Use:**
> Other than latitude, longitude, and place_id, Customer may only use the Google Maps Content from the Places API as permitted by the **Places API EEA Permitted Uses**.

The [Permitted Uses document](https://cloud.google.com/terms/maps-platform/eea-places-api-permitted-uses) (last modified 4 June 2025) is a closed list of nine:

1. facilitate address lookup and autocompletion functionalities;
2. display information about **Customer's** physical stores, offices, or official service points;
3. visualize/manage Places content for a sales team's customers or opportunities;
4. associate tasks, notes, or reminders with named places in a productivity/chat/personal-organization/note-taking product;
5. nearby points of interest as context for a real-estate listing;
6. information about a Place related to a financial transaction;
7. Places as points of interest or objectives within a game;
8. allow users to tag or share a specific Place in their posts, event creations, or shared experiences within a social platform;
9. location context for personal smart-home routines or IoT actions.

A public, browsable, curated restaurant guide is not on that list. #4 and #8 are the nearest neighbours and both are a stretch — #4 covers a notes app, not a published guide; #8 covers tagging a place in a post, not building a searchable place database with editorial ratings. Even if one were argued to fit, **the storage prohibition in §3.2.3 still applies independently.**

The one carve-out: *"the restrictions above — No Use With any Map and Permitted Use — do not apply to the Places UI Kit."*

### What happens if we ignore this

ToS §5.1: Google notifies, gives **24 hours** to correct, then *"may Suspend all or part of Customer's use of the Services until the violation is corrected."* Realistic consequence is not a lawsuit — it's the restaurant search silently breaking in production, plus a compliance problem for a publicly-published German site.

---

## 4. Practical verdict: what we may and may not persist

### Storable permanently in Supabase

| Field | Notes |
|-------|-------|
| **`google_place_id`** | The only documented permanent exception. Store it. It is a durable join key and lets us build a deep link ourselves. |

### Storable for a maximum of 30 days

| Field | Notes |
|-------|-------|
| `latitude`, `longitude` | §14.3 / EEA §15.4. Must be deleted or refreshed after 30 days. In the EEA these are also the *only* Places fields usable with a map. Not workable for a permanent `lat`/`lng` column sourced from Google. |

### NOT storable — at all

`displayName` (name) · `formattedAddress` · `addressComponents` / city / postcode / street · `shortFormattedAddress` · `websiteUri` · `internationalPhoneNumber` / `nationalPhoneNumber` · `regularOpeningHours` / `currentOpeningHours` · `priceLevel` / `priceRange` · `rating` · `userRatingCount` · `reviews` · `editorialSummary` · `types` / `primaryType` · `businessStatus` · `googleMapsUri` · photo bytes · photo names/references

### Is there a legitimate design?

Yes — a three-layer split. It is legitimate, and it is also *not what the user asked for*.

**Layer 1 — our data, permanent.** Everything the curator types or confirms: name, address, city, website, ratings, notes, cuisine. This is Tastebook's own editorial content. The catch: it must be *typed or confirmed by a human*, not machine-copied out of a Places response. Pre-filling a form from a Places response and having the curator click "Save" does not launder Google's content into ours — §3.2.3(a)(iii) prohibits the copy itself, and the POI carve-out explicitly does not apply.

**Layer 2 — `google_place_id`, permanent.** Store it on save. From it we can build `https://www.google.com/maps/place/?q=place_id:ChIJ…` ourselves — the EEA guidance explicitly confirms *"linking using only the latitude, longitude, or Place ID to a map"* remains permitted.

**Layer 3 — live, never stored.** Any Google-sourced display content (live rating, current opening hours, photos) rendered at view time via a **Places UI Kit** element — the one integration exempt from the EEA No-Map and Permitted-Use restrictions, GA on web since June/July 2025. Affordable on the detail page (1 event/view, 5k–10k free/month), ruinous on the 400-card grid.

**So the honest answer to the user's question:** Google gets you a nice search box and a reliable deep link. It does not get you a filled-in form. "Restaurant suchen und alle Infos von Google Maps übernehmen" is precisely the operation the contract prohibits.

Also worth stating plainly: the **existing `google_maps_url` field is fine and stays fine.** A URL the curator copies out of the browser is not Google Maps Platform Content — it is a hyperlink. Nothing in this document affects it.

---

## 5. Alternatives — and the recommendation

### Recommendation: OpenStreetMap

The OSM Foundation's endorsed **Geocoding Guideline** answers the storage question directly and in our favour:

> Individual Geocoding Results are **insubstantial database extracts**... if (1) no modifications (or only trivial transformations) have been made to the OSM database used by a Geocoder; and (2) the Geocoding Results are not used to create a new database that contains the whole or a substantial part of the original OSM database, then **the share-alike obligations of the ODbL are not triggered**... **Geocoding Results may be stored (either permanently or temporarily) together with the external data used for querying.**

Its worked example is almost exactly our import: *"A retail store operator uses the Geocoder to populate lat/long locations for certain locations in their database of store locations... The Geocoded Results added to the store location database are **not subject to the share-alike requirements**."*

Obligation: attribution to OpenStreetMap. That's it.
— [OSMF Geocoding Guideline](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Geocoding_-_Guideline) (endorsed 2017-08-24)

**Measured coverage for Hamburg** (live Overpass query run 2026-08-07, `amenity` in restaurant/cafe/bar/pub/fast_food/biergarten/ice_cream, admin_level 4):

| | Coverage |
|---|---|
| Total POIs | **5,325** |
| `name` | 99.2% |
| `opening_hours` | 73.2% |
| `addr:street` | 61.0% |
| `cuisine` | 53.9% |
| `addr:city` | 52.4% |
| `website` / `contact:website` | 49.3% |
| `phone` / `contact:phone` | 43.1% |

Spot-check against 15 well-known Hamburg restaurants (Bullerei, Cornelia Poletto, Landhaus Scherrer, Haerlin, Zeik, Jellyfish, Piment, 100/200, VLET, clouds, Salt & Silver, Nil, Cox, Das Dorf, Le Canard nouveau): **all 15 are present in OSM.** A naive normalize-and-fuzzy matcher found 10/15 automatically; the other 5 differ only in name form (`Restaurant VLET` vs `Vlet`, `clouds – Heaven's Bar & Kitchen` vs `Clouds Heavens Restaurant`, `100/200` vs `100/200 Kitchen`, `Restaurant Nil` vs `Nil`, `Salt & Silver Levante`/`Lateinamerika` vs `Salt & Silver`). A human-review step on ambiguous matches gets this to effectively 100%.

### Comparison table

| Source | Cost at our scale | Permanent storage? | Autocomplete? | Verdict |
|--------|-------------------|--------------------|---------------|---------|
| **Google Places API (New)** | $0 for writes; ~$8/page view for compliant reads | **place_id only** (+ lat/lng 30 d) | Yes, free with session tokens | Blocked by ToS + EEA Permitted Uses |
| **Google Places UI Kit** | 5k–10k free renders/mo, then $1–$5 / 1,000 | No — rendered widget, data never ours | Yes | The only compliant Google surface. Detail page only. |
| **OSM Overpass API** | **€0** | **Yes** (ODbL insubstantial extract) | n/a — bulk query | **Best for the 400-row import.** ≤10k req/day, ≤1 GB/day guideline; one query covers all Hamburg |
| **OSM Nominatim (public)** | **€0** | **Yes** | **Explicitly forbidden** | Fine for a single lookup on form submit (max 1 req/s, real User-Agent). *"Auto-complete search... you must not implement such a service."* |
| **Photon (komoot)** | **€0** | **Yes** (ODbL) | **Yes — purpose-built** | **Best for the ongoing type-ahead.** "Be fair, extensive usage will be throttled"; no SLA; self-hostable |
| **Geoapify** | 3,000 credits/day free | Yes, attribution required on free plan | Yes | Hosted OSM fallback if Photon's availability is a concern |
| **Mapbox Search Box** | 500 sessions/mo free (tight) | Only via **Permanent Geocoding**: $5 / 1,000, **no free tier**, sales contact required | Yes | Storage is literally the paid upsell. Not free for us. |
| **Foursquare Places API** | 500 free Pro calls/mo (from 1 Jun 2026); Premium fields (photos, hours, ratings) $18.75 / 1,000, **no free tier** | Not verified | Yes | V3 deprecated 15 May 2026. Ratings/hours are the expensive tier. Weak fit. |
| **Foursquare OS Places (dataset)** | **€0** | **Yes — Apache 2.0** | n/a — 10.6 GB parquet download | Excellent *second* matching source for the ~39% of rows OSM lacks an address for |
| **Overture Maps** | **€0** | Yes | n/a — download | Blends OSM + Foursquare OS + Microsoft. Same role as above. |

### Recommended stack

| Need | Tool | Cost |
|------|------|------|
| Bulk enrichment of 400 rows | **Overpass API**, one Hamburg-wide query | €0 |
| Gap-fill for rows OSM misses | **Foursquare OS Places** parquet (Apache 2.0) | €0 |
| Ongoing type-ahead in the restaurant form | **Photon** (`photon.komoot.io/api/?q=…&lang=de&lat=53.55&lon=9.99`) | €0 |
| Single confirm-lookup on submit (optional) | **Nominatim** with `extratags=1&addressdetails=1` (website, phone, opening_hours, cuisine) | €0 |
| Google Maps deep link | Curator-pasted URL (unchanged) or `place_id` | €0 |
| Attribution | "© OpenStreetMap contributors" → openstreetmap.org/copyright, footer + near auto-filled data | — |

No billing account. No credit card. No quota cliff. No 30-day deletion job. No compliance question on a public German site.

---

## 6. Bulk import: resolving 400 restaurants

### Option A — Google (works technically, defeats the purpose)

- 400 × Text Search with `X-Goog-FieldMask: places.id` → **Text Search Essentials (IDs Only)**, unlimited free → $0
- 400 × Place Details Enterprise → 400 of 1,000 free → $0
- Rate limits are **per API method, per project**, and adjustable in the Cloud console (Google Maps Platform → Quotas). 400 sequential requests at ~5 req/s finishes in ~80 seconds and is nowhere near any default.
- **But:** the only artefact we may keep is 400 place_ids. Every address, website, and opening-hours string we used to fill the PowerPoint's gaps would have to be deleted. Technically free, contractually useless.

### Option B — OSM Overpass (recommended)

```
[out:json][timeout:90];
area["name"="Hamburg"]["admin_level"="4"]->.a;
nwr["amenity"~"^(restaurant|cafe|bar|pub|fast_food|biergarten|ice_cream)$"](area.a);
out tags center;
```

**One request.** Returns 5,325 POIs with name, address tags, website, phone, opening_hours, cuisine, wheelchair, outdoor_seating, and a centre coordinate. Verified working today; well inside the Overpass guideline of "about 10,000 requests per day and download volume below about 1 GB per day."

Matching approach for the pipeline:
1. Normalize both sides: lowercase, NFKD-fold umlauts (`ä`→`a`), strip punctuation, drop leading `Restaurant`/`Café`/`Bar`.
2. Exact match on the normalized name → auto-accept.
3. Token-overlap / `difflib` ratio ≥ 0.82, plus a postcode or street hint when the PowerPoint has one → auto-accept.
4. Everything else → **human-review column in the import spreadsheet with the top 3 OSM candidates**, since the colleague is already filling that sheet.

This is a new stage in the existing Phase 4 pipeline: `1-extract-pptx` → **`2-enrich-osm`** → `3-build-template` → [colleague reviews] → `4-validate` → `5-load`. It costs one HTTP request and a local join.

---

## 7. Roadmap implications

1. **Do not add Google Places to the roadmap as a data source.** It cannot legally fill our database, and the compliant read design is economically impossible for the 400-card grid.
2. **Add an OSM enrichment stage to Phase 4 (Data Import Pipeline).** One Overpass query + local fuzzy matching + a human-review column in the spreadsheet the colleague is already filling. This is the highest-value, lowest-cost item in this whole research.
3. **This strengthens the existing Phase 1 schema recommendation.** SUMMARY.md already flags `city`, `lat`, `lng` as "the single highest-leverage decision." OSM supplies all three for free, permanently, at import time — so add them in the squashed migration. Also consider `osm_type` + `osm_id` (durable join key for future re-enrichment) and optionally `google_place_id` for the deep link.
4. **Autocomplete in the restaurant form is a small, cheap feature** — Photon, ~50 lines, no API key, no billing. Sits naturally with the Phase 2 form work or as a Phase 5 polish item. Not a phase of its own.
5. **Attribution is a design requirement, not a footnote.** "© OpenStreetMap contributors" belongs in the footer and near any auto-filled field. Fold it into the Phase 5 design pass.
6. **Answer to give the user, in one sentence:** *Ja, technisch geht es und es wäre sogar kostenlos — aber Googles Nutzungsbedingungen verbieten ausdrücklich, Namen, Adressen und Öffnungszeiten dauerhaft in einer eigenen Datenbank zu speichern; erlaubt ist nur die `place_id`. OpenStreetMap liefert dieselben Daten, darf dauerhaft gespeichert werden, kostet nichts und deckt Hamburg gut ab.*

---

## Confidence Assessment

| Claim | Confidence | Basis |
|-------|-----------|-------|
| Free monthly caps: Essentials 10k / Pro 5k / Enterprise 1k | **HIGH** | Fetched verbatim from Google's pricing FAQ and price list (page dated 2026-07-31) |
| $200 credit replaced 1 March 2025 | **HIGH** | Quoted from Google's own FAQ and usage-and-billing docs |
| Per-SKU prices and codes | **HIGH** | Fetched from the live global price list |
| Autocomplete session billing is free | **HIGH** | "Autocomplete Session Usage" SKU shows Unlimited free; confirmed in prose in usage-and-billing |
| $0.00 for 400 one-time + 10/month | **HIGH** | Arithmetic on verified caps and SKU-tier field mapping |
| Only `place_id` is permanently storable | **HIGH** | Quoted from ToS §3.2.3, SST §A.3, and the Places policies page |
| lat/lng cacheable 30 days | **HIGH** | Quoted from SST §14.3 (non-EEA) and §15.4 (EEA) |
| Photos may not be re-hosted | **HIGH** | ToS §3.2.3(a)(i) + explicit "You cannot cache a photo name" caution in the Place Photos docs |
| POI carve-out does not apply to restaurants | **HIGH** | Quoted verbatim from the Places policies page |
| EEA Permitted Uses list and No-Map restriction | **HIGH** | Quoted from the EEA SST and the Permitted Uses document (modified 2025-06-04) |
| **Whether Tastebook fits EEA Permitted Use #4 or #8** | **MEDIUM** | This is a legal judgement, not a documented fact. My read is that it does not, but a lawyer could argue #8 for the multi-user social version. |
| Which UI Kit element maps to which UI Kit SKU | **MEDIUM** | SKU names and prices verified; the element→SKU mapping is inferred. Verify in the Cloud console before relying on the number. |
| ODbL/OSMF: geocoding results permanently storable | **HIGH** | Quoted from the OSMF-board-endorsed Geocoding Guideline, including a directly analogous worked example |
| Hamburg OSM coverage percentages | **HIGH** | Measured live via Overpass on 2026-08-07 over 5,325 POIs |
| Nominatim forbids autocomplete; Overpass 10k/day guideline | **HIGH** | Quoted from the OSMF and Overpass operations policies |
| Mapbox / Foursquare / Geoapify pricing | **MEDIUM** | Read from JS-rendered pricing pages via summarization; directionally reliable, verify exact numbers before committing |
| Foursquare OS Places is Apache 2.0 | **MEDIUM-HIGH** | Multiple corroborating sources incl. Foursquare's own docs listing; not read from a licence file directly |

**Overall: HIGH** on the two questions that decide the outcome (cost and storability). The single MEDIUM item that could move the needle — whether a lawyer would sign off on EEA Permitted Use #8 — does not change the verdict, because the §3.2.3 storage prohibition is independent of it.

---

## Sources

### Primary — Google (HIGH)
- [Google Maps Platform Terms of Service](https://cloud.google.com/maps-platform/terms) — §3.2.3(a) No Scraping, §3.2.3(b) No Caching, §5.1 Suspension
- [Maps Service Specific Terms](https://cloud.google.com/maps-platform/terms/maps-service-terms) — §A.3 Google ID Caching, §14 Places API, §15 Places UI Kit
- [EEA Service Specific Terms](https://cloud.google.com/terms/maps-platform/eea/maps-service-terms) — §15 Places API (No Use With any Map, Permitted Use, Caching)
- [Places API EEA Permitted Uses](https://cloud.google.com/terms/maps-platform/eea-places-api-permitted-uses) — the nine-item closed list, modified 2025-06-04
- [Places API adjustments for EEA customers](https://developers.google.com/maps/comms/eea/places) — effective 8 July 2025, UI Kit carve-out
- [Policies and attributions for Places API](https://developers.google.com/maps/documentation/places/web-service/policies) — place ID exemption, POI carve-out exclusion, attribution rules, review/photo requirements
- [Core services pricing list](https://developers.google.com/maps/billing-and-pricing/pricing) — all SKU codes, free caps, per-1,000 prices (page dated 2026-07-31)
- [Pricing changes FAQ](https://developers.google.com/maps/billing-and-pricing/faq) — the 1 March 2025 credit→cap change, Essentials/Pro/Enterprise thresholds
- [Places API usage and billing](https://developers.google.com/maps/documentation/places/web-service/usage-and-billing) — field-mask billing at highest applicable SKU, session semantics, quota model
- [Place data fields](https://developers.google.com/maps/documentation/places/web-service/data-fields) — field→SKU tier mapping (page dated 2026-08-06)
- [Place Photos (New)](https://developers.google.com/maps/documentation/places/web-service/place-photos) — photo-name caching prohibition, 429 behaviour
- [Places UI Kit overview (Maps JavaScript API)](https://developers.google.com/maps/documentation/javascript/places-ui-kit/overview)

### Primary — OpenStreetMap (HIGH)
- [OSMF Geocoding Guideline](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Geocoding_-_Guideline) — insubstantial-extract reasoning, permanent-storage permission, store-location worked example
- [Nominatim Usage Policy](https://operations.osmfoundation.org/policies/nominatim/) — 1 req/s, User-Agent, autocomplete prohibition, bulk-geocoding rules
- [Overpass API commons/quotas](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html) — ~10,000 requests/day, ~1 GB/day
- [Photon](https://photon.komoot.io/) — terms of use ("be fair"), API surface
- [Nominatim output formats](https://nominatim.org/release-docs/latest/api/Output/) — `extratags` (website, phone, opening_hours, cuisine)
- **Live measurement**, Overpass API, 2026-08-07 — 5,325 Hamburg food-and-drink POIs, tag-coverage percentages, 15-restaurant spot check

### Secondary (MEDIUM)
- [Mapbox Geocoding API — `permanent` parameter](https://docs.mapbox.com/api/search/geocoding/) — "Temporary results are not allowed to be cached, while Permanent results are allowed to be cached and stored indefinitely"
- [Mapbox pricing](https://www.mapbox.com/pricing) — Temporary Geocoding 100k/mo free; Permanent Geocoding no free tier, $5/1,000; Search Box 500 sessions/mo free
- [Foursquare pricing](https://foursquare.com/pricing/) and [upcoming changes](https://docs.foursquare.com/developer/reference/upcoming-changes) — 500 free Pro calls/mo from 1 Jun 2026, Premium $18.75/1,000, V3 deprecated 15 May 2026
- [Geoapify pricing](https://www.geoapify.com/pricing/) — 3,000 credits/day free
- [Foursquare OS Places on Hugging Face](https://huggingface.co/datasets/foursquare/fsq-os-places) — Apache 2.0, 100M+ POIs, parquet

---
*Research completed: 2026-08-07*
