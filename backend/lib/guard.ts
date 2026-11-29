import { timingSafeEqual } from "node:crypto";

// Shared-key check: the app sends the key in the x-app-key header.
export function checkAppKey(provided: string | null, expected: string | undefined): boolean {
  // Trimmed: a value pasted from a terminal often carries a trailing newline or space.
  const p = provided?.trim();
  const e = expected?.trim();
  if (!e || !p) return false;
  const a = Buffer.from(p);
  const b = Buffer.from(e);
  return a.length === b.length && timingSafeEqual(a, b);
}

// Best-effort daily limit. Kept in memory, so it is per function instance and
// resets on cold start. The hard ceiling is the spending cap set in Google AI Studio.
const counters = new Map<string, number>();

// `bucket` keeps separate counts per feature (try-on, outfits, tagging).
export function takeDailySlot(limit: number, now: Date = new Date(), bucket = ""): boolean {
  const day = now.toISOString().slice(0, 10) + (bucket ? `:${bucket}` : "");
  const today = now.toISOString().slice(0, 10);
  for (const k of counters.keys()) if (!k.startsWith(today)) counters.delete(k);
  const used = counters.get(day) ?? 0;
  if (used >= limit) return false;
  counters.set(day, used + 1);
  return true;
}

export function resetCountersForTests(): void {
  counters.clear();
}

export const MAX_IMAGE_BYTES = 2 * 1024 * 1024; // per image, after client-side downscale
export const ALLOWED_MIME = new Set(["image/jpeg", "image/png", "image/webp", "image/heic"]);
