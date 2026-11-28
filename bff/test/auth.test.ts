import { describe, expect, it } from "vitest";
import { FIREBASE_JWKS_URL } from "../src/lib/auth";
import { RATE_LIMIT_CAPACITY } from "../src/lib/rateLimit";
import {
  authHeader,
  breakJwks,
  call,
  callsTo,
  errorCode,
  json,
  makeEmulatorToken,
  makeToken,
  mockHost,
  outbound,
} from "./helpers";

/** Ruta protegida que se usa como sonda; Discogs responde siempre lo mismo. */
const PROTECTED = "/v1/discogs/artists?q=pink%20floyd";

function mockDiscogs(): void {
  mockHost("api.discogs.com", () => json({ results: [{ id: 45467, title: "Pink Floyd", type: "artist" }] }));
}

describe("rutas públicas", () => {
  it("GET /health responde { ok: true } sin token", async () => {
    const response = await call("/health");
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true });
    expect(outbound).toHaveLength(0);
  });

  it("una ruta desconocida devuelve not_found con la forma de error del contrato", async () => {
    const response = await call("/v1/no-existe");
    expect(response.status).toBe(404);
    expect(response.headers.get("Content-Type")).toContain("application/json");
    expect(await errorCode(response)).toBe("not_found");
  });
});

describe("autenticación con ID token de Firebase", () => {
  it("sin cabecera Authorization → 401 unauthorized", async () => {
    const response = await call(PROTECTED);
    expect(response.status).toBe(401);
    expect(response.headers.get("WWW-Authenticate")).toBe("Bearer");
    expect(await errorCode(response)).toBe("unauthorized");
    // Ni siquiera se llama a Discogs ni a Google.
    expect(outbound).toHaveLength(0);
  });

  it.each([
    ["esquema Basic", "Basic dXNlcjpwYXNz"],
    ["Bearer sin token", "Bearer"],
    ["Bearer con espacios dentro", "Bearer abc def"],
    ["token que no es un JWT", "Bearer esto-no-es-un-jwt"],
    ["JWT con cabecera corrupta", "Bearer AAAA.BBBB.CCCC"],
  ])("cabecera mal formada (%s) → 401", async (_name, header) => {
    mockDiscogs();
    const response = await call(PROTECTED, { headers: { Authorization: header } });
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });

  it("token válido → 200 y se consulta el JWKS de Google", async () => {
    mockDiscogs();
    const response = await call(PROTECTED, { headers: await authHeader() });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ results: [{ id: 45467, name: "Pink Floyd" }] });
    expect(outbound.filter((entry) => entry.url.href === FIREBASE_JWKS_URL)).toHaveLength(1);
  });

  it("el JWKS se guarda en memoria: dos peticiones, una sola descarga", async () => {
    mockDiscogs();
    const headers = await authHeader();
    expect((await call(PROTECTED, { headers })).status).toBe(200);
    expect((await call(PROTECTED, { headers })).status).toBe(200);
    expect(outbound.filter((entry) => entry.url.href === FIREBASE_JWKS_URL)).toHaveLength(1);
  });

  it.each([
    ["aud de otro proyecto", { claims: { aud: "otro-proyecto" } }],
    ["iss de otro proyecto", { claims: { iss: "https://securetoken.google.com/otro-proyecto" } }],
    ["iss que no es securetoken", { claims: { iss: "https://accounts.google.com" } }],
    ["caducado", { claims: { exp: Math.floor(Date.now() / 1000) - 600 } }],
    ["sin exp", { claims: { exp: undefined } }],
    ["sin sub", { claims: { sub: undefined } }],
    ["sub vacío", { claims: { sub: "" } }],
    ["firmado con otra clave", { foreignKey: true }],
    ["kid desconocido", { kid: "clave-que-no-existe" }],
  ])("token rechazado (%s) → 401", async (_name, options) => {
    mockDiscogs();
    const response = await call(PROTECTED, { headers: await authHeader(options) });
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });

  it("un token con alg distinto de RS256 se rechaza", async () => {
    mockDiscogs();
    // Mismo contenido que un token válido, pero declarando `alg: none`.
    const [, payload] = (await makeToken()).split(".");
    const header = btoa(JSON.stringify({ alg: "none", kid: "test-key-1" })).replace(/=+$/, "");
    const response = await call(PROTECTED, { headers: { Authorization: `Bearer ${header}.${payload}.` } });
    expect(response.status).toBe(401);
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });

  it("si Google no entrega las claves → 502 upstream_error (no 401)", async () => {
    mockDiscogs();
    breakJwks();
    const response = await call(PROTECTED, { headers: await authHeader() });
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });
});

