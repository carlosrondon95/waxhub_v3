import type { AppMiddleware, Env } from "../env";
import { errorResponse } from "./errors";

/** Cualquier puerto de localhost (Flutter web en desarrollo usa uno distinto cada vez). */
const LOCAL_ORIGIN = /^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/;

/** Rutas públicas que devuelven bytes de imagen: se sirven con `Access-Control-Allow-Origin: *`. */
const PUBLIC_IMAGE_PATH = /^\/v1\/(img|media\/(avatars|covers)\/[^/]+\/[^/]+)$/;

const ALLOWED_METHODS = "GET, HEAD, POST, PUT, DELETE, OPTIONS";
const ALLOWED_HEADERS = "Authorization, Content-Type";
const PREFLIGHT_MAX_AGE = "86400";

export function parseAllowedOrigins(raw: string | undefined): string[] {
  return (raw ?? "")
    .split(",")
    .map((origin) => origin.trim().replace(/\/+$/, ""))
    .filter((origin) => origin !== "");
}

export function isOriginAllowed(origin: string, env: Env): boolean {
  if (LOCAL_ORIGIN.test(origin)) return true;
  return parseAllowedOrigins(env.ALLOWED_ORIGINS).includes(origin);
}

/**
 * CORS:
 * - Imágenes públicas (GET): abiertas a cualquier origen (`*`), no llevan credenciales.
 * - Resto (JSON): solo los orígenes de `ALLOWED_ORIGINS` y `http://localhost:*`.
 *   Un navegador en otro origen recibe 403 antes de gastar cuota de Discogs/Overpass.
 * - Las apps nativas (Android) no envían `Origin` y pasan sin cabeceras CORS.
 */
export const cors: AppMiddleware = async (c, next) => {
  const method = c.req.method;
  const origin = c.req.header("Origin");

  if ((method === "GET" || method === "HEAD") && PUBLIC_IMAGE_PATH.test(c.req.path)) {
    await next();
    c.header("Access-Control-Allow-Origin", "*");
    return;
  }

  if (origin !== undefined && !isOriginAllowed(origin, c.env)) {
    return errorResponse("forbidden", "Origen no permitido.", { headers: { Vary: "Origin" } });
  }

  if (method === "OPTIONS") {
    const headers = new Headers({ Vary: "Origin" });
    if (origin !== undefined) {
      headers.set("Access-Control-Allow-Origin", origin);
      headers.set("Access-Control-Allow-Methods", ALLOWED_METHODS);
      headers.set("Access-Control-Allow-Headers", ALLOWED_HEADERS);
      headers.set("Access-Control-Max-Age", PREFLIGHT_MAX_AGE);
    }
    return new Response(null, { status: 204, headers });
  }

  await next();

  if (origin !== undefined) {
    c.header("Access-Control-Allow-Origin", origin);
    c.header("Access-Control-Expose-Headers", "Retry-After");
    c.header("Vary", "Origin", { append: true });
  }
};
