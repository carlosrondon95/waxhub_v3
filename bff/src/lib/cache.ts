import type { AppContext } from "../env";

/**
 * Caché de respuestas ya calculadas, sobre la interfaz `ResponseCache`
 * (en Netlify, la Cache API de las funciones).
 *
 * Las rutas JSON están protegidas con token, así que no se puede cachear la
 * respuesta HTTP tal cual: se guarda el resultado ya mapeado bajo una clave
 * sintética (sin datos del usuario) y se comprueba el token antes de leerla.
 *
 * La caché es una optimización: si falla, la petición sigue adelante.
 */
const CACHE_ORIGIN = "https://edge-cache.waxhub.internal";

/** URL sintética que identifica una entrada de caché. */
export function cacheKey(key: string): string {
  return `${CACHE_ORIGIN}${key}`;
}

export async function cacheMatch(c: AppContext, key: string): Promise<Response | undefined> {
  try {
    return await c.env.CACHE.match(key);
  } catch {
    return undefined;
  }
}

/** Guarda en segundo plano (no retrasa la respuesta al cliente). */
export function cachePut(c: AppContext, key: string, response: Response): void {
  const write = c.env.CACHE.put(key, response).catch(() => undefined);
  try {
    c.executionCtx.waitUntil(write);
  } catch {
    // Sin `waitUntil` disponible: la escritura sigue su curso igualmente.
  }
}

export interface CachedValue<T> {
  value: T;
  hit: boolean;
}

/**
 * Devuelve el valor JSON cacheado bajo `key` o lo calcula con `produce` y lo
 * guarda `ttlSeconds`. Los errores de `produce` no se cachean.
 */
export async function cachedJson<T>(
  c: AppContext,
  key: string,
  ttlSeconds: number,
  produce: () => Promise<T>,
): Promise<CachedValue<T>> {
  const entry = cacheKey(key);

  const cached = await cacheMatch(c, entry);
  if (cached !== undefined) {
    try {
      return { value: (await cached.json()) as T, hit: true };
    } catch {
      // Entrada corrupta: se recalcula.
    }
  }

  const value = await produce();
  cachePut(c, entry, jsonCacheEntry(value, ttlSeconds));
  return { value, hit: false };
}

/** Respuesta que se guarda en la caché: su `max-age` decide cuánto dura la entrada. */
export function jsonCacheEntry(value: unknown, ttlSeconds: number): Response {
  return new Response(JSON.stringify(value), {
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": `public, max-age=${ttlSeconds}`,
    },
  });
}

/** `STALE`: dato caducado que se sirve porque el servicio externo no responde. */
export type CacheState = "HIT" | "MISS" | "STALE";

/**
 * Respuesta JSON 200 para el cliente. `private`: el navegador o la app pueden
 * reutilizarla, pero ningún proxy ni CDN (iría sin comprobar el token).
 * La cabecera `X-Cache` es solo informativa (útil al depurar).
 */
export function jsonCacheable(body: unknown, ttlSeconds: number, state: CacheState | boolean): Response {
  const label: CacheState = typeof state === "string" ? state : state ? "HIT" : "MISS";
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": `private, max-age=${ttlSeconds}`,
      "X-Cache": label,
    },
  });
}
