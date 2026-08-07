"use client";

import Link from "next/link";
import { Heart, UtensilsCrossed } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { OverallRating, SubRatings } from "@/components/rating-display";

const CUISINE_PILL_COLORS: Record<string, string> = {
  Italienisch: "bg-amber-500/15 text-amber-300 border-amber-500/30",
  Japanisch: "bg-red-500/15 text-red-300 border-red-500/30",
  Indisch: "bg-orange-500/15 text-orange-300 border-orange-500/30",
  Mexikanisch: "bg-lime-500/15 text-lime-300 border-lime-500/30",
  Türkisch: "bg-rose-500/15 text-rose-300 border-rose-500/30",
  Griechisch: "bg-sky-500/15 text-sky-300 border-sky-500/30",
  Thailändisch: "bg-emerald-500/15 text-emerald-300 border-emerald-500/30",
  Chinesisch: "bg-yellow-500/15 text-yellow-300 border-yellow-500/30",
  Französisch: "bg-violet-500/15 text-violet-300 border-violet-500/30",
  Koreanisch: "bg-pink-500/15 text-pink-300 border-pink-500/30",
  Vietnamesisch: "bg-teal-500/15 text-teal-300 border-teal-500/30",
  default: "bg-stone-500/15 text-stone-300 border-stone-500/30",
};

interface RestaurantCardProps {
  id: string;
  slug: string;
  name: string;
  imageUrl: string | null;
  ratingOverall: number | null;
  ratingCuisine: number | null;
  ratingService: number | null;
  ratingAmbiance: number | null;
  ratingPrice: number | null;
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
  return (
    <Link href={`/${slug}/restaurant/${id}`}>
      <Card
        className={`group relative overflow-hidden border-border/50 transition-all duration-200 hover:-translate-y-0.5 hover:border-[var(--gold)]/30 hover:shadow-xl hover:shadow-[var(--gold)]/5 ${
          isClosed ? "opacity-50 grayscale" : ""
        }`}
      >
        {/* Top section: Image + Name + Overall Rating */}
        <div className="relative bg-gradient-to-br from-white/[0.06] to-transparent p-5 pb-4">
          {/* Subtle gold accent top border */}
          <div className="absolute inset-x-0 top-0 h-[2px] bg-gradient-to-r from-transparent via-[var(--gold)]/20 to-transparent" />
          <div className="flex gap-4">
            {/* Thumbnail */}
            <div className="h-20 w-20 shrink-0 overflow-hidden rounded-xl bg-muted ring-1 ring-white/10">
              {imageUrl ? (
                <img
                  src={imageUrl}
                  alt={name}
                  className="h-full w-full object-cover"
                />
              ) : (
                <div className="flex h-full items-center justify-center">
                  <UtensilsCrossed className="h-6 w-6 text-muted-foreground/40" />
                </div>
              )}
            </div>

            {/* Content */}
            <div className="flex min-w-0 flex-1 flex-col gap-1.5">
              {/* Name + Favorite */}
              <div className="flex items-start justify-between gap-2">
                <h3 className="text-lg font-bold leading-tight text-foreground group-hover:text-[var(--gold)]">
                  {name}
                </h3>
                <div className="flex shrink-0 items-center gap-1.5">
                  {isFavorite && (
                    <Heart className="h-4 w-4 fill-red-500 text-red-500" />
                  )}
                  {isClosed && (
                    <Badge variant="destructive" className="text-[10px]">
                      Geschlossen
                    </Badge>
                  )}
                </div>
              </div>

              {/* Overall Rating */}
              <OverallRating rating={ratingOverall} size="sm" showValue />
            </div>
          </div>
        </div>

        {/* Divider */}
        <div className="border-t border-border/50" />

        {/* Bottom section: Sub-Ratings + Pills */}
        <CardContent className="p-5 pt-4">
          {/* Sub-Ratings 2x2 Grid */}
          <SubRatings
            cuisine={ratingCuisine}
            service={ratingService}
            ambiance={ratingAmbiance}
            price={ratingPrice}
            size="sm"
          />

          {/* Category Pills */}
          <div className="mt-3 flex flex-wrap gap-1.5">
            {cuisines.map((c) => (
              <span
                key={c}
                className={`inline-flex items-center rounded-full border px-2.5 py-0.5 text-xs font-medium ${
                  CUISINE_PILL_COLORS[c] || CUISINE_PILL_COLORS.default
                }`}
              >
                {c}
              </span>
            ))}
            {styles.map((s) => (
              <Badge key={s} variant="outline" className="rounded-full text-xs">
                {s}
              </Badge>
            ))}
          </div>
        </CardContent>
      </Card>
    </Link>
  );
}
