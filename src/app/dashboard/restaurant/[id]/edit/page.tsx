import { redirect, notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { RestaurantForm } from "@/components/restaurant-form";

interface Props {
  params: Promise<{ id: string }>;
}

export default async function EditRestaurantPage({ params }: Props) {
  const { id } = await params;
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: restaurant } = await supabase
    .from("restaurants")
    .select(
      `*,
       tastebooks!inner(id, owner_id),
       restaurant_cuisines(cuisine_id),
       restaurant_styles(style_id),
       restaurant_tags(tag_id)`
    )
    .eq("id", id)
    .single();

  if (!restaurant) return notFound();

  // Check ownership or admin
  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .single();

  if (
    restaurant.tastebooks.owner_id !== user.id &&
    profile?.role !== "admin"
  ) {
    redirect("/dashboard");
  }

  const { data: cuisines } = await supabase
    .from("cuisine_categories")
    .select("id, name")
    .order("name");
  const { data: styles } = await supabase
    .from("style_categories")
    .select("id, name")
    .order("name");
  const { data: tags } = await supabase
    .from("tags")
    .select("id, name")
    .order("name");

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-bold">Restaurant bearbeiten</h1>
      <RestaurantForm
        tastebookId={restaurant.tastebooks.id}
        cuisines={cuisines || []}
        styles={styles || []}
        tags={tags || []}
        restaurant={{
          id: restaurant.id,
          name: restaurant.name,
          image_url: restaurant.image_url,
          address: restaurant.address,
          google_maps_url: restaurant.google_maps_url,
          website: restaurant.website,
          notes: restaurant.notes,
          visit_count: restaurant.visit_count,
          last_visited_at: restaurant.last_visited_at,
          is_favorite: restaurant.is_favorite,
          is_closed: restaurant.is_closed,
          rating_overall: restaurant.rating_overall,
          rating_cuisine: restaurant.rating_cuisine,
          rating_service: restaurant.rating_service,
          rating_ambiance: restaurant.rating_ambiance,
          rating_price: restaurant.rating_price,
          archived_at: restaurant.archived_at,
          cuisine_ids: restaurant.restaurant_cuisines?.map(
            (rc: any) => rc.cuisine_id
          ) || [],
          style_ids: restaurant.restaurant_styles?.map(
            (rs: any) => rs.style_id
          ) || [],
          tag_ids: restaurant.restaurant_tags?.map(
            (rt: any) => rt.tag_id
          ) || [],
        }}
      />
    </div>
  );
}
