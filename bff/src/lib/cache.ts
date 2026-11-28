import type { AppContext } from "../env";

/**
 * Caché de borde con la Cache API (`caches.default`), gratis y sin bindings.
 *
 * Las rutas JSON están protegidas con token, así que no se puede cachear la
 * respuesta HTTP tal cual: se guarda el resultado ya mapeado bajo una clave
 * sintética (sin datos del usuario) y se comprueba el token antes de leerla.
 *
 * La caché es una optimización: si falla, la petición sigue adelante.
 */
const CACHE_ORIGIN = "https://edge-cache.waxhub.internal";

export function cacheKeyRequest(key: string): Request {
  return new Request(`${CACHE_ORIGIN}${key}`, { method: "GET" });
}

export async function edgeCacheMatch(key: Request): Promise<Response | undefined> {
  try {
    return await caches.default.match(key);
  } catch {
    return undefined;
  }
}

/** Guarda en segundo plano (no retrasa la respuesta al cliente). */
export function edgeCachePut(c: AppContext, key: Request, response: Response): void {
  const write = caches.default.put(key, response).catch(() => undefined);
  try {
    c.executionCtx.waitUntil(write);
  } catch {
    // Sin ExecutionContext (no ocurre en Workers): la escritura sigue su curso.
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
  const request = cacheKeyRequest(key);

  const cached = await edgeCacheMatch(request);
  if (cached !== undefined) {
    try {
      return { value: (await cached.json()) as T, hit: true };
    } catch {
      // Entrada corrupta: se recalcula.
    }
  }

  const value = await produce();
  edgeCachePut(
    c,
    request,
    new Response(JSON.stringify(value), {
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": `public, max-age=${ttlSeconds}`,
      },
    }),
  );
  return { value, hit: false };
}

/** `STALE`: dato caducado que se sirve porque el servicio externo no responde. */
export type CacheState = "HIT" | "MISS" | "STALE";

/**
 * Respuesta JSON 200 para el cliente. `private`: el navegador o la app pueden
 * reutilizarla, pero ningún proxy compartido (iría sin comprobar el token).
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
