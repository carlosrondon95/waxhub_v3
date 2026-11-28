import { getStore } from "@netlify/blobs";
import { caches, purgeCache } from "@netlify/cache";
import type { Config, Context } from "@netlify/functions";
import app from "../../src/app";
import { readConfig } from "../../src/config";
import type { Env } from "../../src/env";
import { createBlobStore, createCdnPurger, createResponseCache } from "../../src/platform/netlify";

/**
 * Punto de entrada del BFF en Netlify Functions (formato v2).
 *
 * Aquí está todo lo específico de Netlify: se conectan Netlify Blobs, la Cache
 * API y la purga del CDN con las interfaces que espera la app, y se le entrega
 * la petición tal cual. La app (Hono) vive en `src/` y no depende de Netlify.
 */

/** Store de Netlify Blobs con avatares y portadas manuales (persiste entre despliegues). */
const MEDIA_STORE = "media";
/** Nombre de la caché de respuestas (Cache API de las funciones). */
const RESPONSE_CACHE = "waxhub-bff";

/** `netlify dev` define estas variables: en local no hay CDN que purgar. */
function runningLocally(): boolean {
  return process.env.NETLIFY_DEV === "true" || process.env.NETLIFY_LOCAL === "true";
}

/**
 * Solo para `netlify dev`. Su proxy local, cuando una ruta sin extensión responde
 * 403 o 404, reintenta `<ruta>.html`, `<ruta>.htm`, `<ruta>/index.html` y
 * `<ruta>/index.htm` (así imita al CDN con las páginas estáticas) y se queda con
 * la última respuesta. Como esas variantes también caen en esta función, un 403
 * del BFF le llegaría al cliente convertido en 404. Aquí se deshace el sufijo
 * para que cada reintento reciba la misma respuesta que la petición original.
 * En producción las funciones se invocan directamente y esto no se ejecuta.
 */
function undoDevProxyRetry(request: Request): Request {
  const url = new URL(request.url);
  const original = url.pathname.replace(/(\.html?|\/index\.html?)$/, "");
  if (original === url.pathname) return request;
  url.pathname = original;
  return new Request(url, request);
}

export default async (incoming: Request, context: Context): Promise<Response> => {
  const local = runningLocally();
  const request = local ? undoDevProxyRetry(incoming) : incoming;

  const env: Env = {
    ...readConfig(process.env),
    // Consistencia fuerte: una imagen recién subida se puede leer de inmediato.
    MEDIA: createBlobStore(() => getStore({ name: MEDIA_STORE, consistency: "strong" })),
    CACHE: createResponseCache(() => caches.open(RESPONSE_CACHE)),
    CDN: createCdnPurger((tags) => purgeCache({ tags }), !local),
  };

  return app.fetch(request, env, {
    // Deja terminar las escrituras en caché después de responder.
    waitUntil: (promise) => context.waitUntil?.(promise),
    passThroughOnException: () => undefined,
    props: {},
  });
};

export const config: Config = {
  path: ["/v1/*", "/health"],
};