describe("modo emulador (AUTH_EMULATOR)", () => {
  const emulatorOn = { AUTH_EMULATOR: "true" };

  it("apagado (por defecto): un token sin firma del emulador → 401", async () => {
    mockDiscogs();
    const response = await call(PROTECTED, { headers: { Authorization: `Bearer ${makeEmulatorToken()}` } });
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });

  it("solo el valor exacto \"true\" lo activa", async () => {
    mockDiscogs();
    const headers = { Authorization: `Bearer ${makeEmulatorToken()}` };
    for (const value of ["1", "TRUE", "yes", ""]) {
      const response = await call(PROTECTED, { headers, env: { AUTH_EMULATOR: value } });
      expect(response.status, `AUTH_EMULATOR=${JSON.stringify(value)}`).toBe(401);
    }
  });

  it("encendido: acepta el token sin firma y no pide el JWKS", async () => {
    mockDiscogs();
    const response = await call(PROTECTED, {
      headers: { Authorization: `Bearer ${makeEmulatorToken()}` },
      env: emulatorOn,
    });
    expect(response.status).toBe(200);
    expect(outbound.filter((entry) => entry.url.href === FIREBASE_JWKS_URL)).toHaveLength(0);
  });

  it.each([
    ["aud incorrecto", { claims: { aud: "otro-proyecto" } }],
    ["iss incorrecto", { claims: { iss: "https://securetoken.google.com/otro-proyecto" } }],
    ["sin sub", { claims: { sub: undefined } }],
    ["caducado", { claims: { exp: Math.floor(Date.now() / 1000) - 600 } }],
  ])("encendido: sigue validando los claims (%s) → 401", async (_name, options) => {
    mockDiscogs();
    const response = await call(PROTECTED, {
      headers: { Authorization: `Bearer ${makeEmulatorToken(options)}` },
      env: emulatorOn,
    });
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
  });

  it("encendido pero en un host público: se ignora y se exige la firma", async () => {
    mockDiscogs();
    const response = await call(PROTECTED, {
      headers: { Authorization: `Bearer ${makeEmulatorToken()}` },
      env: emulatorOn,
      base: "https://waxhub-bff.example.workers.dev",
    });
    expect(response.status).toBe(401);
    expect(callsTo("api.discogs.com")).toHaveLength(0);
  });

  it("encendido: expone email_verified del token (una subida sin verificar → 403)", async () => {
    const response = await call("/v1/media/covers", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${makeEmulatorToken({ emailVerified: false })}`,
        "Content-Type": "image/png",
      },
      body: new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      env: emulatorOn,
    });
    expect(response.status).toBe(403);
    expect(await errorCode(response)).toBe("forbidden");
  });
});

describe("límite de peticiones por usuario", () => {
  it(`tras ${RATE_LIMIT_CAPACITY} peticiones seguidas → 429 rate_limited con Retry-After`, async () => {
    mockDiscogs();
    const headers = await authHeader({ uid: "usuario-insistente" });
    for (let i = 0; i < RATE_LIMIT_CAPACITY; i++) {
      const response = await call(PROTECTED, { headers });
      expect(response.status).toBe(200);
    }
    const limited = await call(PROTECTED, { headers });
    expect(limited.status).toBe(429);
    expect(Number(limited.headers.get("Retry-After"))).toBeGreaterThanOrEqual(1);
    expect(await errorCode(limited)).toBe("rate_limited");

    // El límite es por usuario: otro uid sigue pasando.
    const other = await call(PROTECTED, { headers: await authHeader({ uid: "otro-usuario" }) });
    expect(other.status).toBe(200);
  });
});
