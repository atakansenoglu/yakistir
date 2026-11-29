// POST /api/outfits — weather-aware outfit suggestions from the user's wardrobe.
// Only text goes to the model: item tags + ids, a weather summary and the style card. No photos.
// Nothing is stored or logged except timing, counts and error codes.

import { checkAppKey, takeDailySlot } from "./guard.js";
import { ProviderError, THINKING_LEVELS, generateJson, type ThinkingLevel, type TokenUsage } from "./gemini.js";
import { itemLine, normalizeTags, zoneOf, type WardrobeItem, type Zone } from "./wardrobe.js";
import { OUTFIT_PROMPT_VERSION, criticSystem, generateSystem, buildUserText, CRITIC_SCHEMA, GENERATE_SCHEMA, SINGLE_SCHEMA, singleSystem } from "./outfit-prompt.js";

export interface Weather {
  morningC: number;
  noonC: number;
  eveningC: number;
  rainProb: number; // 0..100
  windKmh: number;
}

export const OCCASIONS = ["office", "casual", "dinner", "special"] as const;
export type Occasion = (typeof OCCASIONS)[number];
export const MOODS = ["relaxed", "chic", "bold"] as const;
export type Mood = (typeof MOODS)[number];

export interface StyleCard {
  likedColors?: string[];
  dislikedColors?: string[];
  styles?: string[];
  avoid?: string[]; // cuts or items she avoids, free words ("cropped", "skinny trousers")
  undertone?: "warm" | "cool" | "neutral";
}

export interface OutfitRequest {
  items: WardrobeItem[];
  weather: Weather;
  occasion: Occasion;
  mood?: Mood;
  note?: string;
  styleCard?: StyleCard;
  liked?: string[][];
  rejected?: string[][];
}

export interface Outfit {
  itemIds: string[];
  reason: string;
  scores?: Record<string, number>;
}

export interface Env {
  GEMINI_API_KEY?: string;
  APP_SHARED_KEY?: string;
  GEMINI_TEXT_MODEL?: string;
  GEMINI_CRITIC_MODEL?: string;
  GEMINI_API_REVISION?: string;
  OUTFIT_DAILY_LIMIT?: string;
  OUTFIT_THINKING_LEVEL?: string;
}

export interface Deps {
  fetchImpl?: typeof fetch;
  now?: () => number;
  log?: (line: Record<string, unknown>) => void;
}

export const DEFAULT_TEXT_MODEL = "gemini-3.8-flash";
const DEFAULT_API_REVISION = "2026-05-20";
const MAX_ITEMS = 400;

// ---------- Rule filter (deterministic; the model never sees what it drops) ----------

export interface FilterResult {
  kept: WardrobeItem[];
  needOuter: boolean;
  rainy: boolean;
  dropped: number;
}

export function weatherRules(w: Weather) {
  const minC = Math.min(w.morningC, w.noonC, w.eveningC);
  const maxC = Math.max(w.morningC, w.noonC, w.eveningC);
  return { minC, maxC, needOuter: minC < 8, cold: minC < 12, hot: maxC >= 26, rainy: w.rainProb >= 50, swing: maxC - minC >= 6 };
}

export function prefilter(items: WardrobeItem[], w: Weather, occasion: Occasion): FilterResult {
  const r = weatherRules(w);
  const minFormality = occasion === "office" ? 2 : occasion === "special" ? 3 : occasion === "dinner" ? 2 : 1;
  const kept = items.filter((i) => {
    if (r.cold && i.type === "shorts") return false;
    if (r.cold && zoneOf(i) === "onepiece" && i.warmth <= 1) return false;
    if (r.hot && zoneOf(i) !== "outer" && i.warmth >= (r.maxC >= 30 ? 3 : 4)) return false;
    if (r.hot && zoneOf(i) === "outer" && i.warmth >= 3) return false;
    if (i.formality < minFormality) return false;
    if (occasion === "office" && i.type === "shorts") return false;
    return true;
  });
  return { kept, needOuter: r.needOuter, rainy: r.rainy, dropped: items.length - kept.length };
}

