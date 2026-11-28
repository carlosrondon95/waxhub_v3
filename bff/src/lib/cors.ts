import type { Config } from "../config";
import type { AppMiddleware } from "../env";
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

/** Dónde llegó la petición: sirve para reconocer a la propia web (mismo origen). */
export interface RequestTarget {
  /** URL completa de la petición. */
  url: string;
  /** Cabecera `Host`, si viene. */
  host?: string;
}

/**
 * La web de WaxHub se sirve desde el mismo sitio que el BFF. El navegador envía
 * `Origin` también en peticiones del mismo origen cuando no son GET (subidas y
 * borrados), así que hay que reconocerlo y dejarlo pasar.
 */
function isSameOrigin(origin: string, target: RequestTarget): boolean {
  try {
    if (origin === new URL(target.url).origin) return true;
  } catch {
    // URL de petición ilegible: se decide solo con la cabecera Host.
  }
  return target.host !== undefined && target.host !== "" && origin === `https://${target.host}`;
}

export function isOriginAllowed(origin: string, config: Pick<Config, "ALLOWED_ORIGINS">, target?: RequestTarget): boolean {
  if (LOCAL_ORIGIN.test(origin)) return true;
  if (target !== undefined && isSameOrigin(origin, target)) return true;
  return parseAllowedOrigins(config.ALLOWED_ORIGINS).includes(origin);
}

/**
 * CORS:
 * - Imágenes públicas (GET): abiertas a cualquier origen (`*`), no llevan credenciales.
 * - Resto (JSON): el propio sitio, `http://localhost:*` y los orígenes de
 *   `ALLOWED_ORIGINS`. Un navegador en otro origen recibe 403 antes de gastar
 *   cuota de Discogs/Overpass.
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

  if (origin !== undefined && !isOriginAllowed(origin, c.env, { url: c.req.url, host: c.req.header("Host") })) {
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
