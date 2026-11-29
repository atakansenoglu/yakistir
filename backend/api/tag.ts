// Vercel Function: POST /api/tag
import { handleTag } from "../lib/tag.js";

export async function POST(request: Request): Promise<Response> {
  return handleTag(request, process.env);
}
