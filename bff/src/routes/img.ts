import { Hono } from "hono";
import type { AppEnv } from "../env";
import { cacheKey, cacheMatch, cachePut } from "../lib/cache";
import { badRequest, upstreamError } from "../lib/errors";
import { discardBody, readCapped } from "../lib/http";
import { IMG_FETCH_TIMEOUT_MS, IMG_TOTAL_BUDGET_MS } from "../lib/timeouts";

/**
 * Proxy de portadas de Discogs para Flutter web (Discogs no envía cabeceras CORS).
 *
 * No es un proxy abierto: solo `https`, solo estos hosts exactos, solo respuestas
 * `image/*` y con tope de tamaño. Las redirecciones se siguen a mano para volver
 * a validar cada salto contra la misma lista.
 */
export const IMG_ALLOWED_HOSTS: ReadonlySet<string> = new Set([
  "i.discogs.com",
  "img.discogs.com",
  "st.discogs.com",
]);

export const IMG_MAX_BYTES = 5 * 1024 * 1024;
const IMG_TTL_SECONDS = 86_400;
const MAX_URL_LENGTH = 2048;
const MAX_REDIRECTS = 3;

const INVALID_URL = "El parámetro u debe ser una URL https de imágenes de Discogs.";
const NOT_AN_IMAGE = "El recurso solicitado no es una imagen válida.";

/** Valida y normaliza la URL de destino; `null` si no está permitida. */
export function parseImageTarget(raw: string | undefined): URL | null {
  if (raw === undefined || raw === "" || raw.length > MAX_URL_LENGTH) return null;
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    return null;
  }
  if (url.protocol !== "https:") return null;
  if (url.username !== "" || url.password !== "") return null;
  if (url.port !== "") return null;
  if (!IMG_ALLOWED_HOSTS.has(url.hostname.toLowerCase())) return null;
  url.hash = "";
  return url;
}

/** Descarga la imagen revalidando el host en cada redirección, con un tope de tiempo total. */
async function fetchAllowedImage(target: URL, userAgent: string): Promise<Response> {
  const startedAt = Date.now();
  let current = target;

  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    const remaining = IMG_TOTAL_BUDGET_MS - (Date.now() - startedAt);
    if (remaining <= 0) throw upstreamError("No se pudo descargar la imagen.");

    let response: Response;
    try {
      // Se pide siempre la URL ya normalizada (`href`), nunca el texto que envió el cliente.
      response = await fetch(current.href, {
        headers: { "User-Agent": userAgent, Accept: "image/*" },
        redirect: "manual",
        signal: AbortSignal.timeout(Math.min(IMG_FETCH_TIMEOUT_MS, remaining)),
      });
    } catch {
      throw upstreamError("No se pudo descargar la imagen.");
    }

    if (![301, 302, 303, 307, 308].includes(response.status)) return response;

    const location = response.headers.get("Location");
    await discardBody(response);
    let next: URL | null = null;
    if (location !== null) {
      try {
        next = parseImageTarget(new URL(location, current).href);
      } catch {
        next = null;
      }
    }
    if (next === null) throw badRequest(NOT_AN_IMAGE);
    current = next;
  }
  throw badRequest(NOT_AN_IMAGE);
}

export const img = new Hono<AppEnv>();

// GET /v1/img?u=<url https codificada> (público)
img.get("/", async (c) => {
  const target = parseImageTarget(c.req.query("u"));
  if (target === null) throw badRequest(INVALID_URL);

  const entryKey = cacheKey(`/img?u=${encodeURIComponent(target.href)}`);
  const cached = await cacheMatch(c, entryKey);
  if (cached !== undefined) return cached;

  const upstream = await fetchAllowedImage(target, c.env.USER_AGENT);

  const contentType = (upstream.headers.get("Content-Type") ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
  if (!upstream.ok || !contentType.startsWith("image/")) {
    await discardBody(upstream);
    throw badRequest(NOT_AN_IMAGE);
  }

  const declaredLength = Number(upstream.headers.get("Content-Length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > IMG_MAX_BYTES) {
    await discardBody(upstream);
    throw badRequest("La imagen supera el tamaño máximo permitido (5 MB).");
  }
  const bytes = await readCapped(upstream.body, IMG_MAX_BYTES);
  if (bytes === null) throw badRequest("La imagen supera el tamaño máximo permitido (5 MB).");
  if (bytes.byteLength === 0) throw badRequest(NOT_AN_IMAGE);

  const headers = {
    "Content-Type": contentType,
    "Content-Length": String(bytes.byteLength),
    "Cache-Control": `public, max-age=${IMG_TTL_SECONDS}`,
    // Para el CDN de Netlify: la respuesta se guarda en su caché compartida
    // (`durable`), así las siguientes vistas no vuelven a ejecutar la función.
    "Netlify-CDN-Cache-Control": `public, max-age=${IMG_TTL_SECONDS}, durable`,
    // La clave de caché del CDN solo depende de `u`; otros parámetros no la fragmentan.
    "Netlify-Vary": "query=u",
    "Access-Control-Allow-Origin": "*",
    "Cross-Origin-Resource-Policy": "cross-origin",
    // Por si llegara un SVG: que el navegador no ejecute nada de su contenido.
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox",
    "X-Content-Type-Options": "nosniff",
  };
  cachePut(c, entryKey, new Response(bytes, { status: 200, headers }));
  return new Response(bytes, { status: 200, headers });
});
