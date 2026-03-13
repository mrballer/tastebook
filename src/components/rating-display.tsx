"use client";

interface RatingDisplayProps {
  rating: number;
  emoji: string;
  max?: number;
  size?: "sm" | "md";
}

export function RatingDisplay({
  rating,
  emoji,
  max = 5,
  size = "md",
}: RatingDisplayProps) {
  const textSize = size === "sm" ? "text-sm" : "text-base";
  return (
    <span className={`inline-flex ${textSize}`}>
      {Array.from({ length: max }, (_, i) => (
        <span key={i} className={i < rating ? "opacity-100" : "opacity-20"}>
          {emoji}
        </span>
      ))}
    </span>
  );
}

export function OverallRating({
  rating,
  size = "md",
}: {
  rating: number;
  size?: "sm" | "md";
}) {
  return <RatingDisplay rating={rating} emoji="⭐" size={size} />;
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
  size?: "sm" | "md";
}) {
  return (
    <div className="flex flex-wrap gap-x-3 gap-y-1">
      <RatingDisplay rating={cuisine} emoji="🍽️" size={size} />
      <RatingDisplay rating={service} emoji="🤝" size={size} />
      <RatingDisplay rating={ambiance} emoji="🕯️" size={size} />
      <RatingDisplay rating={price} emoji="💶" size={size} />
    </div>
  );
}
