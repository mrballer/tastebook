import { notFound } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { OverallRating, SubRatings } from "@/components/rating-display";
import { Badge } from "@/components/ui/badge";
import { buttonVariants } from "@/components/ui/button";
import { Separator } from "@/components/ui/separator";
import {
  ArrowLeft,
  MapPin,
  Globe,
  Heart,
  Calendar,
  Edit,
  Archive,
} from "lucide-react";

interface Props {
  params: Promise<{ slug: string; id: string }>;
}

export default async function RestaurantDetailPage({ params }: Props) {
  const { slug, id } = await params;
  const supabase = await createClient();

  // Get current user
  const {
    data: { user },
  } = await supabase.auth.getUser();

  // Get restaurant with relations
  const { data: restaurant } = await supabase
    .from("restaurants")
    .select(
      `*,
       tastebooks!inner(id, owner_id, profiles!inner(slug, display_name)),
       restaurant_cuisines(cuisine_categories(name)),
       restaurant_styles(style_categories(name)),
       restaurant_tags(tags(name))`
    )
    .eq("id", id)
    .single();

  if (!restaurant || restaurant.tastebooks.profiles.slug !== slug)
    return notFound();

  const isOwner = user?.id === restaurant.tastebooks.owner_id;

  // Check if admin
  let isAdmin = false;
  if (user) {
    const { data: profile } = await supabase
      .from("profiles")
      .select("role")
      .eq("id", user.id)
      .single();
    isAdmin = profile?.role === "admin";
  }

  const canEdit = isOwner || isAdmin;
  const cuisines =
    restaurant.restaurant_cuisines
      ?.map((rc: any) => rc.cuisine_categories?.name)
      .filter(Boolean) || [];
  const styles =
    restaurant.restaurant_styles
      ?.map((rs: any) => rs.style_categories?.name)
      .filter(Boolean) || [];
  const tags =
    restaurant.restaurant_tags
      ?.map((rt: any) => rt.tags?.name)
      .filter(Boolean) || [];

  return (
    <div className="space-y-6">
      <Link
        href={`/${slug}`}
        className="inline-flex items-center gap-1 text-sm text-muted-foreground hover:text-foreground"
      >
        <ArrowLeft className="h-4 w-4" />
        Zurück zu {restaurant.tastebooks.profiles.display_name}&apos;s Tastebook
      </Link>

      {/* Image */}
      {restaurant.image_url && (
        <div className="aspect-video overflow-hidden rounded-lg">
          <img
            src={restaurant.image_url}
            alt={restaurant.name}
            className="h-full w-full object-cover"
          />
        </div>
      )}

      {/* Header */}
      <div className="flex items-start justify-between">
        <div className="space-y-1">
          <div className="flex items-center gap-2">
            <h1 className="text-3xl font-bold">{restaurant.name}</h1>
            {restaurant.is_favorite && (
              <Heart className="h-6 w-6 fill-red-500 text-red-500" />
            )}
          </div>
          {restaurant.is_closed && (
            <Badge variant="destructive">Geschlossen</Badge>
          )}
        </div>
        {canEdit && (
          <div className="flex gap-2">
            <Link href={`/dashboard/restaurant/${id}/edit`} className={buttonVariants({ variant: "outline", size: "sm" })}>
                <Edit className="mr-1 h-4 w-4" />
                Bearbeiten
            </Link>
          </div>
        )}
      </div>

      {/* Ratings */}
      <div className="space-y-3">
        <div>
          <span className="text-sm font-medium text-muted-foreground">
            Overall
          </span>
          <OverallRating rating={restaurant.rating_overall} />
        </div>
        <SubRatings
          cuisine={restaurant.rating_cuisine}
          service={restaurant.rating_service}
          ambiance={restaurant.rating_ambiance}
          price={restaurant.rating_price}
        />
      </div>

      <Separator />

      {/* Categories & Tags */}
      <div className="flex flex-wrap gap-2">
        {cuisines.map((c: string) => (
          <Badge key={c} variant="secondary">
            {c}
          </Badge>
        ))}
        {styles.map((s: string) => (
          <Badge key={s} variant="outline">
            {s}
          </Badge>
        ))}
        {tags.map((t: string) => (
          <Badge key={t}>{t}</Badge>
        ))}
      </div>

      {/* Details */}
      <div className="space-y-3">
        {restaurant.address && (
          <div className="flex items-center gap-2 text-sm">
            <MapPin className="h-4 w-4 text-muted-foreground" />
            {restaurant.google_maps_url ? (
              <a
                href={restaurant.google_maps_url}
                target="_blank"
                rel="noopener noreferrer"
                className="hover:underline"
              >
                {restaurant.address}
              </a>
            ) : (
              <span>{restaurant.address}</span>
            )}
          </div>
        )}
        {restaurant.website && (
          <div className="flex items-center gap-2 text-sm">
            <Globe className="h-4 w-4 text-muted-foreground" />
            <a
              href={restaurant.website}
              target="_blank"
              rel="noopener noreferrer"
              className="hover:underline"
            >
              Website
            </a>
          </div>
        )}
        {restaurant.last_visited_at && (
          <div className="flex items-center gap-2 text-sm">
            <Calendar className="h-4 w-4 text-muted-foreground" />
            <span>
              Letzter Besuch:{" "}
              {new Date(restaurant.last_visited_at).toLocaleDateString("de-DE")}
            </span>
            {restaurant.visit_count > 0 && (
              <span className="text-muted-foreground">
                ({restaurant.visit_count}x besucht)
              </span>
            )}
          </div>
        )}
      </div>

      {/* Notes */}
      {restaurant.notes && (
        <>
          <Separator />
          <div>
            <h2 className="mb-2 font-semibold">Notizen</h2>
            <p className="whitespace-pre-wrap text-sm text-muted-foreground">
              {restaurant.notes}
            </p>
          </div>
        </>
      )}
    </div>
  );
}
