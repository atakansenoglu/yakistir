// POST /api/tag — describe one wardrobe item from its photo (multipart field `image`).
// Called once when an item is added. The photo is not stored or logged; Gemini is asked not to store it (store=false).

import { ALLOWED_MIME, MAX_IMAGE_BYTES, checkAppKey, takeDailySlot } from "./guard.js";
import { ProviderError, THINKING_LEVELS, generateJson, type ThinkingLevel } from "./gemini.js";
import { TAG_SCHEMA, TAG_SYSTEM, normalizeTags, zoneOf } from "./wardrobe.js";
import { DEFAULT_TEXT_MODEL } from "./outfits.js";

export interface Env {
  GEMINI_API_KEY?: string;
  APP_SHARED_KEY?: string;
  GEMINI_TAG_MODEL?: string;
  GEMINI_TEXT_MODEL?: string;
  GEMINI_API_REVISION?: string;
  TAG_DAILY_LIMIT?: string;
}

export interface Deps {
  fetchImpl?: typeof fetch;
  now?: () => number;
  log?: (line: Record<string, unknown>) => void;
}

function json(status: number, body: unknown, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...extra } });
}
const err = (status: number, code: string, message: string) => json(status, { error: { code, message } });

export async function handleTag(request: Request, env: Env, deps: Deps = {}): Promise<Response> {
  const now = deps.now ?? Date.now;
  const log = deps.log ?? ((line) => console.log(JSON.stringify(line)));
  const started = now();

  if (request.method !== "POST") return err(405, "method", "Use POST");
  if (!env.GEMINI_API_KEY || !env.APP_SHARED_KEY) return err(500, "config", "Server is not configured");
  if (!checkAppKey(request.headers.get("x-app-key"), env.APP_SHARED_KEY)) return err(401, "unauthorized", "Missing or wrong app key");

  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return err(400, "bad_request", "Send multipart/form-data");
  }
  const file = form.get("image");
  if (!(file instanceof Blob)) return err(400, "bad_request", "image is missing");
  const mimeType = file.type || "image/jpeg";
  if (!ALLOWED_MIME.has(mimeType)) return err(400, "bad_request", "image must be JPEG, PNG, WebP or HEIC");
  if (file.size > MAX_IMAGE_BYTES) return err(400, "bad_request", "image is larger than 2 MB; downscale first");
  const rawNote = form.get("note");
  const note = typeof rawNote === "string" ? rawNote.replace(/[\r\n"]+/g, " ").trim().slice(0, 80) : "";

  const limit = Number(env.TAG_DAILY_LIMIT ?? "300");
  if (!takeDailySlot(Number.isFinite(limit) && limit > 0 ? limit : 300, new Date(), "tag")) {
    return err(429, "daily_limit", "Daily tagging limit reached");
  }

  const modelField = form.get("model");
  const model = typeof modelField === "string" && /^gemini-[a-z0-9.\-]+$/.test(modelField) ? modelField : env.GEMINI_TAG_MODEL || env.GEMINI_TEXT_MODEL || DEFAULT_TEXT_MODEL;
  const thinkingRaw = String(form.get("thinkingLevel") ?? "");
  const thinkingLevel = (THINKING_LEVELS as readonly string[]).includes(thinkingRaw) ? (thinkingRaw as ThinkingLevel) : undefined;

  try {
    const out = await generateJson({
      apiKey: env.GEMINI_API_KEY,
      model,
      system: TAG_SYSTEM,
      text: `Describe this garment.${note ? ` Owner's hint: "${note}".` : ""}`,
      images: [{ mimeType, data: new Uint8Array(await file.arrayBuffer()) }],
      schema: TAG_SCHEMA,
      thinkingLevel,
      apiRevision: env.GEMINI_API_REVISION || "2026-05-20",
      signal: AbortSignal.timeout(25_000),
      fetchImpl: deps.fetchImpl,
    });
    const tags = normalizeTags(out.data);
    if (!tags) throw new ProviderError("The model returned an unknown garment type", "upstream");
    const ms = now() - started;
    log({ event: "tag", ok: true, ms, model, type: tags.type, usage: out.usage });
    return json(200, { tags: { ...tags, zone: zoneOf(tags) }, model, usage: out.usage }, { "X-Duration-Ms": String(ms) });
  } catch (e) {
    const ms = now() - started;
    if (e instanceof ProviderError) {
      log({ event: "tag", ok: false, ms, model, code: e.code, status: e.status });
      const status = e.code === "timeout" ? 504 : e.code === "quota" ? 503 : e.code === "blocked" ? 422 : 502;
      return err(status, e.code, e.message);
    }
    log({ event: "tag", ok: false, ms, model, code: "internal" });
    return err(500, "internal", "Unexpected error");
  }
}
