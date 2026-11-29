// Thin client for the Gemini Interactions API (Nano Banana image models).
// Uses plain fetch so there is no SDK version to keep in sync.

export interface ImageInput {
  mimeType: string;
  data: Uint8Array;
}

export interface GenerateOptions {
  apiKey: string;
  model: string;
  prompt: string;
  person: ImageInput;
  garment: ImageInput;
  aspectRatio?: string;
  thinkingLevel?: ThinkingLevel;
  imageSize?: "1K" | "2K" | "4K";
  apiRevision?: string;
  signal?: AbortSignal;
  fetchImpl?: typeof fetch;
}

export interface GeneratedImage {
  mimeType: string;
  data: Uint8Array;
}

export const THINKING_LEVELS = ["minimal", "low", "medium", "high"] as const;
export type ThinkingLevel = (typeof THINKING_LEVELS)[number];

export interface Usage {
  inputTokens: number;
  outputTokens: number;
  thoughtTokens: number;
  imageOutputTokens: number;
  totalTokens: number;
  estimatedUsd: number;
  estimatedTry?: number;
  usdTryRate?: number;
}

export interface TryOnResult extends GeneratedImage {
  usage?: Usage;
}

// Standard paid-tier prices for gemini-nano-banana-2.1 per 1M tokens (ai.google.dev, read 2026-11-28).
const USD_PER_M = { input: 1.5, textOut: 7.5, imageOut: 30 };

export function readUsage(body: any): Usage | undefined {
  const u = body?.usage;
  if (!u || typeof u !== "object") return undefined;
  const n = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
  const byModality = Array.isArray(u.output_tokens_by_modality) ? u.output_tokens_by_modality : [];
  const imageOut = n(byModality.find((m: any) => m?.modality === "image")?.tokens);
  const inputTokens = n(u.total_input_tokens);
  const outputTokens = n(u.total_output_tokens);
  const thoughtTokens = n(u.total_thought_tokens);
  const estimatedUsd =
    (inputTokens * USD_PER_M.input +
      imageOut * USD_PER_M.imageOut +
      Math.max(0, outputTokens - imageOut) * USD_PER_M.textOut +
      thoughtTokens * USD_PER_M.textOut) /
    1e6;
  return {
    inputTokens,
    outputTokens,
    thoughtTokens,
    imageOutputTokens: imageOut,
    totalTokens: n(u.total_tokens),
    estimatedUsd: Math.round(estimatedUsd * 10000) / 10000,
  };
}

export class ProviderError extends Error {
  constructor(
    message: string,
    readonly code: "blocked" | "no_image" | "upstream" | "timeout" | "quota",
    readonly status?: number,
  ) {
    super(message);
  }
}

const ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/interactions";

function toBase64(bytes: Uint8Array): string {
  return Buffer.from(bytes).toString("base64");
}

// The response shape is read defensively: search the whole body for the first
// object that carries base64 image data (output_image, outputs[], nested content parts,
// generateContent-style inlineData).
function asImage(o: any): GeneratedImage | null {
  if (!o || typeof o !== "object") return null;
  const inline = o.inlineData ?? o.inline_data;
  if (inline && typeof inline.data === "string" && inline.data.length > 0) {
    return { mimeType: inline.mimeType ?? inline.mime_type ?? "image/png", data: new Uint8Array(Buffer.from(inline.data, "base64")) };
  }
  const mime: unknown = o.mime_type ?? o.mimeType;
  const looksImage = o.type === "image" || (typeof mime === "string" && mime.startsWith("image/"));
  if (looksImage && typeof o.data === "string" && o.data.length > 0) {
    return { mimeType: typeof mime === "string" ? mime : "image/png", data: new Uint8Array(Buffer.from(o.data, "base64")) };
  }
  return null;
}

export function extractImage(body: any, depth = 0): GeneratedImage | null {
  if (!body || typeof body !== "object" || depth > 8) return null;
  if (body.output_image && typeof body.output_image.data === "string") {
    const o = body.output_image;
    return { mimeType: o.mime_type ?? o.mimeType ?? "image/png", data: new Uint8Array(Buffer.from(o.data, "base64")) };
  }
  const direct = asImage(body);
  if (direct) return direct;
  for (const v of Array.isArray(body) ? body : Object.values(body)) {
    const found = extractImage(v, depth + 1);
    if (found) return found;
  }
  return null;
}

// Structure of a response with long strings replaced by their length, for debugging
// without copying image data or text into logs.
export function describeShape(v: any, depth = 0): any {
  if (depth > 6) return "…";
  if (typeof v === "string") return v.length > 80 ? `<${v.length} chars>` : v;
  if (Array.isArray(v)) return v.slice(0, 5).map((x) => describeShape(x, depth + 1));
  if (v && typeof v === "object") {
    const out: Record<string, unknown> = {};
    for (const [k, x] of Object.entries(v)) out[k] = describeShape(x, depth + 1);
    return out;
  }
  return v;
}

