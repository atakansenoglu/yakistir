// Wardrobe item tags: the key-value description of one garment.
// Values are English keys; the iOS app shows Turkish labels for them.
// The app stores these on the phone (SwiftData); the server never stores them.

export const ITEM_TYPES = ["coat", "jacket", "blazer", "cardigan", "sweater", "sweatshirt", "shirt", "blouse", "tshirt", "top", "trousers", "jeans", "skirt", "shorts", "dress", "jumpsuit"] as const;
export type ItemType = (typeof ITEM_TYPES)[number];

export const ZONES = ["outer", "top", "bottom", "onepiece"] as const;
export type Zone = (typeof ZONES)[number];

export const TYPE_ZONE: Record<ItemType, Zone> = {
  coat: "outer",
  jacket: "outer",
  blazer: "outer",
  cardigan: "outer",
  sweater: "top",
  sweatshirt: "top",
  shirt: "top",
  blouse: "top",
  tshirt: "top",
  top: "top",
  trousers: "bottom",
  jeans: "bottom",
  skirt: "bottom",
  shorts: "bottom",
  dress: "onepiece",
  jumpsuit: "onepiece",
};

export const UNDERTONES = ["warm", "cool", "neutral"] as const;
export const PATTERNS = ["solid", "striped", "checked", "floral", "dotted", "animal", "graphic", "other"] as const;
export const PATTERN_SCALES = ["none", "small", "large"] as const;
export const FABRICS = ["cotton", "wool", "knit", "denim", "leather", "satin", "linen", "suede", "synthetic", "other"] as const;
export const FITS = ["slim", "regular", "oversize"] as const;
export const LENGTHS = ["cropped", "regular", "long", "mini", "midi", "maxi"] as const;
export const STYLES = ["casual", "office", "evening", "sporty", "boho", "minimal", "classic"] as const;
export const SEASONS = ["spring", "summer", "autumn", "winter"] as const;

export interface ItemTags {
  type: ItemType;
  colors: string[]; // main colour first, at most 3, plain English names ("navy", "beige")
  undertone: (typeof UNDERTONES)[number];
  pattern: (typeof PATTERNS)[number];
  patternScale: (typeof PATTERN_SCALES)[number];
  fabric: (typeof FABRICS)[number];
  fit: (typeof FITS)[number];
  length: (typeof LENGTHS)[number];
  formality: number; // 1 sporty .. 5 very dressy
  warmth: number; // 1 very light .. 5 very warm
  waterproof: boolean;
  statement: boolean;
  styles: (typeof STYLES)[number][];
  seasons: (typeof SEASONS)[number][];
}

export interface WardrobeItem extends ItemTags {
  id: string;
  wornDaysAgo?: number; // days since last worn, if known
}

const str = (values: readonly string[]) => ({ type: "string", enum: [...values] });

// JSON schema the tagging model must follow.
export const TAG_SCHEMA = {
  type: "object",
  properties: {
    type: str(ITEM_TYPES),
    colors: { type: "array", items: { type: "string" }, minItems: 1, maxItems: 3 },
    undertone: str(UNDERTONES),
    pattern: str(PATTERNS),
    patternScale: str(PATTERN_SCALES),
    fabric: str(FABRICS),
    fit: str(FITS),
    length: str(LENGTHS),
    formality: { type: "integer", minimum: 1, maximum: 5 },
    warmth: { type: "integer", minimum: 1, maximum: 5 },
    waterproof: { type: "boolean" },
    statement: { type: "boolean" },
    styles: { type: "array", items: str(STYLES), minItems: 1, maxItems: 3 },
    seasons: { type: "array", items: str(SEASONS), minItems: 1, maxItems: 4 },
  },
  required: ["type", "colors", "undertone", "pattern", "patternScale", "fabric", "fit", "length", "formality", "warmth", "waterproof", "statement", "styles", "seasons"],
} as const;

const inSet = <T extends string>(set: readonly T[], v: unknown, fallback: T): T =>
  (set as readonly string[]).includes(String(v)) ? (v as T) : fallback;
