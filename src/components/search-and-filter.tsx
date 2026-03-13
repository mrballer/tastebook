"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Search, X, SlidersHorizontal } from "lucide-react";

interface SearchAndFilterProps {
  slug: string;
  cuisines: { id: string; name: string }[];
  styles: { id: string; name: string }[];
  currentParams: { [key: string]: string | undefined };
}

export function SearchAndFilter({
  slug,
  cuisines,
  styles,
  currentParams,
}: SearchAndFilterProps) {
  const router = useRouter();
  const [search, setSearch] = useState(currentParams.q || "");
  const [showFilters, setShowFilters] = useState(false);

  function applyParams(updates: Record<string, string | null | undefined>) {
    const params = new URLSearchParams();
    const merged = { ...currentParams, ...updates };
    Object.entries(merged).forEach(([k, v]) => {
      if (v && v !== "all") params.set(k, v);
    });
    router.push(`/${slug}?${params.toString()}`);
  }

  function handleSearch(e: React.FormEvent) {
    e.preventDefault();
    applyParams({ q: search || undefined });
  }

  function clearFilters() {
    setSearch("");
    router.push(`/${slug}`);
  }

  const hasFilters = Object.keys(currentParams).length > 0;

  return (
    <div className="space-y-3">
      <form onSubmit={handleSearch} className="flex gap-2">
        <div className="relative flex-1">
          <Search className="absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
          <Input
            placeholder="Restaurant suchen..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            className="pl-9"
          />
        </div>
        <Button type="submit" variant="secondary">
          Suchen
        </Button>
        <Button
          type="button"
          variant="outline"
          size="icon"
          onClick={() => setShowFilters(!showFilters)}
        >
          <SlidersHorizontal className="h-4 w-4" />
        </Button>
        {hasFilters && (
          <Button type="button" variant="ghost" size="icon" onClick={clearFilters}>
            <X className="h-4 w-4" />
          </Button>
        )}
      </form>

      {showFilters && (
        <div className="grid grid-cols-2 gap-3 rounded-lg border p-4 sm:grid-cols-4">
          <Select
            value={currentParams.rating || "all"}
            onValueChange={(v) => applyParams({ rating: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="Overall Rating" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle Ratings</SelectItem>
              {[5, 4, 3, 2, 1].map((n) => (
                <SelectItem key={n} value={String(n)}>
                  {"⭐".repeat(n)}+
                </SelectItem>
              ))}
            </SelectContent>
          </Select>

          <Select
            value={currentParams.cuisine_rating || "all"}
            onValueChange={(v) => applyParams({ cuisine_rating: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="🍽️ Küche" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle</SelectItem>
              {[5, 4, 3, 2, 1].map((n) => (
                <SelectItem key={n} value={String(n)}>
                  {"🍽️".repeat(n)}+
                </SelectItem>
              ))}
            </SelectContent>
          </Select>

          <Select
            value={currentParams.service_rating || "all"}
            onValueChange={(v) => applyParams({ service_rating: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="🤝 Service" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle</SelectItem>
              {[5, 4, 3, 2, 1].map((n) => (
                <SelectItem key={n} value={String(n)}>
                  {"🤝".repeat(n)}+
                </SelectItem>
              ))}
            </SelectContent>
          </Select>

          <Select
            value={currentParams.ambiance_rating || "all"}
            onValueChange={(v) => applyParams({ ambiance_rating: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="🕯️ Ambiente" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle</SelectItem>
              {[5, 4, 3, 2, 1].map((n) => (
                <SelectItem key={n} value={String(n)}>
                  {"🕯️".repeat(n)}+
                </SelectItem>
              ))}
            </SelectContent>
          </Select>

          <Select
            value={currentParams.price_rating || "all"}
            onValueChange={(v) => applyParams({ price_rating: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="💶 Preis" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle</SelectItem>
              {[5, 4, 3, 2, 1].map((n) => (
                <SelectItem key={n} value={String(n)}>
                  {"💶".repeat(n)}+
                </SelectItem>
              ))}
            </SelectContent>
          </Select>

          <Select
            value={currentParams.favorite || "all"}
            onValueChange={(v) => applyParams({ favorite: v })}
          >
            <SelectTrigger>
              <SelectValue placeholder="Favoriten" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Alle</SelectItem>
              <SelectItem value="true">❤️ Nur Favoriten</SelectItem>
            </SelectContent>
          </Select>
        </div>
      )}
    </div>
  );
}
