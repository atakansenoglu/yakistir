// Vercel Function: POST /api/tryon
import { handleTryOn } from "../lib/tryon.js";

export async function POST(request: Request): Promise<Response> {
  return handleTryOn(request, process.env);
}
