// Stylist prompts for outfit suggestions. Versioned so results in the lab can be compared.
// The model only ever sees text: tags, ids, weather and the style card.

import type { FilterResult, OutfitRequest } from "./outfits.js";
import { weatherRules } from "./outfits.js";

export const OUTFIT_PROMPT_VERSION = "outfit-v1";

const STYLIST_RULES = [
  "STYLING RULES (follow them like a professional stylist would):",
  "Structure: an outfit is (one top + one bottom) or (one dress/jumpsuit), plus at most one outer layer. Use only item ids from the list; never invent items. Shoes and bags are not in the wardrobe; do not mention them.",
  "Colour: at most 3 colours per outfit. Build on a neutral base (black, white, grey, navy, beige, camel, cream, denim) with at most one accent colour, or go tonal (shades of one colour). Complementary pairs are fine when one of them is muted. Keep undertones consistent (warm with warm or neutral, cool with cool or neutral).",
  "Proportion: balance volume. Oversize top with slim or straight bottom; fitted top with wide or flowing bottom. Cropped tops go with high-rise or longer bottoms. A long outer layer works best over a slimmer line.",
  "Harmony: formality of all pieces within 1 step of each other. At most one patterned or statement piece per outfit; everything else supports it. Mix textures with intent (knit with smooth, denim with crisp cotton), not three heavy textures together.",
  "Weather: total warmth must suit the coldest part of the day; if morning and evening differ a lot from noon, use a layer that can come off. Avoid suede and satin when rain is likely; prefer a waterproof outer layer then.",
  "Personal: respect the style card. Never use disliked colours as the main colour. Avoid the cuts she avoids. Lean towards her liked colours and styles. Learn from outfits she liked; avoid repeating outfits she rejected. Avoid items worn in the last 3 days unless nothing else works.",
  "Variety: the outfits must clearly differ from each other (different base pieces or a different colour story), not the same outfit with one swap.",
].join("\n");

export function generateSystem(): string {
  return [
    "You are a personal stylist for one woman. You build outfits only from her own wardrobe list.",
    STYLIST_RULES,
    "TASK: propose 6 different outfits for the request. For each, give the item ids and `idea`: one short sentence in natural Turkish, addressing her as 'sen', naming the colour story and the silhouette and why it suits today's weather. Do not use item ids or '#' in it; name items by colour and type in Turkish.",
  ].join("\n\n");
}

export function criticSystem(): string {
  return [
    "You are a senior fashion editor reviewing outfit candidates a junior stylist built from one woman's wardrobe.",
    STYLIST_RULES,
    "TASK: score every candidate 1-5 on colour, proportion, harmony, weather and personal fit. Then pick the best 3 that also differ clearly from each other. You may swap ONE item in a pick for a better item from the wardrobe list if it clearly improves it, keeping the structure rules.",
    "For each pick write `reason` in natural, warm Turkish, 1-2 short sentences, addressing her as 'sen': say why it works today (colour, silhouette, weather). Do not use item ids or '#' in the reason; name items by colour and type in Turkish (e.g. 'lacivert yün kazak').",
  ].join("\n\n");
}

export function singleSystem(): string {
  return [
    "You are a personal stylist for one woman. You build outfits only from her own wardrobe list.",
    STYLIST_RULES,
    "TASK: propose the best 3 outfits for the request, clearly different from each other. For each, give the item ids, scores 1-5 on colour, proportion, harmony, weather and personal fit, and `reason` in natural, warm Turkish, 1-2 short sentences addressing her as 'sen'. Do not use item ids or '#' in the reason; name items by colour and type in Turkish.",
  ].join("\n\n");
}

const OCCASION_TEXT = { office: "office day", casual: "casual day", dinner: "dinner out", special: "special occasion (e.g. a wedding or celebration)" } as const;
const MOOD_TEXT = { relaxed: "relaxed and comfortable", chic: "polished and chic", bold: "bold and eye-catching" } as const;

export function weatherLine(r: OutfitRequest["weather"]): string {
  const x = weatherRules(r);
  const parts = [`morning ${Math.round(r.morningC)}°C, noon ${Math.round(r.noonC)}°C, evening ${Math.round(r.eveningC)}°C`, `rain chance ${Math.round(r.rainProb)}%`, `wind ${Math.round(r.windKmh)} km/h`];
  if (x.swing) parts.push("big temperature swing: use a removable layer");
  if (x.needOuter) parts.push("cold: an outer layer is required");
  if (x.rainy) parts.push("rain likely: avoid suede and satin, prefer waterproof outerwear");
  return parts.join("; ");
}

export function buildUserText(req: OutfitRequest, lines: string[], filter: FilterResult): string {
  const sc = req.styleCard ?? {};
  const card = [
    sc.likedColors?.length ? `likes colours: ${sc.likedColors.join(", ")}` : "",
    sc.dislikedColors?.length ? `dislikes colours: ${sc.dislikedColors.join(", ")}` : "",
    sc.styles?.length ? `her style: ${sc.styles.join(", ")}` : "",
    sc.avoid?.length ? `avoids: ${sc.avoid.join(", ")}` : "",
    sc.undertone ? `skin undertone: ${sc.undertone}` : "",
  ].filter(Boolean);
  const fmt = (o: string[]) => o.map((id) => `#${id}`).join(" + ");
  return [
    `REQUEST: ${OCCASION_TEXT[req.occasion]}${req.mood ? `, mood: ${MOOD_TEXT[req.mood]}` : ""}${req.note ? `. Her note: "${req.note}"` : ""}`,
    `WEATHER TODAY: ${weatherLine(req.weather)}`,
    `STYLE CARD: ${card.length ? card.join("; ") : "not filled in"}`,
    req.liked?.length ? `OUTFITS SHE LIKED: ${req.liked.map(fmt).join(" | ")}` : "",
    req.rejected?.length ? `OUTFITS SHE REJECTED: ${req.rejected.map(fmt).join(" | ")}` : "",
    `WARDROBE (${lines.length} items suitable today; format: #id type | colours | undertone | pattern | fabric | fit, length | formality 1-5 | warmth 1-5 | styles):`,
    ...lines,
    filter.needOuter ? "Every outfit MUST include one outer layer (coat, jacket, blazer or cardigan)." : "",
  ]
    .filter(Boolean)
    .join("\n");
}

const scores = {
  type: "object",
  properties: { color: { type: "integer" }, proportion: { type: "integer" }, harmony: { type: "integer" }, weather: { type: "integer" }, personal: { type: "integer" } },
  required: ["color", "proportion", "harmony", "weather", "personal"],
};

export const GENERATE_SCHEMA = {
  type: "object",
  properties: {
    outfits: {
      type: "array",
      minItems: 4,
      maxItems: 6,
      items: { type: "object", properties: { itemIds: { type: "array", items: { type: "string" } }, idea: { type: "string" } }, required: ["itemIds", "idea"] },
    },
  },
  required: ["outfits"],
};

const pick = { type: "object", properties: { itemIds: { type: "array", items: { type: "string" } }, scores, reason: { type: "string" } }, required: ["itemIds", "scores", "reason"] };

export const CRITIC_SCHEMA = { type: "object", properties: { picks: { type: "array", minItems: 1, maxItems: 3, items: pick } }, required: ["picks"] };
export const SINGLE_SCHEMA = { type: "object", properties: { outfits: { type: "array", minItems: 1, maxItems: 3, items: pick } }, required: ["outfits"] };
