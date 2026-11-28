import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { exportJWK, generateKeyPair, SignJWT, type JWTPayload } from "jose";
import { afterEach, beforeEach, vi } from "vitest";
import type { Env } from "../src/env";
import app from "../src/index";
import { FIREBASE_JWKS_URL, resetAuthCache } from "../src/lib/auth";
import { resetRateLimiter } from "../src/lib/rateLimit";

export const BASE = "http://localhost:8787";
export const PROJECT_ID = "waxhub95";
export const ISSUER = `https://securetoken.google.com/${PROJECT_ID}`;
export const TEST_DISCOGS_KEY = "test-discogs-key";
export const TEST_DISCOGS_SECRET = "test-discogs-secret";

// ───────────── Tokens de prueba ─────────────

const KID = "test-key-1";
const signingKeys = await generateKeyPair("RS256", { extractable: true });
/** Otra pareja de claves: firma tokens que el Worker NO debe aceptar. */
const foreignKeys = await generateKeyPair("RS256", { extractable: true });

const jwks = {
  keys: [{ ...(await exportJWK(signingKeys.publicKey)), kid: KID, alg: "RS256", use: "sig" }],
};

export interface TokenOptions {
  uid?: string;
  emailVerified?: boolean;
  /** Claims que sustituyen a los de por defecto (`undefined` elimina el claim). */
  claims?: Record<string, unknown>;
  kid?: string;
  /** Firma con una clave que no está en el JWKS. */
  foreignKey?: boolean;
}

function buildClaims(options: TokenOptions): JWTPayload {
  const now = Math.floor(Date.now() / 1000);
  const uid = options.uid ?? "user-1";
  const claims: Record<string, unknown> = {
    iss: ISSUER,
    aud: PROJECT_ID,
    sub: uid,
    user_id: uid,
    auth_time: now - 60,
    iat: now - 60,
    exp: now + 3600,
    email: `${uid}@example.com`,
    email_verified: options.emailVerified ?? true,
    ...options.claims,
  };
  for (const [name, value] of Object.entries(claims)) {
    if (value === undefined) delete claims[name];
  }
  return claims;
}

/** ID token de Firebase firmado con RS256, como los de producción. */
export async function makeToken(options: TokenOptions = {}): Promise<string> {
  const key = options.foreignKey ? foreignKeys.privateKey : signingKeys.privateKey;
  return new SignJWT(buildClaims(options))
    .setProtectedHeader({ alg: "RS256", kid: options.kid ?? KID, typ: "JWT" })
    .sign(key);
}

function base64Url(value: unknown): string {
  return btoa(JSON.stringify(value)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Token del emulador de Firebase Auth: `alg: none` y firma vacía. */
export function makeEmulatorToken(options: TokenOptions = {}): string {
  return `${base64Url({ alg: "none", typ: "JWT" })}.${base64Url(buildClaims(options))}.`;
}

export async function authHeader(options: TokenOptions = {}): Promise<Record<string, string>> {
  return { Authorization: `Bearer ${await makeToken(options)}` };
}

// ───────────── fetch saliente simulado ─────────────

export interface OutboundCall {
  url: URL;
  method: string;
  headers: Headers;
  body: string;
}

type OutboundHandler = (call: OutboundCall) => Response | Promise<Response>;

let handlers: { host: string; handle: OutboundHandler }[] = [];
/** Todas las peticiones salientes del test en curso (incluido el JWKS). */
export let outbound: OutboundCall[] = [];
let jwksAvailable = true;

/** Registra la respuesta simulada para un host externo. */
export function mockHost(host: string, handle: OutboundHandler): void {
  handlers = handlers.filter((entry) => entry.host !== host);
  handlers.push({ host, handle });
}

/** Simula que Google no responde al pedir las claves públicas. */
export function breakJwks(): void {
  jwksAvailable = false;
}

export function callsTo(host: string): OutboundCall[] {
  return outbound.filter((call) => call.url.hostname === host);
}

export function json(body: unknown, init: ResponseInit = {}): Response {
  return new Response(JSON.stringify(body), {
    ...init,
    headers: { "Content-Type": "application/json", ...init.headers },
  });
}

beforeEach(() => {
  handlers = [];
  outbound = [];
  jwksAvailable = true;
  resetRateLimiter();
  resetAuthCache();

  vi.spyOn(globalThis, "fetch").mockImplementation(async (input, init) => {
    const request = new Request(input, init);
    const call: OutboundCall = {
      url: new URL(request.url),
      method: request.method,
      headers: request.headers,
      body: request.body === null ? "" : new TextDecoder().decode(await request.arrayBuffer()),
    };
    outbound.push(call);

    if (request.url === FIREBASE_JWKS_URL) {
      if (!jwksAvailable) return new Response("unavailable", { status: 503 });
      return json(jwks, { headers: { "Cache-Control": "public, max-age=3600" } });
    }
    const handler = handlers.find((entry) => entry.host === call.url.hostname);
    if (handler === undefined) {
      // Ningún test puede salir a la red real.
      throw new Error(`fetch saliente no simulado: ${call.method} ${request.url}`);
    }
    return handler.handle(call);
  });
});

afterEach(() => {
  vi.restoreAllMocks();
});

// ───────────── Llamadas al Worker ─────────────

export interface CallOptions extends RequestInit {
  /** Sustituye bindings solo para esta llamada (p. ej. `AUTH_EMULATOR`). */
  env?: Partial<Env>;
  /** Origen del Worker; por defecto el de `wrangler dev`. */
  base?: string;
}

/** Llama al Worker y espera a sus tareas en segundo plano (escrituras en caché). */
export async function call(path: string, options: CallOptions = {}): Promise<Response> {
  const { env: overrides, base, ...init } = options;
  const ctx = createExecutionContext();
  const bindings: Env = {
    ...env,
    DISCOGS_KEY: TEST_DISCOGS_KEY,
    DISCOGS_SECRET: TEST_DISCOGS_SECRET,
    // Explícito: los tests no dependen de lo que haya en `.dev.vars`.
    AUTH_EMULATOR: "false",
    ...overrides,
  };
  const response = await app.fetch(new Request(`${base ?? BASE}${path}`, init), bindings, ctx);
  await waitOnExecutionContext(ctx);
  return response;
}

export interface ErrorBody {
  error: { code: string; message: string };
}

/** Comprueba la forma de error del contrato y devuelve el código. */
export async function errorCode(response: Response): Promise<string> {
  const body = (await response.json()) as ErrorBody;
  if (typeof body.error?.code !== "string" || typeof body.error?.message !== "string" || body.error.message === "") {
    throw new Error(`La respuesta no tiene la forma de error del contrato: ${JSON.stringify(body)}`);
  }
  if (Object.keys(body).length !== 1 || Object.keys(body.error).length !== 2) {
    throw new Error(`La respuesta de error tiene campos de más: ${JSON.stringify(body)}`);
  }
  return body.error.code;
}
