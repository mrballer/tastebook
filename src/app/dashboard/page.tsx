import { redirect } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Button, buttonVariants } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Plus, Edit, Archive, Eye } from "lucide-react";

export default async function DashboardPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: profile } = await supabase
    .from("profiles")
    .select("*")
    .eq("id", user.id)
    .single();

  if (!profile) redirect("/login");

  // Get or create tastebook
  let { data: tastebook } = await supabase
    .from("tastebooks")
    .select("*")
    .eq("owner_id", user.id)
    .single();

  if (!profile.is_approved) {
    return (
      <div className="space-y-4 text-center py-20">
        <h1 className="text-2xl font-bold">Warte auf Freigabe</h1>
        <p className="text-muted-foreground">
          Dein Account muss noch von einem Admin bestätigt werden, bevor du dein
          Tastebook erstellen kannst.
        </p>
      </div>
    );
  }

  // Get restaurants
  const { data: restaurants } = tastebook
    ? await supabase
        .from("restaurants")
        .select(
          "id, name, rating_overall, is_favorite, is_closed, archived_at, image_url"
        )
        .eq("tastebook_id", tastebook.id)
        .order("created_at", { ascending: false })
    : { data: [] };

  const activeRestaurants =
    restaurants?.filter((r) => !r.archived_at) || [];
  const archivedRestaurants =
    restaurants?.filter((r) => r.archived_at) || [];

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold">Dashboard</h1>
          <p className="text-muted-foreground">
            Willkommen, {profile.display_name}
          </p>
        </div>
        <div className="flex gap-2">
          {tastebook && (
            <Link href={`/${profile.slug}`} className={buttonVariants({ variant: "outline" })}>
                <Eye className="mr-1 h-4 w-4" />
                Tastebook ansehen
            </Link>
          )}
          <Link href="/dashboard/restaurant/new" className={buttonVariants({})}>
              <Plus className="mr-1 h-4 w-4" />
              Restaurant hinzufügen
          </Link>
        </div>
      </div>

      {!tastebook && (
        <Card>
          <CardContent className="p-6 text-center space-y-3">
            <p>Du hast noch kein Tastebook. Erstelle jetzt dein erstes!</p>
            <CreateTastebookButton userId={user.id} displayName={profile.display_name} />
          </CardContent>
        </Card>
      )}

      {activeRestaurants.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle>Meine Restaurants ({activeRestaurants.length})</CardTitle>
          </CardHeader>
          <CardContent className="space-y-2">
            {activeRestaurants.map((r) => (
              <div
                key={r.id}
                className="flex items-center justify-between rounded-lg border p-3"
              >
                <div className="flex items-center gap-3">
                  <span className="font-medium">{r.name}</span>
                  <span className="text-sm">{"⭐".repeat(r.rating_overall)}</span>
                  {r.is_favorite && (
                    <Badge variant="secondary" className="text-xs">
                      ❤️
                    </Badge>
                  )}
                  {r.is_closed && (
                    <Badge variant="destructive" className="text-xs">
                      Geschlossen
                    </Badge>
                  )}
                </div>
                <Link href={`/dashboard/restaurant/${r.id}/edit`} className={buttonVariants({ variant: "ghost", size: "sm" })}>
                    <Edit className="h-4 w-4" />
                </Link>
              </div>
            ))}
          </CardContent>
        </Card>
      )}

      {archivedRestaurants.length > 0 && (
        <Card>
          <CardHeader>
            <CardTitle className="text-muted-foreground">
              Archiviert ({archivedRestaurants.length})
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-2">
            {archivedRestaurants.map((r) => (
              <div
                key={r.id}
                className="flex items-center justify-between rounded-lg border p-3 opacity-60"
              >
                <span>{r.name}</span>
                <Link href={`/dashboard/restaurant/${r.id}/edit`} className={buttonVariants({ variant: "ghost", size: "sm" })}>
                    <Edit className="h-4 w-4" />
                </Link>
              </div>
            ))}
          </CardContent>
        </Card>
      )}
    </div>
  );
}

function CreateTastebookButton({
  userId,
  displayName,
}: {
  userId: string;
  displayName: string;
}) {
  async function create() {
    "use server";
    const supabase = await createClient();
    await supabase.from("tastebooks").insert({
      owner_id: userId,
      title: `${displayName}'s Tastebook`,
    });
    redirect("/dashboard");
  }

  return (
    <form action={create}>
      <Button type="submit">Tastebook erstellen</Button>
    </form>
  );
}
