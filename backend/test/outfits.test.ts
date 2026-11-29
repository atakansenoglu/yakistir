import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { handleOutfits, prefilter, checkOutfit, parseRequest, type Weather } from "../lib/outfits.js";
import { handleTag } from "../lib/tag.js";
import { resetCountersForTests } from "../lib/guard.js";
import { extractText, parseJsonText } from "../lib/gemini.js";
import type { WardrobeItem } from "../lib/wardrobe.js";

const ENV = { GEMINI_API_KEY: "g-key", APP_SHARED_KEY: "secret" };
const quiet = { log: () => {} };
beforeEach(() => resetCountersForTests());

const base = { undertone: "neutral", pattern: "solid", patternScale: "none", fabric: "cotton", fit: "regular", length: "regular", waterproof: false, statement: false, styles: ["casual"], seasons: ["autumn"] } as const;
const item = (id: string, type: WardrobeItem["type"], extra: Partial<WardrobeItem> = {}): WardrobeItem =>
  ({ ...base, styles: [...base.styles], seasons: [...base.seasons], id, type, colors: ["navy"], formality: 3, warmth: 3, ...extra }) as WardrobeItem;

const WARDROBE = [
  item("c1", "coat", { warmth: 5, colors: ["camel"] }),
  item("t1", "sweater", { warmth: 4 }),
  item("t2", "blouse", { colors: ["cream"] }),
  item("b1", "trousers", { colors: ["beige"] }),
  item("b2", "shorts", { formality: 2, warmth: 1 }),
  item("d1", "dress", { warmth: 1, colors: ["red"] }),
  item("g1", "sweatshirt", { formality: 1 }),
];
const COLD: Weather = { morningC: 4, noonC: 11, eveningC: 6, rainProb: 70, windKmh: 20 };
const HOT: Weather = { morningC: 22, noonC: 30, eveningC: 25, rainProb: 0, windKmh: 5 };

test("prefilter drops shorts and light dresses when cold, and too-casual items for office", () => {
  const f = prefilter(WARDROBE, COLD, "office");
  assert.deepEqual(f.kept.map((i) => i.id), ["c1", "t1", "t2", "b1"]);
  assert.equal(f.needOuter, true);
  assert.equal(f.rainy, true);
});

test("prefilter drops warm pieces when hot", () => {
  const f = prefilter(WARDROBE, HOT, "casual");
  assert.ok(!f.kept.some((i) => i.id === "c1" || i.id === "t1"));
  assert.ok(!f.kept.some((i) => i.id === "b1"), "warmth-3 wool trousers go at 30°C");
  assert.ok(f.kept.some((i) => i.id === "b2"));
});

test("checkOutfit enforces structure and outer layer", () => {
  const byId = new Map(WARDROBE.map((i) => [i.id, i]));
  assert.equal(checkOutfit(["t1", "b1"], byId, false), null);
  assert.equal(checkOutfit(["c1", "d1"], byId, true), null);
  assert.match(String(checkOutfit(["t1", "b1"], byId, true)), /outer/);
  assert.match(String(checkOutfit(["t1", "t2", "b1"], byId, false)), /zone/);
  assert.match(String(checkOutfit(["t1", "d1"], byId, false)), /top \+ bottom/);
  assert.match(String(checkOutfit(["x9", "b1"], byId, false)), /unknown/);
});

test("parseRequest validates input", () => {
  assert.match(String(parseRequest({ items: [] })), /items/);
  assert.match(String(parseRequest({ items: [{ id: "a", type: "hat" }] })), /unknown type/);
  assert.match(String(parseRequest({ items: [item("a", "tshirt")], weather: {}, occasion: "office" })), /weather/);
  assert.match(String(parseRequest({ items: [item("a", "tshirt")], weather: COLD, occasion: "party" })), /occasion/);
  const ok = parseRequest({ items: [item("a", "tshirt")], weather: COLD, occasion: "casual", note: "line1\nline2 \"x\"" });
  assert.equal(typeof ok, "object");
  assert.equal((ok as any).note, "line1 line2 x");
});

function scripted(responses: unknown[], calls: any[]): typeof fetch {
  return (async (_u: any, init?: RequestInit) => {
    calls.push(JSON.parse(String(init?.body)));
    const next = responses.shift();
    return new Response(JSON.stringify(next), { status: 200 });
  }) as typeof fetch;
}
const textResponse = (obj: unknown) => ({ steps: [{ type: "model_output", content: [{ type: "text", text: JSON.stringify(obj) }] }], usage: { total_input_tokens: 1000, total_output_tokens: 200, total_tokens: 1200 } });

function outfitReq(body: unknown, key = "secret") {
  return new Request("https://x/api/outfits", { method: "POST", headers: { "x-app-key": key, "content-type": "application/json" }, body: JSON.stringify(body) });
}