// An outfit is: (one top + one bottom) or (one one-piece), plus at most one outer layer.
// When it is cold an outer layer is required.
export function checkOutfit(ids: string[], byId: Map<string, WardrobeItem>, needOuter: boolean): string | null {
  if (new Set(ids).size !== ids.length) return "duplicate item";
  const zones: Record<Zone, number> = { outer: 0, top: 0, bottom: 0, onepiece: 0 };
  for (const id of ids) {
    const item = byId.get(id);
    if (!item) return `unknown item ${id}`;
    zones[zoneOf(item)]++;
  }
  if (zones.outer > 1 || zones.top > 1 || zones.bottom > 1 || zones.onepiece > 1) return "two items in one zone";
  const separates = zones.top === 1 && zones.bottom === 1 && zones.onepiece === 0;
  const onepiece = zones.onepiece === 1 && zones.top === 0 && zones.bottom === 0;
  if (!separates && !onepiece) return "needs top + bottom or a one-piece";
  if (needOuter && zones.outer === 0) return "outer layer required in this weather";
  return null;
}

// ---------- Request parsing ----------

const clean = (v: unknown, max: number) => String(v ?? "").replace(/[\r\n"]+/g, " ").replace(/\s+/g, " ").trim().slice(0, max);
const words = (v: unknown, maxN: number) => (Array.isArray(v) ? v.map((x) => clean(x, 30)).filter(Boolean).slice(0, maxN) : []);
const idList = (v: unknown) => (Array.isArray(v) ? v.map((x) => clean(x, 16)).filter(Boolean).slice(0, 4) : []);

export function parseRequest(body: any): OutfitRequest | string {
  if (!body || typeof body !== "object") return "send a JSON object";
  if (!Array.isArray(body.items) || body.items.length === 0) return "items must be a non-empty array";
  if (body.items.length > MAX_ITEMS) return `at most ${MAX_ITEMS} items`;
  const items: WardrobeItem[] = [];
  for (const raw of body.items) {
    const id = clean(raw?.id, 16);
    if (!/^[A-Za-z0-9_-]+$/.test(id)) return "every item needs an id of letters, digits, _ or -";
    const tags = normalizeTags(raw);
    if (!tags) return `item ${id} has an unknown type`;
    const worn = Number(raw.wornDaysAgo);
    items.push({ id, ...tags, ...(Number.isFinite(worn) && worn >= 0 ? { wornDaysAgo: Math.round(worn) } : {}) });
  }
  if (new Set(items.map((i) => i.id)).size !== items.length) return "item ids must be unique";

  const w = body.weather ?? {};
  const t = (v: unknown) => Number(v);
  const weather: Weather = { morningC: t(w.morningC), noonC: t(w.noonC), eveningC: t(w.eveningC), rainProb: t(w.rainProb ?? 0), windKmh: t(w.windKmh ?? 0) };
  for (const [k, v] of Object.entries(weather)) if (!Number.isFinite(v) || v < -40 || v > 150) return `weather.${k} is missing or out of range`;

  if (!(OCCASIONS as readonly string[]).includes(body.occasion)) return `occasion must be one of ${OCCASIONS.join(", ")}`;
  if (body.mood !== undefined && !(MOODS as readonly string[]).includes(body.mood)) return `mood must be one of ${MOODS.join(", ")}`;

  const sc = body.styleCard ?? {};
  const styleCard: StyleCard = {
    likedColors: words(sc.likedColors, 8),
    dislikedColors: words(sc.dislikedColors, 8),
    styles: words(sc.styles, 3),
    avoid: words(sc.avoid, 8),
    ...(["warm", "cool", "neutral"].includes(sc.undertone) ? { undertone: sc.undertone } : {}),
  };
  const outfitsOf = (v: unknown) => (Array.isArray(v) ? v.slice(0, 5).map(idList).filter((x) => x.length) : []);
  return {
    items,
    weather,
    occasion: body.occasion,
    mood: body.mood,
    note: clean(body.note, 120) || undefined,
    styleCard,
    liked: outfitsOf(body.liked),
    rejected: outfitsOf(body.rejected),
  };
}

function json(status: number, body: unknown, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...extra } });
}
const err = (status: number, code: string, message: string) => json(status, { error: { code, message } });

