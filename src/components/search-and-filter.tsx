"use client";

import { useRouter } from "next/navigation";
import { useState, useEffect, useRef, useCallback } from "react";
import { Input } from "@/components/ui/input";
import type { Database } from "@/types/database.types";
import { Search, X, Heart, ChevronLeft, ChevronRight } from "lucide-react";

type RestaurantRow = Database["public"]["Tables"]["restaurants"]["Row"];

// Nur die Felder, die diese Komponente tatsaechlich liest - aus dem
// generierten Schema abgeleitet, damit eine Spaltenumbenennung hier bricht
// statt still falsch zu zaehlen.
type FilterableRestaurant = Pick<
  RestaurantRow,
  "is_favorite" | "rating_overall"
> & {
  restaurant_cuisines?: { cuisine_categories: { name: string } | null }[];
  restaurant_styles?: { style_categories: { name: string } | null }[];
};

interface SearchAndFilterProps {
  slug: string;
  cuisines: { id: string; name: string }[];
  styles: { id: string; name: string }[];
  currentParams: { [key: string]: string | undefined };
  restaurants: FilterableRestaurant[];
}

function FilterPill({
  label,
  count,
  active,
  onClick,
  icon,
}: {
  label: string;
  count?: number;
  active: boolean;
  onClick: () => void;
  icon?: React.ReactNode;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`inline-flex shrink-0 items-center gap-1 rounded-full border px-3 py-1.5 text-xs font-medium transition-all ${
        active
          ? "border-primary bg-primary text-primary-foreground shadow-sm"
          : "border-border bg-card text-muted-foreground hover:border-primary/30 hover:text-foreground"
      }`}
    >
      {icon}
      {label}
      {count !== undefined && (
        <span
          className={`ml-0.5 rounded-full px-1.5 py-0.5 text-[10px] font-semibold leading-none ${
            active
              ? "bg-white/20 text-primary-foreground"
              : "bg-muted text-muted-foreground"
          }`}
        >
          {count}
        </span>
      )}
    </button>
  );
}

function ScrollableRow({ children }: { children: React.ReactNode }) {
  const scrollRef = useRef<HTMLDivElement>(null);
  const [canScrollLeft, setCanScrollLeft] = useState(false);
  const [canScrollRight, setCanScrollRight] = useState(false);

  const checkScroll = useCallback(() => {
    const el = scrollRef.current;
    if (!el) return;
    setCanScrollLeft(el.scrollLeft > 2);
    setCanScrollRight(el.scrollLeft < el.scrollWidth - el.clientWidth - 2);
  }, []);

  useEffect(() => {
    checkScroll();
    const el = scrollRef.current;
    if (!el) return;
    el.addEventListener("scroll", checkScroll, { passive: true });
    const ro = new ResizeObserver(checkScroll);
    ro.observe(el);
    return () => {
      el.removeEventListener("scroll", checkScroll);
      ro.disconnect();
    };
  }, [checkScroll]);

  const scroll = (dir: "left" | "right") => {
    const el = scrollRef.current;
    if (!el) return;
    el.scrollBy({ left: dir === "left" ? -150 : 150, behavior: "smooth" });
  };

  return (
    <div className="relative flex items-center">
      {canScrollLeft && (
        <button
          type="button"
          onClick={() => scroll("left")}
          className="absolute -left-1 z-10 flex h-7 w-7 items-center justify-center rounded-full bg-card/90 shadow-md ring-1 ring-border/50 backdrop-blur-sm transition-colors hover:bg-muted"
        >
          <ChevronLeft className="h-3.5 w-3.5 text-foreground" />
        </button>
      )}
      <div
        ref={scrollRef}
        className="scrollbar-hide flex gap-1.5 overflow-x-auto"
      >
        {children}
      </div>
      {canScrollRight && (
        <button
          type="button"
          onClick={() => scroll("right")}
          className="absolute -right-1 z-10 flex h-7 w-7 items-center justify-center rounded-full bg-card/90 shadow-md ring-1 ring-border/50 backdrop-blur-sm transition-colors hover:bg-muted"
        >
          <ChevronRight className="h-3.5 w-3.5 text-foreground" />
        </button>
      )}
    </div>
  );
}

