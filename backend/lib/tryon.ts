// Request handling for POST /api/tryon, kept free of Vercel specifics so it can be tested.
// Privacy: images and measurements are never logged or stored; only timing and error codes are.

import { ALLOWED_MIME, MAX_IMAGE_BYTES, checkAppKey, takeDailySlot } from "./guard.js";
import { usdToTry } from "./rate.js";
import { ProviderError, THINKING_LEVELS, generateTryOn, type ImageInput, type ThinkingLevel } from "./gemini.js";
import {
  BODY_TYPES,
  CATEGORIES,
  GARMENT_TYPES,
  GARMENT_TYPE_INFO,
  SKIN_TONES,
  buildPrompt,
  type BodyType,
  type Category,
  type GarmentType,
  type Measurements,
  type SkinTone,
} from "./prompt.js";

export interface Env {
  GEMINI_API_KEY?: string;
  APP_SHARED_KEY?: string;
  GEMINI_MODEL?: string;
  GEMINI_API_REVISION?: string;
  DAILY_LIMIT?: string;
  GEMINI_THINKING_LEVEL?: string;
  USD_TRY_RATE?: string;
}

export interface Deps {
  fetchImpl?: typeof fetch;
  rateFetch?: typeof fetch;
  now?: () => number;
  log?: (line: Record<string, unknown>) => void;
}

const DEFAULT_MODEL = "gemini-nano-banana-2.1";
const DEFAULT_API_REVISION = "2026-05-20";
const MODEL_TIMEOUT_MS = 55_000;

