import {
  createLocalJWKSet,
  decodeJwt,
  decodeProtectedHeader,
  errors as joseErrors,
  jwtVerify,
  type JSONWebKeySet,
  type JWTPayload,
} from "jose";
import type { Config } from "../config";
import type { AppMiddleware, AuthInfo } from "../env";
import { forbidden, rateLimited, unauthorized, upstreamError } from "./errors";
import { discardBody, isRecord } from "./http";
import { consumeRateLimit } from "./rateLimit";
import { JWKS_TIMEOUT_MS } from "./timeouts";

/**
 * Autenticación. Todo lo que sabe de Firebase vive en este archivo.
 *
 * El resto del BFF solo usa `requireAuth` / `requireVerifiedEmail` y lee
 * `c.get("auth")` → `{ uid, emailVerified }`. Para cambiar de proveedor de
 * identidad basta con sustituir `verifyIdToken` por otra verificación que
 * devuelva ese mismo `AuthInfo`; las rutas no cambian.
 */

/** Claves públicas (JWKS) con las que Firebase firma los ID tokens. */
export const FIREBASE_JWKS_URL =
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";

const JWKS_DEFAULT_TTL_MS = 60 * 60 * 1000;
const JWKS_MAX_TTL_MS = 24 * 60 * 60 * 1000;
/** Espera mínima entre dos descargas forzadas por un `kid` desconocido. */
const JWKS_REFRESH_COOLDOWN_MS = 60 * 1000;
const CLOCK_TOLERANCE_SECONDS = 5;
const MAX_UID_LENGTH = 128;

interface JwksState {
  resolve: ReturnType<typeof createLocalJWKSet>;
  kids: Set<string>;
  fetchedAt: number;
  expiresAt: number;
}

// Caché en memoria del isolate. Solo guarda datos y claves públicas (nada de
// promesas ni objetos de E/S), así que es seguro compartirla entre peticiones.
let jwksState: JwksState | null = null;

/** Solo para tests. */
export function resetAuthCache(): void {
  jwksState = null;
}

function parseMaxAgeMs(cacheControl: string | null): number | null {
  const match = cacheControl?.match(/max-age=(\d+)/i);
  if (!match?.[1]) return null;
  const ms = Number(match[1]) * 1000;
  return Number.isFinite(ms) && ms > 0 ? Math.min(ms, JWKS_MAX_TTL_MS) : null;
}

async function downloadJwks(env: Config): Promise<JwksState> {
  let response: Response;
  try {
    response = await fetch(FIREBASE_JWKS_URL, {
      headers: { Accept: "application/json", "User-Agent": env.USER_AGENT },
      signal: AbortSignal.timeout(JWKS_TIMEOUT_MS),
    });
  } catch {
    throw upstreamError("No se pudieron obtener las claves públicas de Firebase.");
  }
  if (!response.ok) {
    await discardBody(response);
    throw upstreamError("No se pudieron obtener las claves públicas de Firebase.");
  }

  let body: unknown;
  try {
    body = await response.json();
  } catch {
    throw upstreamError("Las claves públicas de Firebase no tienen un formato válido.");
  }
  if (!isRecord(body) || !Array.isArray(body.keys) || body.keys.length === 0) {
    throw upstreamError("Las claves públicas de Firebase no tienen un formato válido.");
  }

  const kids = new Set<string>();
  for (const key of body.keys) {
    if (isRecord(key) && typeof key.kid === "string") kids.add(key.kid);
  }

  const now = Date.now();
  const ttl = parseMaxAgeMs(response.headers.get("Cache-Control")) ?? JWKS_DEFAULT_TTL_MS;
  return {
    resolve: createLocalJWKSet(body as unknown as JSONWebKeySet),
    kids,
    fetchedAt: now,
    expiresAt: now + ttl,
  };
}

/** Devuelve el JWKS en caché; lo descarga si caducó o si aparece un `kid` nuevo (rotación). */
async function getJwks(env: Config, kid: string): Promise<JwksState> {
  const now = Date.now();
  const current = jwksState;
  if (current !== null && now < current.expiresAt) {
    const canRefresh = now - current.fetchedAt >= JWKS_REFRESH_COOLDOWN_MS;
    if (current.kids.has(kid) || !canRefresh) return current;
  }
  try {
    const fresh = await downloadJwks(env);
    jwksState = fresh;
    return fresh;
  } catch (error) {
    // Si Google no responde pero ya conocemos la clave, seguimos con la copia anterior.
    if (current !== null && current.kids.has(kid)) return current;
    throw error;
  }
}

/**
 * `true` solo para nombres de host de desarrollo: loopback y redes privadas
 * (10.0.2.2 es el PC visto desde el emulador de Android).
 */
