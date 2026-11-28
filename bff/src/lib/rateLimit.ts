/**
 * Límite de peticiones por usuario: token bucket en memoria.
 *
 * Es "best effort": cada isolate del Worker tiene su propia memoria, así que el
 * límite real puede ser algo mayor cuando Cloudflare reparte el tráfico entre
 * varios isolates. Basta para frenar bucles y abusos sin gastar KV ni dinero.
 */

/** Ráfaga máxima y peticiones por minuto sostenidas. */
export const RATE_LIMIT_CAPACITY = 60;
const REFILL_PER_MS = RATE_LIMIT_CAPACITY / 60_000;
const MAX_BUCKETS = 5_000;

interface Bucket {
  tokens: number;
  updatedAt: number;
}

const buckets = new Map<string, Bucket>();

export type RateLimitResult = { allowed: true } | { allowed: false; retryAfterSeconds: number };

/** Consume un token del cubo de `key`. */
export function consumeRateLimit(key: string, now: number = Date.now()): RateLimitResult {
  let bucket = buckets.get(key);
  if (bucket === undefined) {
    if (buckets.size >= MAX_BUCKETS) prune(now);
    bucket = { tokens: RATE_LIMIT_CAPACITY, updatedAt: now };
    buckets.set(key, bucket);
  } else {
    const elapsed = Math.max(0, now - bucket.updatedAt);
    bucket.tokens = Math.min(RATE_LIMIT_CAPACITY, bucket.tokens + elapsed * REFILL_PER_MS);
    bucket.updatedAt = now;
  }

  if (bucket.tokens >= 1) {
    bucket.tokens -= 1;
    return { allowed: true };
  }
  const retryAfterSeconds = Math.ceil((1 - bucket.tokens) / REFILL_PER_MS / 1000);
  return { allowed: false, retryAfterSeconds: Math.max(1, retryAfterSeconds) };
}

/** Evita que el mapa crezca sin límite: quita cubos ya rellenos y, si hace falta, los más antiguos. */
function prune(now: number): void {
  for (const [key, bucket] of buckets) {
    if (now - bucket.updatedAt >= 60_000) buckets.delete(key);
  }
  if (buckets.size < MAX_BUCKETS) return;
  let toRemove = Math.ceil(MAX_BUCKETS / 10);
  for (const key of buckets.keys()) {
    if (toRemove-- <= 0) break;
    buckets.delete(key);
  }
}

/** Solo para tests. */
export function resetRateLimiter(): void {
  buckets.clear();
}
