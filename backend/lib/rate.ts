// USD → TRY rate for showing costs in lira. A fixed USD_TRY_RATE env value wins;
// otherwise a free daily rate is fetched and cached in memory for 6 hours.

const SOURCE = "https://open.er-api.com/v6/latest/USD";
const TTL_MS = 6 * 60 * 60 * 1000;

let cache: { rate: number; at: number } | null = null;

export function resetRateCacheForTests(): void {
  cache = null;
}

export async function usdToTry(
  fixed: string | undefined,
  fetchImpl: typeof fetch = fetch,
  now: number = Date.now(),
): Promise<number | undefined> {
  const f = Number(fixed);
  if (fixed && Number.isFinite(f) && f > 0) return f;
  if (cache && now - cache.at < TTL_MS) return cache.rate;
  try {
    const res = await fetchImpl(SOURCE, { signal: AbortSignal.timeout(2000) });
    if (!res.ok) return cache?.rate;
    const body: any = await res.json();
    const rate = Number(body?.rates?.TRY);
    if (!Number.isFinite(rate) || rate <= 0) return cache?.rate;
    cache = { rate, at: now };
    return rate;
  } catch {
    return cache?.rate;
  }
}
