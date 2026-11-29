import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { handleTryOn, type Env } from "../lib/tryon.js";
import { resetCountersForTests } from "../lib/guard.js";
import { buildPrompt } from "../lib/prompt.js";
import { extractImage } from "../lib/gemini.js";

const ENV: Env = { GEMINI_API_KEY: "g-key", APP_SHARED_KEY: "secret", DAILY_LIMIT: "2", USD_TRY_RATE: "40" };
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]);

function form(overrides: Record<string, string | Blob | null> = {}): FormData {
  const f = new FormData();
  const base: Record<string, string | Blob | null> = {
    category: "top",
    heightCm: "168",
    weightKg: "58",
    person: new Blob([PNG], { type: "image/png" }),
    garment: new Blob([PNG], { type: "image/jpeg" }),
    ...overrides,
  };
  for (const [k, v] of Object.entries(base)) if (v !== null) f.append(k, v);
  return f;
}

function req(body: FormData, key = "secret"): Request {
  return new Request("https://x/api/tryon", { method: "POST", headers: { "x-app-key": key }, body });
}

function fakeFetch(captured: { body?: any; headers?: Headers }, response: unknown, status = 200): typeof fetch {
  return (async (_url: string | URL | Request, init?: RequestInit) => {
    captured.body = JSON.parse(String(init?.body));
    captured.headers = new Headers(init?.headers);
    return new Response(JSON.stringify(response), { status });
  }) as typeof fetch;
}

const quiet = { log: () => {} };

beforeEach(() => resetCountersForTests());

test("returns the generated image and sends both images plus prompt", async () => {
  const cap: { body?: any; headers?: Headers } = {};
  const out = Buffer.from([9, 8, 7]).toString("base64");
  const res = await handleTryOn(req(form()), ENV, {
    ...quiet,
    fetchImpl: fakeFetch(cap, { output_image: { data: out, mime_type: "image/png" } }),
  });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("content-type"), "image/png");
  assert.deepEqual([...new Uint8Array(await res.arrayBuffer())], [9, 8, 7]);
  assert.equal(cap.body.model, "gemini-nano-banana-2.1");
  assert.equal(cap.body.input.length, 3);
  assert.match(cap.body.input[0].text, /height 168 cm, weight 58 kg/);
  assert.equal(cap.body.input[2].mime_type, "image/jpeg");
  assert.equal(cap.headers?.get("x-goog-api-key"), "g-key");
});

test("accepts a key with surrounding whitespace on either side", async () => {
  const f = fakeFetch({}, { output_image: { data: "AQ==" } });
  const res = await handleTryOn(req(form(), "  secret\n"), { ...ENV, APP_SHARED_KEY: "secret\n" }, { ...quiet, fetchImpl: f });
  assert.equal(res.status, 200);
});

test("rejects a wrong app key", async () => {
  const res = await handleTryOn(req(form(), "nope"), ENV, quiet);
  assert.equal(res.status, 401);
});

test("validates category, measurements and images", async () => {
  assert.equal((await handleTryOn(req(form({ category: "shoes" })), ENV, quiet)).status, 400);
  assert.equal((await handleTryOn(req(form({ heightCm: "999" })), ENV, quiet)).status, 400);
  assert.equal((await handleTryOn(req(form({ garment: null })), ENV, quiet)).status, 400);
  const gif = new Blob([PNG], { type: "image/gif" });
  assert.equal((await handleTryOn(req(form({ person: gif })), ENV, quiet)).status, 400);
});

test("enforces the daily limit", async () => {
  const f = fakeFetch({}, { output_image: { data: "AQ==" } });
  assert.equal((await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: f })).status, 200);
  assert.equal((await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: f })).status, 200);
  assert.equal((await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: f })).status, 429);
});

test("maps a safety refusal to 422 and never logs images", async () => {
  const lines: Record<string, unknown>[] = [];
  const res = await handleTryOn(req(form()), ENV, {
    log: (l) => lines.push(l),
    fetchImpl: fakeFetch({}, { error: { message: "Request blocked by safety policy" } }, 400),
  });
  assert.equal(res.status, 422);
  const logged = JSON.stringify(lines);
  assert.doesNotMatch(logged, /168|58|iVBOR/);
});

test("no image in the response is a 502", async () => {
  const res = await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: fakeFetch({}, { text: "sorry" }) });
  assert.equal(res.status, 502);
});

test("prompt template override and dress rule", () => {
  const p = buildPrompt({ category: "dress", measurements: {} }, "G={{garment}} B={{body}} K={{keep}}");
  assert.equal(p, "G=the dress B=not provided K=Replace her top and bottom with the dress; keep her own shoes and outerwear from image 1 unless the dress clearly covers them.");
});

