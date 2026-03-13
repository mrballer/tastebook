import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { RestaurantCard } from "@/components/restaurant-card";
import { SearchAndFilter } from "@/components/search-and-filter";
import { BookOpen } from "lucide-react";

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
    .eq("slug", slug)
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
  if (sp.rating) query = query.gte("rating_overall", Number(sp.rating));
  if (sp.cuisine_rating) query = query.gte("rating_cuisine", Number(sp.cuisine_rating));
  if (sp.service_rating) query = query.gte("rating_service", Number(sp.service_rating));
  if (sp.ambiance_rating) query = query.gte("rating_ambiance", Number(sp.ambiance_rating));
  if (sp.price_rating) query = query.gte("rating_price", Number(sp.price_rating));
  if (sp.favorite === "true") query = query.eq("is_favorite", true);
  if (sp.closed === "true") query = query.eq("is_closed", true);
  if (sp.show_archived === "true") {
    // Remove the archived_at filter - re-query without it
  }

  const { data: restaurants } = await query;

  // Get available cuisines and styles for filters
  const { data: cuisines } = await supabase
    .from("cuisine_categories")
    .select("id, name")
    .order("name");
  const { data: styles } = await supabase
    .from("style_categories")
    .select("id, name")
    .order("name");

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-bold">{tastebook.title}</h1>
        <p className="text-muted-foreground">
          {profile.display_name}
          {tastebook.description && ` — ${tastebook.description}`}
        </p>
      </div>

      <SearchAndFilter
        slug={slug}
        cuisines={cuisines || []}
        styles={styles || []}
        currentParams={sp}
      />

      {restaurants && restaurants.length > 0 ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {restaurants.map((r: any) => (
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
                (rc: any) => rc.cuisine_categories?.name
              ).filter(Boolean) || []}
              styles={r.restaurant_styles?.map(
                (rs: any) => rs.style_categories?.name
              ).filter(Boolean) || []}
              isFavorite={r.is_favorite}
              isClosed={r.is_closed}
            />
          ))}
        </div>
      ) : (
        <div className="py-20 text-center">
          <BookOpen className="mx-auto h-12 w-12 text-muted-foreground/50" />
          <p className="mt-4 text-muted-foreground">
            Noch keine Restaurants vorhanden.
          </p>
        </div>
      )}
    </div>
  );
}