export function SearchAndFilter({
  slug,
  cuisines,
  styles,
  currentParams,
  restaurants,
}: SearchAndFilterProps) {
  const router = useRouter();
  const [search, setSearch] = useState(currentParams.q || "");
  const debounceRef = useRef<ReturnType<typeof setTimeout>>(undefined);

  // Compute counts from restaurants
  const cuisineCounts: Record<string, number> = {};
  const styleCounts: Record<string, number> = {};
  let favoriteCount = 0;
  const ratingCounts: Record<number, number> = { 1: 0, 2: 0, 3: 0, 4: 0, 5: 0 };

  for (const r of restaurants) {
    if (r.is_favorite) favoriteCount++;
    // Unbewertete Restaurants fallen aus allen Zaehl-Buckets heraus, statt in
    // Bucket 0 zu landen.
    if (r.rating_overall !== null) {
      const rounded = Math.round(r.rating_overall);
      if (rounded >= 1 && rounded <= 5) ratingCounts[rounded]++;
    }
    for (const rc of r.restaurant_cuisines || []) {
      const name = rc.cuisine_categories?.name;
      if (name) cuisineCounts[name] = (cuisineCounts[name] || 0) + 1;
    }
    for (const rs of r.restaurant_styles || []) {
      const name = rs.style_categories?.name;
      if (name) styleCounts[name] = (styleCounts[name] || 0) + 1;
    }
  }

  function applyParams(updates: Record<string, string | null | undefined>) {
    const params = new URLSearchParams();
    const merged = { ...currentParams, ...updates };
    Object.entries(merged).forEach(([k, v]) => {
      if (v && v !== "all") params.set(k, v);
    });
    router.push(`/${slug}?${params.toString()}`);
  }

  useEffect(() => {
    if (debounceRef.current) clearTimeout(debounceRef.current);
    debounceRef.current = setTimeout(() => {
      const currentQ = currentParams.q || "";
      if (search !== currentQ) {
        applyParams({ q: search || undefined });
      }
    }, 300);
    return () => {
      if (debounceRef.current) clearTimeout(debounceRef.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [search]);

  function clearFilters() {
    setSearch("");
    router.push(`/${slug}`);
  }

  const hasFilters = Object.keys(currentParams).length > 0;
  const activeRatings = new Set(
    (currentParams.rating || "").split(",").map(Number).filter(Boolean)
  );
  const activeCuisine = currentParams.cuisine;
  const activeStyle = currentParams.style;
  const activeFavorite = currentParams.favorite === "true";

  function toggleRating(n: number) {
    const next = new Set(activeRatings);
    if (next.has(n)) next.delete(n);
    else next.add(n);
    const val = Array.from(next).sort().join(",");
    applyParams({ rating: val || undefined });
  }

  return (
    <div className="space-y-3">
      {/* Search Bar */}
      <div className="relative">
        <Search className="absolute left-4 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
        <Input
          placeholder="Restaurant suchen..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="h-11 rounded-full border-border/60 bg-card pl-11 pr-10 text-sm shadow-sm focus:border-primary/40 focus:ring-primary/20"
        />
        {search && (
          <button
            type="button"
            onClick={() => setSearch("")}
            className="absolute right-3 top-1/2 -translate-y-1/2 rounded-full p-1 text-muted-foreground hover:text-foreground"
          >
            <X className="h-3.5 w-3.5" />
          </button>
        )}
      </div>

      {/* Row 1: Rating pills + Favoriten + Stil-Pills */}
      <div className="flex items-center gap-1.5">
        {/* Rating Pills */}
        {[1, 2, 3, 4, 5].map((n) => (
          <FilterPill
            key={`rating-${n}`}
            label={`⭐${n}`}
            count={ratingCounts[n]}
            active={activeRatings.has(n)}
            onClick={() => toggleRating(n)}
          />
        ))}

        {/* Remaining pills in scrollable container */}
        <div className="min-w-0 flex-1">
          <ScrollableRow>
            <FilterPill
              label="Favoriten"
              count={favoriteCount}
              icon={<Heart className="h-3 w-3" />}
              active={activeFavorite}
              onClick={() =>
                applyParams({ favorite: activeFavorite ? undefined : "true" })
              }
            />

            {styles.map((s) => (
              <FilterPill
                key={s.id}
                label={s.name}
                count={styleCounts[s.name] || 0}
                active={activeStyle === s.name}
                onClick={() =>
                  applyParams({
                    style: activeStyle === s.name ? undefined : s.name,
                  })
                }
              />
            ))}

            {hasFilters && (
              <button
                type="button"
                onClick={clearFilters}
                className="shrink-0 text-xs font-medium text-primary hover:text-primary/80"
              >
                <X className="mr-0.5 inline h-3 w-3" />
                Reset
              </button>
            )}
          </ScrollableRow>
        </div>
      </div>

      {/* Row 2: Cuisine Pills (horizontal scroll) */}
      {cuisines.length > 0 && (
        <ScrollableRow>
          {cuisines.map((c) => (
            <FilterPill
              key={c.id}
              label={c.name}
              count={cuisineCounts[c.name] || 0}
              active={activeCuisine === c.name}
              onClick={() =>
                applyParams({
                  cuisine: activeCuisine === c.name ? undefined : c.name,
                })
              }
            />
          ))}
        </ScrollableRow>
      )}
    </div>
  );
}