function addUsage(a: TokenUsage | undefined, b: TokenUsage | undefined): TokenUsage | undefined {
  if (!a) return b;
  if (!b) return a;
  return {
    inputTokens: a.inputTokens + b.inputTokens,
    outputTokens: a.outputTokens + b.outputTokens,
    thoughtTokens: a.thoughtTokens + b.thoughtTokens,
    totalTokens: a.totalTokens + b.totalTokens,
  };
}

// ---------- Handler ----------

export async function handleOutfits(request: Request, env: Env, deps: Deps = {}): Promise<Response> {
  const now = deps.now ?? Date.now;
  const log = deps.log ?? ((line) => console.log(JSON.stringify(line)));
  const started = now();

  if (request.method !== "POST") return err(405, "method", "Use POST");
  if (!env.GEMINI_API_KEY || !env.APP_SHARED_KEY) return err(500, "config", "Server is not configured");
  if (!checkAppKey(request.headers.get("x-app-key"), env.APP_SHARED_KEY)) return err(401, "unauthorized", "Missing or wrong app key");

  let body: any;
  try {
    body = await request.json();
  } catch {
    return err(400, "bad_request", "Send JSON");
  }
  const parsed = parseRequest(body);
  if (typeof parsed === "string") return err(400, "bad_request", parsed);
  const req = parsed;

  const filter = prefilter(req.items, req.weather, req.occasion);
  const byId = new Map(filter.kept.map((i) => [i.id, i]));
  const hasBase = filter.kept.some((i) => zoneOf(i) === "onepiece") || (filter.kept.some((i) => zoneOf(i) === "top") && filter.kept.some((i) => zoneOf(i) === "bottom"));
  if (!hasBase || (filter.needOuter && !filter.kept.some((i) => zoneOf(i) === "outer"))) {
    return err(422, "not_enough_items", "Not enough suitable items for this weather and occasion");
  }

  const limit = Number(env.OUTFIT_DAILY_LIMIT ?? "100");
  if (!takeDailySlot(Number.isFinite(limit) && limit > 0 ? limit : 100, new Date(), "outfits")) {
    return err(429, "daily_limit", "Daily suggestion limit reached");
  }

  // Developer-only overrides used by /lab/outfits.
  const modelOk = (m: unknown) => typeof m === "string" && /^gemini-[a-z0-9.\-]+$/.test(m);
  const model = modelOk(body.model) ? body.model : env.GEMINI_TEXT_MODEL || DEFAULT_TEXT_MODEL;
  const criticModel = modelOk(body.criticModel) ? body.criticModel : env.GEMINI_CRITIC_MODEL || model;
  const mode: "critic" | "single" = body.mode === "single" ? "single" : "critic";
  // Default thinking is low: higher levels took longer than the time budget in the first live test.
  const thinkingRaw = body.thinkingLevel || env.OUTFIT_THINKING_LEVEL || "low";
  const thinkingLevel = (THINKING_LEVELS as readonly string[]).includes(thinkingRaw) ? (thinkingRaw as ThinkingLevel) : undefined;
  // Whole request must finish inside the 60 s function limit.
  const deadline = started + 56_000;
  const left = (reserve = 0) => Math.max(1_000, deadline - now() - reserve);

  const common = {
    apiKey: env.GEMINI_API_KEY,
    apiRevision: env.GEMINI_API_REVISION || DEFAULT_API_REVISION,
    fetchImpl: deps.fetchImpl,
    thinkingLevel,
  };
  const userText = buildUserText(req, filter.kept.map(itemLine), filter);
  let usage: TokenUsage | undefined;
  const warnings: string[] = [];

  try {
    let outfits: Outfit[];
    let candidates = 0;
    if (mode === "single") {
      const one = await generateJson<{ outfits: Outfit[] }>({ ...common, model, system: singleSystem(), text: userText, schema: SINGLE_SCHEMA, signal: AbortSignal.timeout(left()) });
      usage = one.usage;
      outfits = Array.isArray(one.data?.outfits) ? one.data.outfits : [];
      candidates = outfits.length;
    } else {
      const gen = await generateJson<{ outfits: { itemIds: string[]; idea: string }[] }>({ ...common, model, system: generateSystem(), text: userText, schema: GENERATE_SCHEMA, signal: AbortSignal.timeout(left(12_000)) });
      usage = gen.usage;
      const cands = (Array.isArray(gen.data?.outfits) ? gen.data.outfits : []).filter((o) => Array.isArray(o?.itemIds));
      const valid = cands.filter((o) => {
        const why = checkOutfit(o.itemIds.map(String), byId, filter.needOuter);
        if (why) warnings.push(`candidate dropped: ${why}`);
        return !why;
      });
      candidates = valid.length;
      if (valid.length === 0) throw new ProviderError("The model produced no valid outfit", "upstream");
      const list = valid.map((o, n) => `Candidate ${n + 1}: ${o.itemIds.map((id) => `#${id}`).join(" + ")} — ${clean(o.idea, 160)}`).join("\n");
      try {
        const crit = await generateJson<{ picks: Outfit[] }>({
          ...common,
          model: criticModel,
          system: criticSystem(),
          text: `${userText}\n\nCANDIDATE OUTFITS\n${list}`,
          schema: CRITIC_SCHEMA,
          signal: AbortSignal.timeout(left()),
        });
        usage = addUsage(usage, crit.usage);
        outfits = Array.isArray(crit.data?.picks) ? crit.data.picks : [];
      } catch (e) {
        // The critic is a refinement: if it fails or runs out of time, return the first valid candidates.
        if (!(e instanceof ProviderError) || e.code === "quota") throw e;
        warnings.push(`critic skipped: ${e.code}`);
        outfits = valid.map((o) => ({ itemIds: o.itemIds.map(String), reason: o.idea }));
      }
    }

    const seen = new Set<string>();
    const final: Outfit[] = [];
    for (const o of outfits) {
      const ids = Array.isArray(o?.itemIds) ? o.itemIds.map((x) => String(x).replace(/^#/, "")) : [];
      const why = checkOutfit(ids, byId, filter.needOuter);
      const key = [...ids].sort().join(",");
      if (why) {
        warnings.push(`pick dropped: ${why}`);
        continue;
      }
      if (seen.has(key)) continue;
      seen.add(key);
      final.push({ itemIds: ids, reason: clean(o.reason, 400), ...(o.scores && typeof o.scores === "object" ? { scores: o.scores } : {}) });
      if (final.length === 3) break;
    }
    if (final.length === 0) throw new ProviderError("No valid outfit after checks", "upstream");

    const ms = now() - started;
    log({ event: "outfits", ok: true, ms, model, thinkingLevel, criticModel: mode === "critic" ? criticModel : undefined, mode, items: req.items.length, kept: filter.kept.length, candidates, returned: final.length, usage });
    return json(200, { outfits: final, promptVersion: OUTFIT_PROMPT_VERSION, model, mode, thinkingLevel, kept: filter.kept.length, dropped: filter.dropped, candidates, warnings, usage }, { "X-Duration-Ms": String(ms) });
  } catch (e) {
    const ms = now() - started;
    if (e instanceof ProviderError) {
      log({ event: "outfits", ok: false, ms, model, code: e.code, status: e.status });
      const status = e.code === "timeout" ? 504 : e.code === "quota" ? 503 : e.code === "blocked" ? 422 : 502;
      return err(status, e.code, e.message);
    }
    log({ event: "outfits", ok: false, ms, model, code: "internal" });
    return err(500, "internal", "Unexpected error");
  }
}
