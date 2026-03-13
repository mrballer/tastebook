import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { RestaurantForm } from "@/components/restaurant-form";

export default async function NewRestaurantPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: tastebook } = await supabase
    .from("tastebooks")
    .select("id")
    .eq("owner_id", user.id)
    .single();

  if (!tastebook) redirect("/dashboard");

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
      <h1 className="text-2xl font-bold">Restaurant hinzufügen</h1>
      <RestaurantForm
        tastebookId={tastebook.id}
        cuisines={cuisines || []}
        styles={styles || []}
        tags={tags || []}
      />
    </div>
  );
}
