"use client";

interface RatingDisplayProps {
  rating: number;
  emoji: string;
  max?: number;
  size?: "sm" | "md" | "lg";
  label?: string;
  showValue?: boolean;
}

export function RatingDisplay({
  rating,
  emoji,
  max = 5,
  size = "md",
  label,
  showValue = false,
}: RatingDisplayProps) {
  const textSize =
    size === "sm" ? "text-sm" : size === "md" ? "text-base" : "text-xl";

  return (
    <div className="flex flex-col gap-0.5">
      {label && (
        <span className="text-[11px] font-medium uppercase tracking-wider text-muted-foreground">
          {label}
        </span>
      )}
      <div className="flex items-center gap-0.5">
        <span className={`inline-flex ${textSize}`}>
          {Array.from({ length: max }, (_, i) => (
            <span
              key={i}
              className={i < rating ? "opacity-100" : "opacity-20"}
            >
              {emoji}
            </span>
          ))}
        </span>
        {showValue && (
          <span className="ml-1.5 text-sm font-semibold text-foreground">
            {rating}.0
          </span>
        )}
      </div>
    </div>
  );
}

export function OverallRating({
  rating,
  size = "md",
  showValue = true,
}: {
  rating: number;
  size?: "sm" | "md" | "lg";
  showValue?: boolean;
}) {
  return (
    <RatingDisplay rating={rating} emoji="⭐" size={size} showValue={showValue} />
  );
}

export function SubRatings({
  cuisine,
  service,
  ambiance,
  price,
  size = "sm",
}: {
  cuisine: number;
  service: number;
  ambiance: number;
  price: number;
  size?: "sm" | "md" | "lg";
}) {
  return (
    <div className="grid grid-cols-2 gap-x-6 gap-y-2">
      <RatingDisplay rating={cuisine} emoji="🍽️" size={size} label="Küche" />
      <RatingDisplay rating={service} emoji="💁" size={size} label="Service" />
      <RatingDisplay rating={ambiance} emoji="🕯️" size={size} label="Ambiente" />
      <RatingDisplay rating={price} emoji="💶" size={size} label="Preis" />
    </div>
  );
}
