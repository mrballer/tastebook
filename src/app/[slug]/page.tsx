import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { RestaurantCard } from "@/components/restaurant-card";
import { SearchAndFilter } from "@/components/search-and-filter";
import { BookOpen, UtensilsCrossed, Heart, Star } from "lucide-react";

interface Props {
  params: Promise<{ slug: string }>;
  searchParams: Promise<{ [key: string]: string | undefined }>;
}

export default async function TastebookPage({ params, searchParams }: Props) {
  const { slug } = await params;
  const sp = await searchParams;
  const supabase = await createClient();

  // Get profile and tastebook
  const { data: profile } = await supabase
    .from("profiles")
    .select("id, display_name, slug")
    // Die DB garantiert per CHECK, dass gespeicherte Slugs klein sind - die URL
    // nicht. Ohne toLowerCase() liefert /Anna eine 404.
    .eq("slug", slug.toLowerCase())
    .single();

  if (!profile) return notFound();

  const { data: tastebook } = await supabase
    .from("tastebooks")
    .select("id, title, description")
    .eq("owner_id", profile.id)
    .single();

  if (!tastebook) return notFound();

  // Build restaurant query
  let query = supabase
    .from("restaurants")
    .select(
      `*,
       restaurant_cuisines(cuisine_categories(name)),
       restaurant_styles(style_categories(name)),
       restaurant_tags(tags(name))`
    )
    .eq("tastebook_id", tastebook.id)
    .is("archived_at", null)
    .order("created_at", { ascending: false });

  // Apply search
  if (sp.q) {
    query = query.textSearch("fts", sp.q, { type: "websearch", config: "german" });
  }

  // Apply filters
  if (sp.rating) {
    const ratings = sp.rating.split(",").map(Number).filter(Boolean);
    if (ratings.length > 0) query = query.in("rating_overall", ratings);
  }
  if (sp.favorite === "true") query = query.eq("is_favorite", true);

  const { data: restaurants } = await query;

  // Client-side filter for cuisine/style (join table filtering not easily done via Supabase query)
  let filtered = restaurants || [];
  if (sp.cuisine) {
    filtered = filtered.filter((r) =>
      r.restaurant_cuisines?.some(
        (rc) => rc.cuisine_categories?.name === sp.cuisine
      )
    );
  }
  if (sp.style) {
    filtered = filtered.filter((r) =>
      r.restaurant_styles?.some(
        (rs) => rs.style_categories?.name === sp.style
      )
    );
  }

  // Get available cuisines and styles for filters
  const { data: cuisines } = await supabase
    .from("cuisine_categories")
    .select("id, name")
    .order("name");
  const { data: styles } = await supabase
    .from("style_categories")
    .select("id, name")
    .order("name");

  // KPIs based on filtered results
  const filteredCount = filtered.length;
  const filteredFavorites = filtered.filter((r) => r.is_favorite).length;
  // Unbewertete Restaurants fallen aus Zaehler UND Nenner. Keine Koaleszenz auf 0 - das
  // wuerde eine 0 erfinden und den Durchschnitt verfaelschen (RATE-05).
  const rated = filtered.filter(
    (r): r is typeof r & { rating_overall: number } => r.rating_overall !== null
  );
  const filteredAvg =
    rated.length > 0
      ? (rated.reduce((sum, r) => sum + r.rating_overall, 0) / rated.length)
          .toFixed(1)
          .replace(".", ",")
      : "–";

  return (
    <div className="space-y-6">
      {/* Header with KPIs */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
        <div>
          <h1 className="text-3xl font-bold tracking-tight">{tastebook.title}</h1>
          <p className="mt-1 text-muted-foreground">
            von {profile.display_name}
            {tastebook.description && ` — ${tastebook.description}`}
          </p>
        </div>
        <div className="flex gap-4 text-center">
          <div className="flex items-center gap-2 rounded-lg bg-card px-3 py-2 ring-1 ring-border/50">
            <UtensilsCrossed className="h-4 w-4 text-[var(--gold)]" />
            <div className="text-left">
              <p className="text-lg font-bold leading-none">{filteredCount}</p>
              <p className="text-[10px] text-muted-foreground">Restaurants</p>
            </div>
          </div>
          <div className="flex items-center gap-2 rounded-lg bg-card px-3 py-2 ring-1 ring-border/50">
            <Heart className="h-4 w-4 text-red-400" />
            <div className="text-left">
              <p className="text-lg font-bold leading-none">{filteredFavorites}</p>
              <p className="text-[10px] text-muted-foreground">Favoriten</p>
            </div>
          </div>
          <div className="flex items-center gap-2 rounded-lg bg-card px-3 py-2 ring-1 ring-border/50">
            <Star className="h-4 w-4 text-[var(--gold)]" />
            <div className="text-left">
              <p className="text-lg font-bold leading-none">{filteredAvg}</p>
              <p className="text-[10px] text-muted-foreground">ø Bewertung</p>
            </div>
          </div>
        </div>
      </div>

      <SearchAndFilter
        slug={slug}
        cuisines={cuisines || []}
        styles={styles || []}
        currentParams={sp}
        restaurants={restaurants || []}
      />

      {filtered.length > 0 ? (
        <div className="grid gap-5 sm:grid-cols-2 lg:grid-cols-3">
          {filtered.map((r) => (
            <RestaurantCard
              key={r.id}
              id={r.id}
              slug={slug}
              name={r.name}
              imageUrl={r.image_url}
              ratingOverall={r.rating_overall}
              ratingCuisine={r.rating_cuisine}
              ratingService={r.rating_service}
              ratingAmbiance={r.rating_ambiance}
              ratingPrice={r.rating_price}
              cuisines={r.restaurant_cuisines?.map(
                (rc) => rc.cuisine_categories?.name
              ).filter(Boolean) || []}
              styles={r.restaurant_styles?.map(
                (rs) => rs.style_categories?.name
              ).filter(Boolean) || []}
              isFavorite={r.is_favorite}
              isClosed={r.is_closed}
            />
          ))}
        </div>
      ) : (
        <div className="py-20 text-center">
          <BookOpen className="mx-auto h-12 w-12 text-muted-foreground/30" />
          <p className="mt-4 text-muted-foreground">
            Keine Restaurants gefunden.
          </p>
        </div>
      )}
    </div>
  );
}
