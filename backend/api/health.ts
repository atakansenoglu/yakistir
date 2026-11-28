// Vercel Function: GET /api/health — tells whether the server is configured, without revealing values.
export function GET(): Response {
  const configured = Boolean(process.env.GEMINI_API_KEY && process.env.APP_SHARED_KEY);
  return new Response(JSON.stringify({ ok: true, configured }), {
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