const clampInt = (v: unknown, lo: number, hi: number, fallback: number) => {
  const n = Math.round(Number(v));
  return Number.isFinite(n) ? Math.min(hi, Math.max(lo, n)) : fallback;
};
const cleanWord = (v: unknown) => String(v ?? "").toLowerCase().replace(/[^a-z \-]/g, "").trim().slice(0, 24);

// Normalises anything shaped roughly like tags (model output or client input).
// Returns null if the type is unknown, since the zone depends on it.
export function normalizeTags(raw: any): ItemTags | null {
  if (!raw || typeof raw !== "object") return null;
  if (!(ITEM_TYPES as readonly string[]).includes(String(raw.type))) return null;
  const list = <T extends string>(set: readonly T[], v: unknown, max: number): T[] =>
    Array.isArray(v) ? [...new Set(v.filter((x) => (set as readonly string[]).includes(String(x))))].slice(0, max) as T[] : [];
  const colors = Array.isArray(raw.colors) ? raw.colors.map(cleanWord).filter(Boolean).slice(0, 3) : [];
  return {
    type: raw.type,
    colors: colors.length ? colors : ["unknown"],
    undertone: inSet(UNDERTONES, raw.undertone, "neutral"),
    pattern: inSet(PATTERNS, raw.pattern, "solid"),
    patternScale: inSet(PATTERN_SCALES, raw.patternScale, "none"),
    fabric: inSet(FABRICS, raw.fabric, "other"),
    fit: inSet(FITS, raw.fit, "regular"),
    length: inSet(LENGTHS, raw.length, "regular"),
    formality: clampInt(raw.formality, 1, 5, 3),
    warmth: clampInt(raw.warmth, 1, 5, 3),
    waterproof: raw.waterproof === true,
    statement: raw.statement === true,
    styles: list(STYLES, raw.styles, 3),
    seasons: list(SEASONS, raw.seasons, 4),
  };
}

export function zoneOf(item: { type: ItemType }): Zone {
  return TYPE_ZONE[item.type];
}

// One compact line per item for the outfit prompt, e.g.
// "#12 sweater | navy | cool | solid | wool | regular/regular | formality 3 | warmth 4 | casual,office"
export function itemLine(i: WardrobeItem): string {
  const pattern = i.pattern === "solid" ? "solid" : `${i.pattern} (${i.patternScale})`;
  const flags = [i.waterproof ? "waterproof" : "", i.statement ? "statement piece" : "", i.wornDaysAgo !== undefined && i.wornDaysAgo <= 3 ? `worn ${i.wornDaysAgo}d ago` : ""]
    .filter(Boolean)
    .join(", ");
  return `#${i.id} ${i.type} | ${i.colors.join("+")} | ${i.undertone} | ${pattern} | ${i.fabric} | fit ${i.fit}, length ${i.length} | formality ${i.formality} | warmth ${i.warmth} | ${i.styles.join(",")}${flags ? ` | ${flags}` : ""}`;
}

export const TAG_SYSTEM = [
  "You are a fashion cataloguer. The image shows ONE garment from a woman's own wardrobe, usually on a plain or removed background, sometimes on a hanger or a person.",
  "Describe only the main garment. Ignore the background, hangers, other items, text and logos.",
  "colors: 1 to 3 plain English colour names, main colour first (e.g. navy, beige, camel, olive, burgundy, cream, black, white, grey, light blue).",
  "undertone: warm (yellow/orange/red base), cool (blue/pink/grey base) or neutral (black, white, grey, beige that sit either way).",
  "patternScale: none for solid, small for fine stripes/small dots/micro prints, large for bold prints.",
  "fit: how the garment is cut relative to the body. length: cropped/regular/long for tops and outerwear; mini/midi/maxi for skirts and dresses; regular or long for trousers.",
  "formality: 1 gym/lounge, 2 relaxed casual, 3 smart casual, 4 office/dinner, 5 formal event.",
  "warmth: 1 very light summer, 2 light, 3 mid-season, 4 warm, 5 heavy winter.",
  "statement: true if the piece draws the eye (bold colour, bold print, sequins, unusual cut); false for basics.",
  "styles: up to 3 that fit. seasons: every season it is comfortable in.",
].join("\n");
