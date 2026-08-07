"use client";

// Eine fehlende Bewertung ist keine 0. Sie wird als en-dash dargestellt,
// dieselbe Idiomatik, die die KPI-Bloecke fuer "kein Wert" schon verwenden.
const NO_RATING = "–";

// Deutsche Zahlenform: genau eine Nachkommastelle, Komma als Dezimaltrenner.
// Ohne das wuerde eine numeric(2,1)-Bewertung als "3.5" erscheinen - und mit
// dem frueheren hartcodierten Suffix sogar als "3.5.0".
function formatRating(value: number) {
  return value.toFixed(1).replace(".", ",");
}

interface RatingDisplayProps {
  rating: number | null;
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
        {rating === null ? (
          // Keine leeren Sterne - die wuerden wie "0 von 5" wirken.
          <span className={`inline-flex ${textSize} text-muted-foreground`}>
            {NO_RATING}
          </span>
        ) : (
          <>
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
                {formatRating(rating)}
              </span>
            )}
          </>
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
  rating: number | null;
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
  cuisine: number | null;
  service: number | null;
  ambiance: number | null;
  price: number | null;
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
