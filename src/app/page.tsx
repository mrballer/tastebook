import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import { BookOpen } from "lucide-react";

export default async function HomePage() {
  const supabase = await createClient();

  const { data: tastebooks } = await supabase
    .from("tastebooks")
    .select(
      "id, title, description, owner_id, profiles!inner(display_name, slug, avatar_url)"
    )
    .order("created_at", { ascending: false });

  return (
    <div className="space-y-8">
      <div className="space-y-2 text-center">
        <h1 className="text-4xl font-bold tracking-tight">tastebook</h1>
        <p className="text-muted-foreground">
          Entdecke persönliche Restaurantbewertungen
        </p>
      </div>

      {tastebooks && tastebooks.length > 0 ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {tastebooks.map((tb: any) => (
            <Link key={tb.id} href={`/${tb.profiles.slug}`}>
              <Card className="transition-shadow hover:shadow-md">
                <CardContent className="flex items-center gap-4 p-6">
                  <Avatar className="h-12 w-12">
                    <AvatarFallback>
                      {tb.profiles.display_name
                        .split(" ")
                        .map((n: string) => n[0])
                        .join("")
                        .toUpperCase()}
                    </AvatarFallback>
                  </Avatar>
                  <div>
                    <h2 className="font-semibold">{tb.title}</h2>
                    <p className="text-sm text-muted-foreground">
                      {tb.profiles.display_name}
                    </p>
                    {tb.description && (
                      <p className="mt-1 text-sm text-muted-foreground line-clamp-1">
                        {tb.description}
                      </p>
                    )}
                  </div>
                </CardContent>
              </Card>
            </Link>
          ))}
        </div>
      ) : (
        <div className="py-20 text-center">
          <BookOpen className="mx-auto h-12 w-12 text-muted-foreground/50" />
          <p className="mt-4 text-muted-foreground">
            Noch keine Tastebooks vorhanden.
          </p>
        </div>
      )}
    </div>
  );
}