export function isLocalDevHostname(hostname: string): boolean {
  const host = hostname.toLowerCase();
  if (host === "localhost" || host.endsWith(".localhost") || host === "[::1]") return true;
  const octets = host.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
  if (!octets) return false;
  const a = Number(octets[1]);
  const b = Number(octets[2]);
  return a === 127 || a === 10 || (a === 192 && b === 168) || (a === 172 && b >= 16 && b <= 31);
}

/**
 * El modo emulador exige las dos cosas: la variable `AUTH_EMULATOR="true"` y que
 * la petición llegue a un host local. Así, aunque alguien activara la variable
 * en producción por error, un Worker desplegado seguiría exigiendo la firma.
 */
function emulatorModeActive(env: Config, hostname: string): boolean {
  return env.AUTH_EMULATOR === "true" && isLocalDevHostname(hostname);
}

function audienceMatches(aud: JWTPayload["aud"], projectId: string): boolean {
  if (typeof aud === "string") return aud === projectId;
  return Array.isArray(aud) && aud.length === 1 && aud[0] === projectId;
}

function toAuthInfo(payload: JWTPayload): AuthInfo {
  const uid = payload.sub;
  if (typeof uid !== "string" || uid.length === 0 || uid.length > MAX_UID_LENGTH) {
    throw unauthorized("Token no válido.");
  }
  return { uid, emailVerified: payload.email_verified === true };
}

/** Tokens del emulador de Firebase Auth: sin firma, pero con los mismos claims. */
function verifyEmulatorToken(token: string, projectId: string, issuer: string): AuthInfo {
  let payload: JWTPayload;
  try {
    payload = decodeJwt(token);
  } catch {
    throw unauthorized("Token no válido.");
  }
  if (payload.iss !== issuer || !audienceMatches(payload.aud, projectId)) {
    throw unauthorized("Token no válido.");
  }
  if (typeof payload.exp === "number" && payload.exp + CLOCK_TOLERANCE_SECONDS < Date.now() / 1000) {
    throw unauthorized("Token caducado.");
  }
  return toAuthInfo(payload);
}

/** Verifica un ID token de Firebase y devuelve `uid` y `email_verified`. */
export async function verifyIdToken(token: string, env: Config, hostname: string): Promise<AuthInfo> {
  const projectId = env.FIREBASE_PROJECT_ID;
  const issuer = `https://securetoken.google.com/${projectId}`;

  if (emulatorModeActive(env, hostname)) {
    return verifyEmulatorToken(token, projectId, issuer);
  }

  let kid: string;
  try {
    const header = decodeProtectedHeader(token);
    if (header.alg !== "RS256" || typeof header.kid !== "string" || header.kid === "") {
      throw new Error("cabecera no admitida");
    }
    kid = header.kid;
  } catch {
    throw unauthorized("Token no válido.");
  }

  const jwks = await getJwks(env, kid);

  let payload: JWTPayload;
  try {
    const verified = await jwtVerify(token, jwks.resolve, {
      algorithms: ["RS256"],
      issuer,
      audience: projectId,
      requiredClaims: ["sub", "exp", "iat"],
      clockTolerance: CLOCK_TOLERANCE_SECONDS,
    });
    payload = verified.payload;
  } catch (error) {
    if (error instanceof joseErrors.JWTExpired) throw unauthorized("Token caducado.");
    throw unauthorized("Token no válido.");
  }
  return toAuthInfo(payload);
}

function extractBearerToken(header: string | undefined): string {
  if (header === undefined || header.trim() === "") {
    throw unauthorized("Falta la cabecera Authorization: Bearer <ID token de Firebase>.");
  }
  const match = header.match(/^Bearer +([A-Za-z0-9._~+/=-]+)$/i);
  if (!match?.[1]) {
    throw unauthorized("La cabecera Authorization debe tener la forma: Bearer <ID token>.");
  }
  return match[1];
}

/**
 * Middleware de rutas protegidas: valida el ID token, expone `auth` a los
 * handlers y aplica el límite de peticiones por usuario.
 */
export const requireAuth: AppMiddleware = async (c, next) => {
  const token = extractBearerToken(c.req.header("Authorization"));
  const auth = await verifyIdToken(token, c.env, new URL(c.req.url).hostname);

  const limit = consumeRateLimit(auth.uid);
  if (!limit.allowed) {
    throw rateLimited("Demasiadas peticiones. Inténtalo de nuevo en unos segundos.", limit.retryAfterSeconds);
  }

  c.set("auth", auth);
  await next();
};

/** Middleware adicional para subidas: exige correo verificado. */
export const requireVerifiedEmail: AppMiddleware = async (c, next) => {
  if (!c.get("auth").emailVerified) {
    throw forbidden("Debes verificar tu correo electrónico para subir imágenes.");
  }
  await next();
};