export async function generateTryOn(opts: GenerateOptions): Promise<TryOnResult> {
  const doFetch = opts.fetchImpl ?? fetch;
  const responseFormat: Record<string, string> = { type: "image", image_size: opts.imageSize ?? "1K" };
  if (opts.aspectRatio) responseFormat.aspect_ratio = opts.aspectRatio;

  const payload = {
    model: opts.model,
    input: [
      { type: "text", text: opts.prompt },
      { type: "image", mime_type: opts.person.mimeType, data: toBase64(opts.person.data) },
      { type: "image", mime_type: opts.garment.mimeType, data: toBase64(opts.garment.data) },
    ],
    response_format: responseFormat,
    ...(opts.thinkingLevel ? { generation_config: { thinking_level: opts.thinkingLevel } } : {}),
  };

  let res: Response;
  try {
    res = await doFetch(ENDPOINT, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": opts.apiKey,
        ...(opts.apiRevision ? { "Api-Revision": opts.apiRevision } : {}),
      },
      body: JSON.stringify(payload),
      signal: opts.signal,
    });
  } catch (err) {
    if ((err as Error).name === "TimeoutError" || (err as Error).name === "AbortError") {
      throw new ProviderError("Model did not answer in time", "timeout");
    }
    throw new ProviderError("Could not reach the model", "upstream");
  }

  const text = await res.text();
  let body: any = null;
  try {
    body = JSON.parse(text);
  } catch {
    // keep body null
  }

  if (!res.ok) {
    // Only the provider's own message is kept; it never contains our images.
    const msg = body?.error?.message ?? `HTTP ${res.status}`;
    if (res.status === 429 || /rate limit|quota/i.test(msg)) throw new ProviderError(msg, "quota", res.status);
    const blocked = /safety|blocked|policy/i.test(msg);
    throw new ProviderError(msg, blocked ? "blocked" : "upstream", res.status);
  }

  const image = extractImage(body);
  if (!image) {
    const reason = body?.status_reason ?? body?.finish_reason ?? "";
    const blocked = /safety|blocked|policy/i.test(String(reason));
    throw new ProviderError(
      (blocked ? "The model declined this image" : "The model returned no image") +
        ` | response: ${JSON.stringify(describeShape(body)).slice(0, 1500)}`,
      blocked ? "blocked" : "no_image",
    );
  }
  return { ...image, usage: readUsage(body) };
}

// ---------- Text / JSON calls (wardrobe tagging and outfit suggestions) ----------

export interface JsonCallOptions {
  apiKey: string;
  model: string;
  system: string;
  text: string;
  images?: ImageInput[];
  schema: Record<string, unknown>;
  thinkingLevel?: ThinkingLevel;
  apiRevision?: string;
  signal?: AbortSignal;
  fetchImpl?: typeof fetch;
}

export interface TokenUsage {
  inputTokens: number;
  outputTokens: number;
  thoughtTokens: number;
  totalTokens: number;
}

export function readTokenUsage(body: any): TokenUsage | undefined {
  const u = body?.usage;
  if (!u || typeof u !== "object") return undefined;
  const n = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
  return {
    inputTokens: n(u.total_input_tokens),
    outputTokens: n(u.total_output_tokens),
    thoughtTokens: n(u.total_thought_tokens),
    totalTokens: n(u.total_tokens),
  };
}

// Finds the model's text answer: `output_text` if present, otherwise the last
// text item anywhere in the body (steps[].content[], outputs[], …). Thought items are skipped.
export function extractText(body: any): string | null {
  if (typeof body?.output_text === "string" && body.output_text.trim()) return body.output_text;
  let last: string | null = null;
  const walk = (v: any, depth: number) => {
    if (!v || typeof v !== "object" || depth > 8) return;
    if (Array.isArray(v)) {
      for (const x of v) walk(x, depth + 1);
      return;
    }
    if (v.type === "thought" || v.thought === true) return;
    if (typeof v.text === "string" && (v.type === undefined || v.type === "text") && v.text.trim()) last = v.text;
    for (const [k, x] of Object.entries(v)) if (k !== "input" && typeof x === "object") walk(x, depth + 1);
  };
  walk(body, 0);
  return last;
}

export function parseJsonText(text: string): unknown {
  const t = text.trim().replace(/^```(?:json)?\s*/i, "").replace(/```$/, "").trim();
  return JSON.parse(t);
}

export async function generateJson<T = unknown>(opts: JsonCallOptions): Promise<{ data: T; usage?: TokenUsage }> {
  const doFetch = opts.fetchImpl ?? fetch;
  const input: unknown[] = [{ type: "text", text: opts.text }];
  for (const img of opts.images ?? []) input.push({ type: "image", mime_type: img.mimeType, data: toBase64(img.data) });
  const payload = {
    model: opts.model,
    system_instruction: opts.system,
    input,
    response_format: { type: "text", mime_type: "application/json", schema: opts.schema },
    store: false,
    ...(opts.thinkingLevel ? { generation_config: { thinking_level: opts.thinkingLevel } } : {}),
  };
  let res: Response;
  try {
    res = await doFetch(ENDPOINT, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": opts.apiKey,
        ...(opts.apiRevision ? { "Api-Revision": opts.apiRevision } : {}),
      },
      body: JSON.stringify(payload),
      signal: opts.signal,
    });
  } catch (err) {
    if ((err as Error).name === "TimeoutError" || (err as Error).name === "AbortError") {
      throw new ProviderError("Model did not answer in time", "timeout");
    }
    throw new ProviderError("Could not reach the model", "upstream");
  }
  const raw = await res.text();
  let body: any = null;
  try {
    body = JSON.parse(raw);
  } catch {
    // keep null
  }
  if (!res.ok) {
    const msg = body?.error?.message ?? `HTTP ${res.status}`;
    if (res.status === 429 || /rate limit|quota/i.test(msg)) throw new ProviderError(msg, "quota", res.status);
    throw new ProviderError(msg, /safety|blocked|policy/i.test(msg) ? "blocked" : "upstream", res.status);
  }
  const text = extractText(body);
  if (!text) {
    throw new ProviderError(`The model returned no text | response: ${JSON.stringify(describeShape(body)).slice(0, 1500)}`, "no_image");
  }
  try {
    return { data: parseJsonText(text) as T, usage: readTokenUsage(body) };
  } catch {
    throw new ProviderError(`The model returned invalid JSON: ${text.slice(0, 300)}`, "upstream");
  }
}