test("generate + critic flow returns valid picks, sends only text, store=false", async () => {
  const calls: any[] = [];
  const fetchImpl = scripted(
    [
      textResponse({ outfits: [
        { itemIds: ["c1", "t1", "b1"], idea: "camel + navy + beige" },
        { itemIds: ["c1", "t2", "b1"], idea: "cream tonal" },
        { itemIds: ["t1", "b1"], idea: "no coat — invalid when cold" },
        { itemIds: ["c1", "t1", "b1"], idea: "dup" },
      ] }),
      textResponse({ picks: [
        { itemIds: ["c1", "t1", "b1"], scores: { color: 5, proportion: 4, harmony: 5, weather: 5, personal: 4 }, reason: "Deve tüyü kaban lacivert kazakla çok şık." },
        { itemIds: ["#c1", "t2", "b1"], scores: { color: 4, proportion: 4, harmony: 4, weather: 5, personal: 4 }, reason: "Krem bluz ve bej pantolon ton üstüne ton." },
        { itemIds: ["t2", "b1"], scores: { color: 4, proportion: 4, harmony: 4, weather: 1, personal: 4 }, reason: "kaban yok" },
      ] }),
    ],
    calls,
  );
  const res = await handleOutfits(outfitReq({ items: WARDROBE, weather: COLD, occasion: "office", mood: "chic" }), ENV, { ...quiet, fetchImpl });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.outfits.length, 2);
  assert.deepEqual(body.outfits[1].itemIds, ["c1", "t2", "b1"]);
  assert.equal(body.promptVersion, "outfit-v1");
  assert.equal(body.usage.totalTokens, 2400);
  assert.equal(calls.length, 2);
  for (const c of calls) {
    assert.equal(c.store, false);
    assert.equal(c.model, "gemini-3.8-flash");
    assert.ok(c.input.every((p: any) => p.type === "text"));
    assert.equal(c.response_format.mime_type, "application/json");
  }
  // Filtered items never reach the model.
  assert.ok(!calls[0].input[0].text.includes("#b2 "));
  assert.ok(!calls[0].input[0].text.includes("#g1 "));
  assert.match(calls[0].input[0].text, /outer layer is required/);
  assert.match(calls[1].input[0].text, /Candidate 2: #c1 \+ #t2 \+ #b1/);
});

test("single mode makes one call", async () => {
  const calls: any[] = [];
  const fetchImpl = scripted([textResponse({ outfits: [{ itemIds: ["t2", "b2"], scores: {}, reason: "Hafif ve rahat." }] })], calls);
  const res = await handleOutfits(outfitReq({ items: WARDROBE, weather: { ...HOT, noonC: 27 }, occasion: "casual", mode: "single" }), ENV, { ...quiet, fetchImpl });
  assert.equal(res.status, 200);
  assert.equal(calls.length, 1);
});

test("rejects wrong key and reports when the wardrobe cannot make an outfit", async () => {
  assert.equal((await handleOutfits(outfitReq({}, "nope"), ENV, quiet)).status, 401);
  const res = await handleOutfits(outfitReq({ items: [item("t1", "sweater")], weather: COLD, occasion: "casual" }), ENV, quiet);
  assert.equal(res.status, 422);
});

test("tag endpoint sends the image once with store=false and normalises tags", async () => {
  const calls: any[] = [];
  const fetchImpl = scripted([textResponse({ type: "blazer", colors: ["Navy!", "white"], undertone: "cool", pattern: "striped", patternScale: "small", fabric: "wool", fit: "regular", length: "regular", formality: 9, warmth: 3, waterproof: false, statement: false, styles: ["office", "nope"], seasons: ["autumn", "winter"] })], calls);
  const f = new FormData();
  f.append("image", new Blob([new Uint8Array([1, 2, 3])], { type: "image/jpeg" }));
  const res = await handleTag(new Request("https://x/api/tag", { method: "POST", headers: { "x-app-key": "secret" }, body: f }), ENV, { ...quiet, fetchImpl });
  assert.equal(res.status, 200);
  const { tags } = await res.json();
  assert.equal(tags.zone, "outer");
  assert.equal(tags.formality, 5);
  assert.deepEqual(tags.colors, ["navy", "white"]);
  assert.deepEqual(tags.styles, ["office"]);
  assert.equal(calls[0].store, false);
  assert.equal(calls[0].input[1].type, "image");
  assert.ok(calls[0].system_instruction.length > 50);
});

test("extractText prefers output_text and skips thoughts", () => {
  assert.equal(extractText({ output_text: "{\"a\":1}" }), "{\"a\":1}");
  assert.equal(extractText({ steps: [{ type: "thought", text: "hmm" }, { content: [{ type: "text", text: "ok" }] }] }), "ok");
  assert.deepEqual(parseJsonText("```json\n{\"a\":1}\n```"), { a: 1 });
});

test("defaults to low thinking and falls back to candidates when the critic fails", async () => {
  const calls: any[] = [];
  let n = 0;
  const fetchImpl = (async (_u: any, init?: RequestInit) => {
    calls.push(JSON.parse(String(init?.body)));
    if (n++ === 0) return new Response(JSON.stringify(textResponse({ outfits: [{ itemIds: ["c1", "t1", "b1"], idea: "Deve tüyü ve lacivert." }] })));
    return new Response(JSON.stringify({ error: { message: "boom" } }), { status: 500 });
  }) as typeof fetch;
  const res = await handleOutfits(outfitReq({ items: WARDROBE, weather: COLD, occasion: "office" }), ENV, { ...quiet, fetchImpl });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.outfits[0].reason, "Deve tüyü ve lacivert.");
  assert.ok(body.warnings.includes("critic skipped: upstream"));
  assert.equal(calls[0].generation_config.thinking_level, "low");
});
