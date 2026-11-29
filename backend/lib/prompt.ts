// Builds the try-on instruction sent to the image model.
// The prompt lives on the backend so it can change without a new iOS build.

export const CATEGORIES = ["top", "bottom", "dress"] as const;
export type Category = (typeof CATEGORIES)[number];

export const BODY_TYPES = ["slim", "average", "curvy", "athletic", "plus"] as const;
export type BodyType = (typeof BODY_TYPES)[number];

export const SKIN_TONES = ["very-light", "light", "medium", "tan", "brown", "dark"] as const;
export type SkinTone = (typeof SKIN_TONES)[number];

export interface Measurements {
  heightCm?: number;
  weightKg?: number;
  bustCm?: number;
  waistCm?: number;
  hipCm?: number;
}

export interface PromptInput {
  category: Category;
  measurements: Measurements;
  bodyType?: BodyType;
  skinTone?: SkinTone;
}

const CATEGORY_TEXT: Record<Category, string> = {
  top: "the top (upper-body garment)",
  bottom: "the bottom (trousers, skirt or shorts)",
  dress: "the dress",
};

const CATEGORY_KEEP: Record<Category, string> = {
  top: "Keep her own bottom garment and shoes from image 1. If the new top is open or layered (a jacket, cardigan or open shirt), the clothing underneath must be her own top from image 1, not anything worn under it in image 2.",
  bottom: "Keep her own top, outerwear and shoes from image 1.",
  dress: "Replace her top and bottom with the dress; keep her own shoes and outerwear from image 1 unless the dress clearly covers them.",
};

export function describeBody(input: PromptInput): string {
  const m = input.measurements;
  const parts: string[] = [];
  if (m.heightCm) parts.push(`height ${m.heightCm} cm`);
  if (m.weightKg) parts.push(`weight ${m.weightKg} kg`);
  if (m.bustCm) parts.push(`bust ${m.bustCm} cm`);
  if (m.waistCm) parts.push(`waist ${m.waistCm} cm`);
  if (m.hipCm) parts.push(`hips ${m.hipCm} cm`);
  if (input.bodyType) parts.push(`body type ${input.bodyType}`);
  if (input.skinTone) parts.push(`skin tone ${input.skinTone.replace("-", " ")}`);
  return parts.length ? parts.join(", ") : "not provided";
}

export const DEFAULT_TEMPLATE = [
  "You are a virtual fitting room.",
  "Image 1 is a full-body photo of a woman. Image 2 is a product image of {{garment}}, possibly a cropped online-store screenshot.",
  "Create a single realistic photo of the woman from image 1 wearing {{garment}} from image 2.",
  "Rules:",
  "- Keep her face, hair, skin tone, body shape and pose exactly as in image 1. Her face must stay clearly recognizable.",
  "- Keep the background and lighting of image 1.",
  "- Transfer ONLY that one garment from image 2. Do not copy anything else shown in image 2: no inner T-shirts or shirts worn under it, no other clothing, scarves, belts, bags, jewellery, shoes or accessories, and not the model's body, hair or pose.",
  "- Copy that garment's colour, pattern, fabric, cut, length and details faithfully. Ignore any text, prices or store UI in image 2.",
  "- Fit the garment naturally to her body with realistic folds and shadows. Body details: {{body}}.",
  "- {{keep}} Everything she wears other than the new garment stays exactly as in image 1.",
  "- Show the full body, head to feet, same framing as image 1. No text, watermark or borders.",
].join("\n");

export function buildPrompt(input: PromptInput, template: string = DEFAULT_TEMPLATE): string {
  return template
    .replaceAll("{{garment}}", CATEGORY_TEXT[input.category])
    .replaceAll("{{body}}", describeBody(input))
    .replaceAll("{{keep}}", CATEGORY_KEEP[input.category]);
}