test("extractImage accepts outputs[] fallback", () => {
  const img = extractImage({ outputs: [{ type: "text", text: "x" }, { type: "image", data: "AQI=", mime_type: "image/jpeg" }] });
  assert.equal(img?.mimeType, "image/jpeg");
  assert.deepEqual([...(img?.data ?? [])], [1, 2]);
});

test("model quota errors become 503 quota", async () => {
  const res = await handleTryOn(req(form()), ENV, {
    ...quiet,
    fetchImpl: fakeFetch({}, { error: { message: "Rate limit exceeded for model x" } }, 429),
  });
  assert.equal(res.status, 503);
  assert.equal((await res.json()).error.code, "quota");
});

test("extractImage finds nested and inlineData images", () => {
  const a = extractImage({ outputs: [{ type: "text", text: "ok" }, { content: [{ type: "image", mime_type: "image/png", data: "AQ==" }] }] });
  assert.deepEqual([...(a?.data ?? [])], [1]);
  const b = extractImage({ candidates: [{ content: { parts: [{ text: "x" }, { inlineData: { mimeType: "image/jpeg", data: "Ag==" } }] } }] });
  assert.equal(b?.mimeType, "image/jpeg");
});

test("no-image error carries the response shape without long data", async () => {
  const res = await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: fakeFetch({}, { id: "i1", outputs: [{ type: "text", text: "x".repeat(500) }] }) });
  const j = await res.json();
  assert.match(j.error.message, /"outputs":\[\{"type":"text","text":"<500 chars>"\}\]/);
});

test("default prompt forbids copying extra items from the product image", () => {
  const p = buildPrompt({ category: "top", measurements: {} });
  assert.match(p, /Transfer ONLY that one garment/);
  assert.match(p, /her own top from image 1/);
});

test("garmentType sets category and the note names the exact piece", async () => {
  const cap: { body?: any } = {};
  const res = await handleTryOn(
    req(form({ category: null, garmentType: "outerwear", garmentNote: 'bej\ntrençkot "uzun"' })),
    ENV,
    { ...quiet, fetchImpl: fakeFetch(cap, { output_image: { data: "AQ==" } }) },
  );
  assert.equal(res.status, 200);
  const text = cap.body.input[0].text as string;
  assert.match(text, /the jacket or coat \(outerwear\) described as "bej trençkot uzun"/);
  assert.match(text, /Put it on over her own clothes/);
});

test("unknown garmentType is rejected", async () => {
  assert.equal((await handleTryOn(req(form({ garmentType: "hat" })), ENV, quiet)).status, 400);
});

test("thinking level is sent and usage comes back with a cost estimate", async () => {
  const cap: { body?: any } = {};
  const res = await handleTryOn(req(form({ thinkingLevel: "minimal" })), ENV, {
    ...quiet,
    fetchImpl: fakeFetch(cap, {
      id: "i1",
      status: "completed",
      steps: [{ type: "model_output", content: [{ type: "image", mime_type: "image/png", data: "AQ==" }] }],
      usage: {
        total_input_tokens: 1000,
        total_output_tokens: 1120,
        total_thought_tokens: 200,
        total_tokens: 2320,
        output_tokens_by_modality: [{ modality: "image", tokens: 1120 }],
      },
    }),
  });
  assert.equal(res.status, 200);
  assert.deepEqual(cap.body.generation_config, { thinking_level: "minimal" });
  assert.equal(res.headers.get("x-thinking-level"), "minimal");
  const usage = JSON.parse(res.headers.get("x-usage") ?? "{}");
  assert.equal(usage.imageOutputTokens, 1120);
  assert.equal(usage.estimatedUsd, 0.0366); // 1000*1.5 + 1120*30 + 200*7.5 per 1M
  assert.equal(usage.usdTryRate, 40);
  assert.equal(usage.estimatedTry, 1.46);
});

test("no thinking level means no generation_config", async () => {
  const cap: { body?: any } = {};
  await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: fakeFetch(cap, { output_image: { data: "AQ==" } }) });
  assert.equal(cap.body.generation_config, undefined);
});

test("interactions are never stored by Google", async () => {
  const cap: { body?: any } = {};
  await handleTryOn(req(form()), ENV, { ...quiet, fetchImpl: fakeFetch(cap, { output_image: { data: "AQ==" } }) });
  assert.equal(cap.body.store, false);
});

test("live rate is fetched when no fixed rate is set, and failures are tolerated", async () => {
  const { usdToTry, resetRateCacheForTests } = await import("../lib/rate.js");
  resetRateCacheForTests();
  const ok = (async () => new Response(JSON.stringify({ rates: { TRY: 41.5 } }))) as unknown as typeof fetch;
  assert.equal(await usdToTry(undefined, ok, 0), 41.5);
  const broken = (async () => { throw new Error("down"); }) as unknown as typeof fetch;
  assert.equal(await usdToTry(undefined, broken, 1), 41.5); // served from cache
  resetRateCacheForTests();
  assert.equal(await usdToTry(undefined, broken, 2), undefined);
});
