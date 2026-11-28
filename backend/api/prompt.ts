// Vercel Function: GET /api/prompt — returns the default prompt template for the /lab page.
import { checkAppKey } from "../lib/guard.js";
import { DEFAULT_TEMPLATE } from "../lib/prompt.js";

export function GET(request: Request): Response {
  if (!checkAppKey(request.headers.get("x-app-key"), process.env.APP_SHARED_KEY)) {
    return new Response(JSON.stringify({ error: { code: "unauthorized", message: "Missing or wrong app key" } }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }
  return new Response(JSON.stringify({ template: DEFAULT_TEMPLATE }), {
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
