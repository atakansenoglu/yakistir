// Vercel Function: GET /api/health — tells whether the server is configured, without revealing values.
// With an x-app-key header it also says whether that key matches (used by the /lab key check).
import { checkAppKey } from "../lib/guard.js";

export function GET(request: Request): Response {
  const expected = process.env.APP_SHARED_KEY;
  const configured = Boolean(process.env.GEMINI_API_KEY && expected);
  const provided = request.headers.get("x-app-key");
  const body: Record<string, unknown> = { ok: true, configured };
  if (provided !== null) {
    body.keyOk = checkAppKey(provided, expected);
    body.serverKeyLength = expected?.trim().length ?? 0;
  }
  return new Response(JSON.stringify(body), {
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
