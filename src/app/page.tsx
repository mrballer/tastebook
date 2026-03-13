import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import { BookOpen, UtensilsCrossed } from "lucide-react";

export default async function HomePage() {
  const supabase = await createClient();

  const { data: tastebooks } = await supabase
    .from("tastebooks")
    .select(
      "id, title, description, owner_id, profiles!inner(display_name, slug, avatar_url), restaurants(count)"
    )
    .order("created_at", { ascending: false });

  return (
    <div className="space-y-12">
      {/* Hero */}
      <div className="-mx-4 -mt-8 mb-4 rounded-b-3xl bg-card px-4 py-16 text-center">
        <div className="flex items-center justify-center gap-3">
          <BookOpen className="h-10 w-10 text-[var(--gold)]" />
          <h1 className="text-5xl font-bold tracking-tight text-[var(--gold)]">
            tastebook
          </h1>
        </div>
        <p className="mx-auto mt-3 max-w-md text-lg text-muted-foreground">
          Entdecke persönliche Restaurantbewertungen und teile deine
          kulinarischen Erlebnisse.
        </p>
      </div>

      {/* Tastebook Grid */}
      {tastebooks && tastebooks.length > 0 ? (
        <div className="grid gap-5 sm:grid-cols-2 lg:grid-cols-3">
          {tastebooks.map((tb: any) => {
            const restaurantCount = tb.restaurants?.[0]?.count ?? 0;
            return (
              <Link key={tb.id} href={`/${tb.profiles.slug}`}>
                <Card className="group overflow-hidden transition-all duration-200 hover:-translate-y-0.5 hover:shadow-xl">
                  <CardContent className="flex items-center gap-4 p-6">
                    <Avatar className="h-14 w-14 ring-2 ring-primary/10">
                      <AvatarFallback className="bg-primary/10 text-lg font-semibold text-primary">
                        {tb.profiles.display_name
                          .split(" ")
                          .map((n: string) => n[0])
                          .join("")
                          .toUpperCase()}
                      </AvatarFallback>
                    </Avatar>
                    <div className="min-w-0 flex-1">
                      <h2 className="font-bold text-foreground group-hover:text-primary">
                        {tb.title}
                      </h2>
                      <p className="text-sm text-muted-foreground">
                        {tb.profiles.display_name}
                      </p>
                      <div className="mt-1 flex items-center gap-1 text-xs text-muted-foreground">
                        <UtensilsCrossed className="h-3 w-3" />
                        <span>
                          {restaurantCount}{" "}
                          {restaurantCount === 1
                            ? "Restaurant"
                            : "Restaurants"}
                        </span>
                      </div>
                      {tb.description && (
                        <p className="mt-1 text-sm text-muted-foreground line-clamp-1">
                          {tb.description}
                        </p>
                      )}
                    </div>
                  </CardContent>
                </Card>
              </Link>
            );
          })}
        </div>
      ) : (
        <div className="py-20 text-center">
          <BookOpen className="mx-auto h-12 w-12 text-muted-foreground/30" />
          <p className="mt-4 text-muted-foreground">
            Noch keine Tastebooks vorhanden.
          </p>
        </div>
      )}
    </div>
  );
}