function json(status: number, code: string, message: string): Response {
  return new Response(JSON.stringify({ error: { code, message } }), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function num(form: FormData, key: string, min: number, max: number): number | undefined | "invalid" {
  const raw = form.get(key);
  if (raw === null || raw === "") return undefined;
  const v = Number(raw);
  if (!Number.isFinite(v) || v < min || v > max) return "invalid";
  return Math.round(v);
}

function oneOf<T extends string>(form: FormData, key: string, allowed: readonly T[]): T | undefined | "invalid" {
  const raw = form.get(key);
  if (raw === null || raw === "") return undefined;
  return (allowed as readonly string[]).includes(String(raw)) ? (raw as T) : "invalid";
}

async function readImage(form: FormData, key: string): Promise<ImageInput | string> {
  const file = form.get(key);
  if (!(file instanceof Blob)) return `${key} is missing`;
  const type = file.type || "image/jpeg";
  if (!ALLOWED_MIME.has(type)) return `${key} must be JPEG, PNG, WebP or HEIC`;
  if (file.size > MAX_IMAGE_BYTES) return `${key} is larger than 2 MB; downscale to about 1024 px first`;
  return { mimeType: type, data: new Uint8Array(await file.arrayBuffer()) };
}

export async function handleTryOn(request: Request, env: Env, deps: Deps = {}): Promise<Response> {
  const now = deps.now ?? Date.now;
  const log = deps.log ?? ((line) => console.log(JSON.stringify(line)));
  const started = now();

  if (request.method !== "POST") return json(405, "method", "Use POST");
  if (!env.GEMINI_API_KEY || !env.APP_SHARED_KEY) return json(500, "config", "Server is not configured");
  if (!checkAppKey(request.headers.get("x-app-key"), env.APP_SHARED_KEY)) {
    return json(401, "unauthorized", "Missing or wrong app key");
  }

  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return json(400, "bad_request", "Send multipart/form-data");
  }

  const garmentType = oneOf<GarmentType>(form, "garmentType", GARMENT_TYPES);
  if (garmentType === "invalid") return json(400, "bad_request", `garmentType must be one of ${GARMENT_TYPES.join(", ")}`);
  const category = garmentType ? GARMENT_TYPE_INFO[garmentType].category : oneOf(form, "category", CATEGORIES);
  if (!category || category === "invalid") return json(400, "bad_request", "send garmentType, or category top, bottom or dress");

  const rawNote = form.get("garmentNote");
  const garmentNote = typeof rawNote === "string" ? rawNote.replace(/[\r\n"]+/g, " ").replace(/\s+/g, " ").trim().slice(0, 80) : "";

  const measurements: Measurements = {};
  const ranges: [keyof Measurements, number, number][] = [
    ["heightCm", 120, 220],
    ["weightKg", 30, 200],
    ["bustCm", 50, 180],
    ["waistCm", 40, 180],
    ["hipCm", 50, 200],
  ];
  for (const [key, min, max] of ranges) {
    const v = num(form, key, min, max);
    if (v === "invalid") return json(400, "bad_request", `${key} must be between ${min} and ${max}`);
    if (v !== undefined) measurements[key] = v;
  }

  const bodyType = oneOf<BodyType>(form, "bodyType", BODY_TYPES);
  if (bodyType === "invalid") return json(400, "bad_request", "unknown bodyType");
  const skinTone = oneOf<SkinTone>(form, "skinTone", SKIN_TONES);
  if (skinTone === "invalid") return json(400, "bad_request", "unknown skinTone");

  const person = await readImage(form, "person");
  if (typeof person === "string") return json(400, "bad_request", person);
  const garment = await readImage(form, "garment");
  if (typeof garment === "string") return json(400, "bad_request", garment);

  const limit = Number(env.DAILY_LIMIT ?? "60");
  if (!takeDailySlot(Number.isFinite(limit) && limit > 0 ? limit : 60)) {
    return json(429, "daily_limit", "Daily try-on limit reached");
  }

  // Developer-only overrides used by the /lab page.
  const template = form.get("promptTemplate");
  const aspectRatio = form.get("aspectRatio");
  const thinkingRaw = form.get("thinkingLevel") || env.GEMINI_THINKING_LEVEL || "";
  const thinkingLevel = (THINKING_LEVELS as readonly string[]).includes(String(thinkingRaw))
    ? (thinkingRaw as ThinkingLevel)
    : undefined;
  const prompt = buildPrompt(
    { category: category as Category, garmentType, garmentNote: garmentNote || undefined, measurements, bodyType, skinTone },
    typeof template === "string" && template.trim() ? template : undefined,
  );
  const model = env.GEMINI_MODEL || DEFAULT_MODEL;

  try {
    const image = await generateTryOn({
      apiKey: env.GEMINI_API_KEY,
      model,
      prompt,
      person,
      garment,
      aspectRatio: typeof aspectRatio === "string" && /^\d+:\d+$/.test(aspectRatio) ? aspectRatio : undefined,
      thinkingLevel,
      apiRevision: env.GEMINI_API_REVISION || DEFAULT_API_REVISION,
      signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
      fetchImpl: deps.fetchImpl,
    });
    if (image.usage) {
      const rate = await usdToTry(env.USD_TRY_RATE, deps.rateFetch);
      if (rate) {
        image.usage.usdTryRate = Math.round(rate * 100) / 100;
        image.usage.estimatedTry = Math.round(image.usage.estimatedUsd * rate * 100) / 100;
      }
    }
    const ms = now() - started;
    log({ event: "tryon", ok: true, ms, model, category, garmentType, thinkingLevel, usage: image.usage });
    return new Response(new Blob([Buffer.from(image.data)]), {
      status: 200,
      headers: {
        "Content-Type": image.mimeType,
        "Cache-Control": "no-store",
        "X-Duration-Ms": String(ms),
        "X-Model": model,
        "X-Thinking-Level": thinkingLevel ?? "default",
        ...(image.usage ? { "X-Usage": JSON.stringify(image.usage) } : {}),
      },
    });
  } catch (err) {
    const ms = now() - started;
    if (err instanceof ProviderError) {
      log({ event: "tryon", ok: false, ms, model, category, code: err.code, status: err.status });
      const status = err.code === "blocked" ? 422 : err.code === "timeout" ? 504 : err.code === "quota" ? 503 : 502;
      return json(status, err.code, err.message);
    }
    log({ event: "tryon", ok: false, ms, model, category, code: "internal" });
    return json(500, "internal", "Unexpected error");
  }
}
