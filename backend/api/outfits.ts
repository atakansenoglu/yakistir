// Vercel Function: POST /api/outfits
import { handleOutfits } from "../lib/outfits.js";

export async function POST(request: Request): Promise<Response> {
  return handleOutfits(request, process.env);
}
