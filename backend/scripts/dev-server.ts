// Local dev server: serves public/ and the API with a fake model (MOCK=1) or the real one.
// Usage: APP_SHARED_KEY=dev MOCK=1 npx tsx scripts/dev-server.ts
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { join, extname } from "node:path";
import { handleTryOn } from "../lib/tryon.js";
import { handleOutfits } from "../lib/outfits.js";
import { handleTag } from "../lib/tag.js";

const PORT = Number(process.env.PORT ?? 3000);
const types: Record<string, string> = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".css": "text/css" };

const mockFetch: typeof fetch = async (_u, init) => {
  const body = JSON.parse(String(init?.body));
  await new Promise((r) => setTimeout(r, 500));
  return new Response(JSON.stringify({
    status: "completed",
    steps: [{ type: "model_output", content: [{ type: "image", data: body.input[1].data, mime_type: "image/jpeg" }] }],
    usage: { total_input_tokens: 900, total_output_tokens: 1120, total_thought_tokens: body.generation_config ? 0 : 400, total_tokens: 2420, output_tokens_by_modality: [{ modality: "image", tokens: 1120 }] },
  }));
};

// Fake text model: tagging returns a fixed blazer; outfit calls pick the first valid combos from the prompt.
const mockTextFetch: typeof fetch = async (_u, init) => {
  const body = JSON.parse(String(init?.body));
  const text: string = body.input[0].text;
  const reply = (obj: unknown) => new Response(JSON.stringify({ output_text: JSON.stringify(obj), usage: { total_input_tokens: 3000, total_output_tokens: 300, total_tokens: 3300 } }));
  if (body.input.some((p: any) => p.type === "image")) {
    return reply({ type: "blazer", colors: ["navy"], undertone: "cool", pattern: "solid", patternScale: "none", fabric: "wool", fit: "regular", length: "regular", formality: 4, warmth: 3, waterproof: false, statement: false, styles: ["office"], seasons: ["autumn"] });
  }
  const ids = (t: string) => [...text.matchAll(new RegExp(`^#(\\S+) (?:${t}) `, "gm"))].map((m) => m[1]);
  const outer = ids("coat|jacket|blazer|cardigan"), tops = ids("sweater|sweatshirt|shirt|blouse|tshirt|top"), bottoms = ids("trousers|jeans|skirt|shorts");
  const need = /outer layer is required/.test(text);
  const combos = [0, 1, 2, 3].map((n) => [...(need || n % 2 ? [outer[n % Math.max(outer.length, 1)]] : []), tops[n % tops.length], bottoms[(n * 2) % bottoms.length]].filter(Boolean));
  const scores = { color: 4, proportion: 4, harmony: 4, weather: 5, personal: 4 };
  if (/CANDIDATE OUTFITS/.test(text) || body.response_format.schema.properties.outfits?.items?.required?.includes("reason")) {
    const picks = combos.slice(0, 3).map((itemIds) => ({ itemIds, scores, reason: "Sahte yanıt: renkler uyumlu, hava için yeterince sıcak." }));
    return reply(/CANDIDATE OUTFITS/.test(text) ? { picks } : { outfits: picks });
  }
  return reply({ outfits: combos.map((itemIds) => ({ itemIds, idea: "mock" })) });
};

createServer(async (req, res) => {
  const url = new URL(req.url ?? "/", `http://localhost:${PORT}`);
  if (url.pathname.startsWith("/api/")) {
    const chunks: Buffer[] = [];
    for await (const c of req) chunks.push(c as Buffer);
    const request = new Request(url, {
      method: req.method,
      headers: req.headers as Record<string, string>,
      body: req.method === "GET" ? undefined : Buffer.concat(chunks),
    });
    let response: Response;
    if (url.pathname === "/api/tryon") {
      const env = { ...process.env, GEMINI_API_KEY: process.env.GEMINI_API_KEY ?? "mock" };
      response = await handleTryOn(request, env, process.env.MOCK ? { fetchImpl: mockFetch } : {});
    } else if (url.pathname === "/api/outfits" || url.pathname === "/api/tag") {
      const env = { ...process.env, GEMINI_API_KEY: process.env.GEMINI_API_KEY ?? "mock" };
      const deps = process.env.MOCK ? { fetchImpl: mockTextFetch } : {};
      response = url.pathname === "/api/tag" ? await handleTag(request, env, deps) : await handleOutfits(request, env, deps);
    } else {
      const mod = await import(`../api${url.pathname.slice(4)}.ts`);
      response = await mod[req.method ?? "GET"](request);
    }
    res.writeHead(response.status, Object.fromEntries(response.headers));
    res.end(Buffer.from(await response.arrayBuffer()));
    return;
  }
  let path = url.pathname.endsWith("/") ? url.pathname + "index.html" : url.pathname;
  try {
    const file = await readFile(join("public", path));
    res.writeHead(200, { "Content-Type": types[extname(path)] ?? "application/octet-stream" });
    res.end(file);
  } catch {
    res.writeHead(404).end("not found");
  }
}).listen(PORT, () => console.log(`http://localhost:${PORT}/lab/`));
