import { redirect } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Button } from "@/components/ui/button";
import { buttonVariants } from "@/components/ui/button-variants";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { OverallRating } from "@/components/rating-display";
import { DashboardSearch } from "@/components/dashboard-search";
import {
  Plus,
  Edit,
  Eye,
  Heart,
  UtensilsCrossed,
  Star,
  Archive,
} from "lucide-react";

interface Props {
  searchParams: Promise<{ [key: string]: string | undefined }>;
}

export default async function DashboardPage({ searchParams }: Props) {
  const sp = await searchParams;
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/login");
  }

  // Explizite Spaltenliste statt select("*"): seit Abschnitt 8 der Migration
  // hat `authenticated` kein Tabellen-SELECT mehr auf profiles, sondern nur
  // Spalten-GRANTs ohne `email`. SELECT * wuerde mit 42501 scheitern.
  const { data: profile } = await supabase
    .from("profiles")
    .select("id, display_name, slug, is_approved")
    .eq("id", user.id)
    .single();

  if (!profile) {
    redirect("/login");
  }

  // Get or create tastebook
  const { data: tastebook } = await supabase
    .from("tastebooks")
    .select("*")
    .eq("owner_id", user.id)
    .single();

  if (!profile.is_approved) {
    return (
      <div className="space-y-4 py-20 text-center">
        <h1 className="text-2xl font-bold">Warte auf Freigabe</h1>
        <p className="text-muted-foreground">
          Dein Account muss noch von einem Admin bestätigt werden, bevor du dein
          Tastebook erstellen kannst.
        </p>
      </div>
    );
  }

  // Get restaurants with more detail
  const { data: restaurants } = tastebook
    ? await supabase
        .from("restaurants")
        .select(
          `id, name, rating_overall, rating_cuisine, rating_service, rating_ambiance, rating_price,
           is_favorite, is_closed, archived_at, image_url, last_visited_at, visit_count,
           restaurant_cuisines(cuisine_categories(name))`
        )
        .eq("tastebook_id", tastebook.id)
        .order("created_at", { ascending: false })
    : { data: [] };

  let activeRestaurants =
    restaurants?.filter((r) => !r.archived_at) || [];
  const archivedRestaurants =
    restaurants?.filter((r) => r.archived_at) || [];

  // Apply search filter
  const searchQuery = sp.q?.toLowerCase() || "";
  if (searchQuery) {
    activeRestaurants = activeRestaurants.filter((r) =>
      r.name.toLowerCase().includes(searchQuery)
    );
  }

  // Quick stats (from all active, not filtered)
  const allActive = restaurants?.filter((r) => !r.archived_at) || [];
  const totalRestaurants = allActive.length;
  // Unbewertete Restaurants fallen aus Zaehler UND Nenner. Keine Koaleszenz auf 0 - das
  // wuerde eine 0 erfinden und den Durchschnitt verfaelschen (RATE-05).
  const rated = allActive.filter(
    (r): r is typeof r & { rating_overall: number } => r.rating_overall !== null
  );
  const avgRating =
    rated.length > 0
      ? (rated.reduce((sum, r) => sum + r.rating_overall, 0) / rated.length)
          .toFixed(1)
          .replace(".", ",")
      : "–";
  const favoriteCount = allActive.filter(
    (r) => r.is_favorite
  ).length;

  return (
    <div className="space-y-8">
      {/* Header */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-2xl font-bold tracking-tight">
            Meine Restaurants
          </h1>
          <p className="text-muted-foreground">
            Willkommen, {profile.display_name}
          </p>
        </div>
        <div className="flex gap-2">
          {tastebook && (
            <Link
              href={`/${profile.slug}`}
              className={buttonVariants({ variant: "outline" })}
            >
              <Eye className="mr-1.5 h-4 w-4" />
              Tastebook ansehen
            </Link>
          )}
          <Link href="/dashboard/restaurant/new" className={buttonVariants({})}>
            <Plus className="mr-1.5 h-4 w-4" />
            Hinzufügen
          </Link>
        </div>
      </div>

      {/* Quick Stats */}
      {tastebook && totalRestaurants > 0 && (
        <div className="grid grid-cols-3 gap-4">
          <Card>
            <CardContent className="flex items-center gap-3 p-4">
              <div className="rounded-lg bg-primary/10 p-2">
                <UtensilsCrossed className="h-4 w-4 text-primary" />
              </div>
              <div>
                <p className="text-2xl font-bold">{totalRestaurants}</p>
                <p className="text-xs text-muted-foreground">Restaurants</p>
              </div>
            </CardContent>
          </Card>
          <Card>
            <CardContent className="flex items-center gap-3 p-4">
              <div className="rounded-lg bg-[var(--gold)]/10 p-2">
                <Star className="h-4 w-4 text-[var(--gold)]" />
              </div>
              <div>
                <p className="text-2xl font-bold">{avgRating}</p>
                <p className="text-xs text-muted-foreground">ø Bewertung</p>
              </div>
            </CardContent>
          </Card>
          <Card>
            <CardContent className="flex items-center gap-3 p-4">
              <div className="rounded-lg bg-red-500/15 p-2">
                <Heart className="h-4 w-4 text-red-400" />
              </div>
              <div>
                <p className="text-2xl font-bold">{favoriteCount}</p>
                <p className="text-xs text-muted-foreground">Favoriten</p>
              </div>
            </CardContent>
          </Card>
        </div>
      )}

      {/* Create Tastebook */}
      {!tastebook && (
        <Card>
          <CardContent className="space-y-3 p-6 text-center">
            <p>Du hast noch kein Tastebook. Erstelle jetzt dein erstes!</p>
            <CreateTastebookButton
              userId={user.id}
              displayName={profile.display_name}
            />
          </CardContent>
        </Card>
      )}

      {/* Search */}
      {tastebook && totalRestaurants > 0 && (
        <DashboardSearch initialQuery={sp.q || ""} />
      )}

      {/* Active Restaurants */}
      {activeRestaurants.length > 0 && (
        <div className="space-y-3">
          <h2 className="text-lg font-semibold">
            {searchQuery
              ? `Ergebnisse (${activeRestaurants.length})`
              : `Aktive Restaurants (${activeRestaurants.length})`}
          </h2>
          <div className="grid gap-3 sm:grid-cols-2">
            {activeRestaurants.map((r) => {
              const cuisines =
                r.restaurant_cuisines
                  ?.map((rc) => rc.cuisine_categories?.name)
                  .filter(Boolean) || [];
              return (
                <Card
                  key={r.id}
                  className="group overflow-hidden transition-all hover:shadow-md"
                >
                  <CardContent className="flex items-start justify-between gap-3 p-4">
                    <div className="min-w-0 flex-1 space-y-1.5">
                      <div className="flex items-center gap-2">
                        <h3 className="truncate font-bold">{r.name}</h3>
                        {r.is_favorite && (
                          <Heart className="h-3.5 w-3.5 shrink-0 fill-red-500 text-red-500" />
                        )}
                        {r.is_closed && (
                          <Badge
                            variant="destructive"
                            className="shrink-0 text-[10px]"
                          >
                            Geschlossen
                          </Badge>
                        )}
                      </div>
                      <OverallRating
                        rating={r.rating_overall}
                        size="sm"
                        showValue
                      />
                      {cuisines.length > 0 && (
                        <div className="flex flex-wrap gap-1">
                          {cuisines.slice(0, 3).map((c: string) => (
                            <span
                              key={c}
                              className="rounded-full bg-muted px-2 py-0.5 text-[10px] font-medium text-muted-foreground"
                            >
                              {c}
                            </span>
                          ))}
                        </div>
                      )}
                      {r.last_visited_at && (
                        <p className="text-[10px] text-muted-foreground">
                          Zuletzt: {new Date(r.last_visited_at).toLocaleDateString("de-DE")}
                          {r.visit_count > 0 && ` · ${r.visit_count}× besucht`}
                        </p>
                      )}
                    </div>
                    <Link
                      href={`/dashboard/restaurant/${r.id}/edit`}
                      className={`${buttonVariants({
                        variant: "ghost",
                        size: "icon",
                      })} text-muted-foreground hover:text-[var(--gold)]`}
                    >
                      <Edit className="h-4 w-4" />
                    </Link>
                  </CardContent>
                </Card>
              );
            })}
          </div>
        </div>
      )}

      {/* No results from search */}
      {searchQuery && activeRestaurants.length === 0 && (
        <p className="py-8 text-center text-muted-foreground">
          Keine Restaurants gefunden.
        </p>
      )}

      {/* Archived */}
      {archivedRestaurants.length > 0 && (
        <div className="space-y-3">
          <h2 className="flex items-center gap-2 text-lg font-semibold text-muted-foreground">
            <Archive className="h-4 w-4" />
            Archiviert ({archivedRestaurants.length})
          </h2>
          <div className="grid gap-3 sm:grid-cols-2">
            {archivedRestaurants.map((r) => (
              <Card key={r.id} className="opacity-50">
                <CardContent className="flex items-center justify-between p-4">
                  <span className="text-sm">{r.name}</span>
                  <Link
                    href={`/dashboard/restaurant/${r.id}/edit`}
                    className={buttonVariants({
                      variant: "ghost",
                      size: "icon",
                    })}
                  >
                    <Edit className="h-4 w-4" />
                  </Link>
                </CardContent>
              </Card>
            ))}
          </div>
        </div>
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
