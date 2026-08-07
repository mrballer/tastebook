"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Upload, Archive, RotateCcw, Heart } from "lucide-react";

interface Category {
  id: string;
  name: string;
}

interface RestaurantData {
  id: string;
  name: string;
  image_url: string | null;
  address: string | null;
  google_maps_url: string | null;
  website: string | null;
  notes: string | null;
  visit_count: number;
  last_visited_at: string | null;
  is_favorite: boolean;
  is_closed: boolean;
  // Nullable seit FOUND-03: importierte Restaurants koennen unbewertet sein.
  // ACHTUNG Phase-2-Uebertrag: die Initialisierung unten faellt per `|| 3`
  // auf eine erfundene 3 zurueck. Muss vor Phase 4 (Import) behoben sein.
  rating_overall: number | null;
  rating_cuisine: number | null;
  rating_service: number | null;
  rating_ambiance: number | null;
  rating_price: number | null;
  archived_at: string | null;
  cuisine_ids: string[];
  style_ids: string[];
  tag_ids: string[];
}

interface RestaurantFormProps {
  tastebookId: string;
  cuisines: Category[];
  styles: Category[];
  tags: Category[];
  restaurant?: RestaurantData;
}

function RatingInput({
  label,
  emoji,
  value,
  onChange,
}: {
  label: string;
  emoji: string;
  value: number;
  onChange: (v: number) => void;
}) {
  const [hover, setHover] = useState(0);

  return (
    <div className="space-y-1">
      <Label className="text-sm font-medium">{label}</Label>
      <div className="flex gap-0.5">
        {[1, 2, 3, 4, 5].map((n) => (
          <button
            key={n}
            type="button"
            onClick={() => onChange(n)}
            onMouseEnter={() => setHover(n)}
            onMouseLeave={() => setHover(0)}
            className={`text-xl transition-all hover:scale-110 ${
              n <= (hover || value) ? "opacity-100" : "opacity-20"
            }`}
          >
            {emoji}
          </button>
        ))}
        <span className="ml-1.5 self-center text-sm font-semibold text-muted-foreground">
          {value}.0
        </span>
      </div>
    </div>
  );
}

