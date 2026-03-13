"use client";

import Link from "next/link";
import { Heart } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { OverallRating, SubRatings } from "@/components/rating-display";

// Color palette for cuisine-based card backgrounds
const CUISINE_COLORS: Record<string, string> = {
  Italienisch: "bg-amber-100",
  Japanisch: "bg-red-100",
  Indisch: "bg-orange-100",
  Mexikanisch: "bg-lime-100",
  Türkisch: "bg-rose-100",
  Griechisch: "bg-sky-100",
  Thailändisch: "bg-emerald-100",
  Chinesisch: "bg-yellow-100",
  Französisch: "bg-violet-100",
  default: "bg-neutral-100",
};

interface RestaurantCardProps {
  id: string;
  slug: string;
  name: string;
  imageUrl: string | null;
  ratingOverall: number;
  ratingCuisine: number;
  ratingService: number;
  ratingAmbiance: number;
  ratingPrice: number;
  cuisines: string[];
  styles: string[];
  isFavorite: boolean;
  isClosed: boolean;
}

export function RestaurantCard({
  id,
  slug,
  name,
  imageUrl,
  ratingOverall,
  ratingCuisine,
  ratingService,
  ratingAmbiance,
  ratingPrice,
  cuisines,
  styles,
  isFavorite,
  isClosed,
}: RestaurantCardProps) {
  const bgColor =
    CUISINE_COLORS[cuisines[0]] || CUISINE_COLORS.default;

  return (
    <Link href={`/${slug}/restaurant/${id}`}>
      <Card className="group overflow-hidden transition-shadow hover:shadow-lg">
        {/* Image or colored placeholder */}
        <div className={`relative aspect-[16/10] ${!imageUrl ? bgColor : ""}`}>
          {imageUrl ? (
            <img
              src={imageUrl}
              alt={name}
              className="h-full w-full object-cover"
            />
          ) : (
            <div className="flex h-full items-center justify-center">
              <span className="text-4xl opacity-40">🍽️</span>
            </div>
          )}
          {isFavorite && (
            <div className="absolute top-2 right-2">
              <Heart className="h-5 w-5 fill-red-500 text-red-500" />
            </div>
          )}
          {isClosed && (
            <div className="absolute top-2 left-2">
              <Badge variant="destructive" className="text-xs">
                Geschlossen
              </Badge>
            </div>
          )}
        </div>

        <CardContent className="space-y-2 p-4">
          <h3 className="font-semibold leading-tight group-hover:underline">
            {name}
          </h3>

          <OverallRating rating={ratingOverall} size="sm" />

          <SubRatings
            cuisine={ratingCuisine}
            service={ratingService}
            ambiance={ratingAmbiance}
            price={ratingPrice}
            size="sm"
          />

          <div className="flex flex-wrap gap-1 pt-1">
            {cuisines.map((c) => (
              <Badge key={c} variant="secondary" className="text-xs">
                {c}
              </Badge>
            ))}
            {styles.map((s) => (
              <Badge key={s} variant="outline" className="text-xs">
                {s}
              </Badge>
            ))}
          </div>
        </CardContent>
      </Card>
    </Link>
  );
}
