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
  imageSize?: "1K" | "2K" | "4K";
  apiRevision?: string;
  signal?: AbortSignal;
  fetchImpl?: typeof fetch;
}

export interface GeneratedImage {
  mimeType: string;
  data: Uint8Array;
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

// The response shape is read defensively: output_image is documented,
// an outputs[] list is accepted as a fallback.
export function extractImage(body: any): GeneratedImage | null {
  const candidates: any[] = [];
  if (body?.output_image) candidates.push(body.output_image);
  if (Array.isArray(body?.outputs)) candidates.push(...body.outputs);
  for (const c of candidates) {
    if (c && typeof c.data === "string" && c.data.length > 0 && (c.type === undefined || c.type === "image")) {
      return { mimeType: c.mime_type ?? c.mimeType ?? "image/png", data: new Uint8Array(Buffer.from(c.data, "base64")) };
    }
  }
  return null;
}

export async function generateTryOn(opts: GenerateOptions): Promise<GeneratedImage> {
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
      blocked ? "The model declined this image" : "The model returned no image",
      blocked ? "blocked" : "no_image",
    );
  }
  return image;
}