export function RestaurantForm({
  tastebookId,
  cuisines,
  styles,
  tags,
  restaurant,
}: RestaurantFormProps) {
  const router = useRouter();
  const supabase = createClient();
  const isEdit = !!restaurant;

  const [name, setName] = useState(restaurant?.name || "");
  const [address, setAddress] = useState(restaurant?.address || "");
  const [googleMapsUrl, setGoogleMapsUrl] = useState(
    restaurant?.google_maps_url || ""
  );
  const [website, setWebsite] = useState(restaurant?.website || "");
  const [notes, setNotes] = useState(restaurant?.notes || "");
  const [visitCount, setVisitCount] = useState(restaurant?.visit_count || 0);
  const [lastVisited, setLastVisited] = useState(
    restaurant?.last_visited_at || ""
  );
  const [isFavorite, setIsFavorite] = useState(
    restaurant?.is_favorite || false
  );
  const [isClosed, setIsClosed] = useState(restaurant?.is_closed || false);
  const [ratingOverall, setRatingOverall] = useState(
    restaurant?.rating_overall || 3
  );
  const [ratingCuisine, setRatingCuisine] = useState(
    restaurant?.rating_cuisine || 3
  );
  const [ratingService, setRatingService] = useState(
    restaurant?.rating_service || 3
  );
  const [ratingAmbiance, setRatingAmbiance] = useState(
    restaurant?.rating_ambiance || 3
  );
  const [ratingPrice, setRatingPrice] = useState(
    restaurant?.rating_price || 3
  );
  const [selectedCuisines, setSelectedCuisines] = useState<string[]>(
    restaurant?.cuisine_ids || []
  );
  const [selectedStyles, setSelectedStyles] = useState<string[]>(
    restaurant?.style_ids || []
  );
  const [selectedTags, setSelectedTags] = useState<string[]>(
    restaurant?.tag_ids || []
  );
  const [newCuisine, setNewCuisine] = useState("");
  const [imageFile, setImageFile] = useState<File | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  function toggleSelection(
    id: string,
    list: string[],
    setList: (v: string[]) => void
  ) {
    setList(
      list.includes(id) ? list.filter((i) => i !== id) : [...list, id]
    );
  }

  async function handleAddCuisine() {
    if (!newCuisine.trim()) return;
    const { data, error } = await supabase
      .from("cuisine_categories")
      .insert({ name: newCuisine.trim() })
      .select("id")
      .single();
    if (data) {
      setSelectedCuisines([...selectedCuisines, data.id]);
      cuisines.push({ id: data.id, name: newCuisine.trim() });
      setNewCuisine("");
    }
  }

  async function uploadImage(restaurantId: string): Promise<string | null> {
    if (!imageFile) return restaurant?.image_url || null;

    const ext = imageFile.name.split(".").pop();
    const path = `${tastebookId}/${restaurantId}.${ext}`;

    const { error } = await supabase.storage
      .from("restaurant-images")
      .upload(path, imageFile, { upsert: true });

    if (error) return restaurant?.image_url || null;

    const {
      data: { publicUrl },
    } = supabase.storage.from("restaurant-images").getPublicUrl(path);

    return publicUrl;
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");

    if (selectedCuisines.length === 0) {
      setError("Bitte mindestens eine Küchenkategorie auswählen.");
      return;
    }

    setLoading(true);

    try {
      let restaurantId = restaurant?.id;

      const restaurantData = {
        tastebook_id: tastebookId,
        name,
        address: address || null,
        google_maps_url: googleMapsUrl || null,
        website: website || null,
        notes: notes || null,
        visit_count: visitCount,
        last_visited_at: lastVisited || null,
        is_favorite: isFavorite,
        is_closed: isClosed,
        rating_overall: ratingOverall,
        rating_cuisine: ratingCuisine,
        rating_service: ratingService,
        rating_ambiance: ratingAmbiance,
        rating_price: ratingPrice,
      };

      if (isEdit && restaurantId) {
        const { error } = await supabase
          .from("restaurants")
          .update(restaurantData)
          .eq("id", restaurantId);
        if (error) throw error;
      } else {
        const { data, error } = await supabase
          .from("restaurants")
          .insert(restaurantData)
          .select("id")
          .single();
        if (error) throw error;
        restaurantId = data.id;
      }

      // Upload image
      const imageUrl = await uploadImage(restaurantId!);
      if (imageUrl !== (restaurant?.image_url || null)) {
        await supabase
          .from("restaurants")
          .update({ image_url: imageUrl })
          .eq("id", restaurantId!);
      }

      // Update cuisines
      await supabase
        .from("restaurant_cuisines")
        .delete()
        .eq("restaurant_id", restaurantId!);
      if (selectedCuisines.length > 0) {
        await supabase.from("restaurant_cuisines").insert(
          selectedCuisines.map((cid) => ({
            restaurant_id: restaurantId!,
            cuisine_id: cid,
          }))
        );
      }

      // Update styles
      await supabase
        .from("restaurant_styles")
        .delete()
        .eq("restaurant_id", restaurantId!);
      if (selectedStyles.length > 0) {
        await supabase.from("restaurant_styles").insert(
          selectedStyles.map((sid) => ({
            restaurant_id: restaurantId!,
            style_id: sid,
          }))
        );
      }

      // Update tags
      await supabase
        .from("restaurant_tags")
        .delete()
        .eq("restaurant_id", restaurantId!);
      if (selectedTags.length > 0) {
        await supabase.from("restaurant_tags").insert(
          selectedTags.map((tid) => ({
            restaurant_id: restaurantId!,
            tag_id: tid,
          }))
        );
      }

      router.push("/dashboard");
      router.refresh();
    } catch (err) {
      const message =
        err instanceof Error && err.message
          ? err.message
          : "Ein Fehler ist aufgetreten.";
      setError(message);
      setLoading(false);
    }
  }

  async function handleArchive() {
    if (!restaurant?.id) return;
    const archived = restaurant.archived_at ? null : new Date().toISOString();
    await supabase
      .from("restaurants")
      .update({ archived_at: archived })
      .eq("id", restaurant.id);
    router.push("/dashboard");
    router.refresh();
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-6">
      <Card>
        <CardContent className="space-y-4 p-6">
          {/* Name */}
          <div className="space-y-2">
            <Label htmlFor="name">Restaurantname *</Label>
            <Input
              id="name"
              value={name}
              onChange={(e) => setName(e.target.value)}
              required
            />
          </div>

          {/* Image Upload */}
          <div className="space-y-2">
            <Label>Restaurantbild</Label>
            <div className="flex items-center gap-3">
              <label className="flex cursor-pointer items-center gap-2 rounded-md border border-dashed px-4 py-2 text-sm hover:bg-muted">
                <Upload className="h-4 w-4" />
                {imageFile ? imageFile.name : "Bild auswählen"}
                <input
                  type="file"
                  accept="image/*"
                  className="hidden"
                  onChange={(e) => setImageFile(e.target.files?.[0] || null)}
                />
              </label>
              {restaurant?.image_url && !imageFile && (
                <img
                  src={restaurant.image_url}
                  alt="Current"
                  className="h-12 w-12 rounded object-cover"
                />
              )}
            </div>
          </div>

          {/* Ratings */}
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <RatingInput
              label="Overall"
              emoji="⭐"
              value={ratingOverall}
              onChange={setRatingOverall}
            />
            <RatingInput
              label="Küche"
              emoji="🍽️"
              value={ratingCuisine}
              onChange={setRatingCuisine}
            />
            <RatingInput
              label="Service"
              emoji="💁"
              value={ratingService}
              onChange={setRatingService}
            />
            <RatingInput
              label="Ambiente"
              emoji="🕯️"
              value={ratingAmbiance}
              onChange={setRatingAmbiance}
            />
            <RatingInput
              label="Preis"
              emoji="💶"
              value={ratingPrice}
              onChange={setRatingPrice}
            />
          </div>
        </CardContent>
      </Card>

      {/* Cuisines */}
      <Card>
        <CardContent className="space-y-3 p-6">
          <Label>Küchenkategorie * (mindestens eine)</Label>
          <div className="flex flex-wrap gap-2">
            {cuisines.map((c) => (
              <Badge
                key={c.id}
                variant={
                  selectedCuisines.includes(c.id) ? "default" : "outline"
                }
                className="cursor-pointer"
                onClick={() =>
                  toggleSelection(c.id, selectedCuisines, setSelectedCuisines)
                }
              >
                {c.name}
              </Badge>
            ))}
          </div>
          <div className="flex gap-2">
            <Input
              placeholder="Neue Küche hinzufügen..."
              value={newCuisine}
              onChange={(e) => setNewCuisine(e.target.value)}
              className="max-w-xs"
            />
            <Button type="button" variant="outline" size="sm" onClick={handleAddCuisine}>
              +
            </Button>
          </div>
        </CardContent>
      </Card>

      {/* Styles */}
      <Card>
        <CardContent className="space-y-3 p-6">
          <Label>Restaurantstil (optional)</Label>
          <div className="flex flex-wrap gap-2">
            {styles.map((s) => (
              <Badge
                key={s.id}
                variant={
                  selectedStyles.includes(s.id) ? "default" : "outline"
                }
                className="cursor-pointer"
                onClick={() =>
                  toggleSelection(s.id, selectedStyles, setSelectedStyles)
                }
              >
                {s.name}
              </Badge>
            ))}
          </div>
        </CardContent>
      </Card>

      {/* Tags */}
      <Card>
        <CardContent className="space-y-3 p-6">
          <Label>Tags / Badges (optional)</Label>
          <div className="flex flex-wrap gap-2">
            {tags.map((t) => (
              <Badge
                key={t.id}
                variant={selectedTags.includes(t.id) ? "default" : "outline"}
                className="cursor-pointer"
                onClick={() =>
                  toggleSelection(t.id, selectedTags, setSelectedTags)
                }
              >
                {t.name}
              </Badge>
            ))}
          </div>
        </CardContent>
      </Card>

      {/* Optional fields */}
      <Card>
        <CardContent className="space-y-4 p-6">
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label htmlFor="address">Adresse</Label>
              <Input
                id="address"
                value={address}
                onChange={(e) => setAddress(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="maps">Google Maps Link</Label>
              <Input
                id="maps"
                value={googleMapsUrl}
                onChange={(e) => setGoogleMapsUrl(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="website">Website</Label>
              <Input
                id="website"
                value={website}
                onChange={(e) => setWebsite(e.target.value)}
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="visits">Besuchsanzahl</Label>
              <Input
                id="visits"
                type="number"
                min={0}
                value={visitCount}
                onChange={(e) => setVisitCount(Number(e.target.value))}
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="lastVisit">Letzter Besuch</Label>
              <Input
                id="lastVisit"
                type="date"
                value={lastVisited}
                onChange={(e) => setLastVisited(e.target.value)}
              />
            </div>
          </div>

          <div className="space-y-2">
            <Label htmlFor="notes">Notizen / Kommentar</Label>
            <Textarea
              id="notes"
              value={notes}
              onChange={(e) => setNotes(e.target.value)}
              rows={3}
            />
          </div>

          <div className="flex gap-4">
            <label className="flex items-center gap-2 text-sm">
              <input
                type="checkbox"
                checked={isFavorite}
                onChange={(e) => setIsFavorite(e.target.checked)}
              />
              <Heart className="h-3.5 w-3.5 text-red-500" /> Favorit
            </label>
            <label className="flex items-center gap-2 text-sm">
              <input
                type="checkbox"
                checked={isClosed}
                onChange={(e) => setIsClosed(e.target.checked)}
              />
              Geschlossen
            </label>
          </div>
        </CardContent>
      </Card>

      {error && <p className="text-sm text-red-500">{error}</p>}

      <div className="flex gap-3">
        <Button type="submit" disabled={loading}>
          {loading
            ? "Wird gespeichert..."
            : isEdit
            ? "Speichern"
            : "Restaurant erstellen"}
        </Button>
        {isEdit && (
          <Button type="button" variant="outline" onClick={handleArchive}>
            {restaurant?.archived_at ? (
              <>
                <RotateCcw className="mr-1 h-4 w-4" />
                Wiederherstellen
              </>
            ) : (
              <>
                <Archive className="mr-1 h-4 w-4" />
                Archivieren
              </>
            )}
          </Button>
        )}
      </div>
    </form>
  );
}
