import { describe, expect, it } from "vitest";
import { isOriginAllowed, parseAllowedOrigins } from "../src/lib/cors";
import type { Env } from "../src/env";
import { authHeader, call, callsTo, errorCode, json, mockHost, outbound } from "./helpers";

const WEB_APP = "https://waxhub95.web.app";
const FIREBASE_APP = "https://waxhub95.firebaseapp.com";

describe("CORS en rutas JSON", () => {
  it.each([[WEB_APP], [FIREBASE_APP], ["http://localhost:5000"], ["http://localhost:53124"], ["http://localhost"]])(
    "origen permitido %s → se devuelve en Access-Control-Allow-Origin",
    async (origin) => {
      const response = await call("/health", { headers: { Origin: origin } });
      expect(response.status).toBe(200);
      expect(response.headers.get("Access-Control-Allow-Origin")).toBe(origin);
      expect(response.headers.get("Vary")).toContain("Origin");
    },
  );

  it.each([
    ["https://evil.example"],
    ["https://waxhub95.web.app.evil.example"],
    ["https://evil-waxhub95.web.app"],
    ["http://waxhub95.web.app"],
    ["https://localhost:5000"],
    ["http://localhost.evil.example"],
    ["http://localhost:5000.evil.example"],
    ["null"],
  ])("origen no permitido %s → 403 forbidden sin cabeceras CORS", async (origin) => {
    const response = await call("/health", { headers: { Origin: origin } });
    expect(response.status).toBe(403);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
    expect(await errorCode(response)).toBe("forbidden");
  });

  it("sin cabecera Origin (app Android, curl) → pasa sin cabeceras CORS", async () => {
    const response = await call("/health");
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
  });

  it("un origen no permitido se corta antes de autenticar o llamar a servicios externos", async () => {
    mockHost("api.discogs.com", () => json({ results: [] }));
    const response = await call("/v1/discogs/artists?q=cors%20denegado", {
      headers: { ...(await authHeader()), Origin: "https://evil.example" },
    });
    expect(response.status).toBe(403);
    expect(outbound).toHaveLength(0);
  });

  it("una respuesta correcta a un origen permitido lleva sus cabeceras CORS", async () => {
    mockHost("api.discogs.com", () => json({ results: [{ id: 1, title: "Neu!" }] }));
    const response = await call("/v1/discogs/artists?q=cors%20permitido", {
      headers: { ...(await authHeader()), Origin: WEB_APP },
    });
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe(WEB_APP);
    expect(callsTo("api.discogs.com")).toHaveLength(1);
  });

  it("también los errores llevan CORS, para que la web pueda leer el código", async () => {
    const unauthorized = await call("/v1/shops?lat=1&lng=1", { headers: { Origin: WEB_APP } });
    expect(unauthorized.status).toBe(401);
    expect(unauthorized.headers.get("Access-Control-Allow-Origin")).toBe(WEB_APP);
    expect(await errorCode(unauthorized)).toBe("unauthorized");

    const missing = await call("/v1/no-existe", { headers: { Origin: "http://localhost:8080" } });
    expect(missing.status).toBe(404);
    expect(missing.headers.get("Access-Control-Allow-Origin")).toBe("http://localhost:8080");
  });

  it("Retry-After es legible desde la web (Access-Control-Expose-Headers)", async () => {
    mockHost("api.discogs.com", () => new Response("", { status: 429, headers: { "Retry-After": "30" } }));
    const response = await call("/v1/discogs/artists?q=cors%20limite", {
      headers: { ...(await authHeader()), Origin: WEB_APP },
    });
    expect(response.status).toBe(429);
    expect(response.headers.get("Retry-After")).toBe("30");
    expect(response.headers.get("Access-Control-Expose-Headers")).toContain("Retry-After");
  });
});

describe("preflight (OPTIONS)", () => {
  it.each([
    ["GET", "/v1/discogs/artists?q=abc"],
    ["PUT", "/v1/media/avatar"],
    ["POST", "/v1/media/covers"],
    ["DELETE", "/v1/media/covers/uid123/00000000-0000-0000-0000-000000000000.png"],
    ["DELETE", "/v1/media"],
  ])("origen permitido, %s %s → 204 con Authorization y Content-Type", async (method, path) => {
    const response = await call(path, {
      method: "OPTIONS",
      headers: {
        Origin: WEB_APP,
        "Access-Control-Request-Method": method,
        "Access-Control-Request-Headers": "authorization, content-type",
      },
    });
    expect(response.status).toBe(204);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe(WEB_APP);
    expect(response.headers.get("Access-Control-Allow-Methods")).toContain(method);
    const allowedHeaders = response.headers.get("Access-Control-Allow-Headers")?.toLowerCase() ?? "";
    expect(allowedHeaders).toContain("authorization");
    expect(allowedHeaders).toContain("content-type");
    expect(response.headers.get("Access-Control-Max-Age")).toBe("86400");
    // El preflight no lleva token: no puede exigirse autenticación.
    expect(outbound).toHaveLength(0);
  });

  it("origen no permitido → 403 sin cabeceras CORS", async () => {
    const response = await call("/v1/media/avatar", {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example", "Access-Control-Request-Method": "PUT" },
    });
    expect(response.status).toBe(403);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
    expect(response.headers.get("Access-Control-Allow-Methods")).toBeNull();
  });
});

describe("rutas públicas de imágenes", () => {
  it("GET /v1/img responde con * a cualquier origen", async () => {
    mockHost("i.discogs.com", () => new Response(new Uint8Array([0xff, 0xd8, 0xff]), { headers: { "Content-Type": "image/jpeg" } }));
    const response = await call(`/v1/img?u=${encodeURIComponent("https://i.discogs.com/cors.jpg")}`, {
      headers: { Origin: "https://evil.example" },
    });
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("*");
  });

  it("los errores de lectura de media también son legibles desde cualquier origen", async () => {
    const response = await call("/v1/media/avatars/nadie/00000000000000000000000000000000.jpg", {
      headers: { Origin: "https://evil.example" },
    });
    expect(response.status).toBe(404);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("*");
  });

  it("las escrituras bajo /v1/media NO son públicas: origen no permitido → 403", async () => {
    const response = await call("/v1/media/covers/uid123/00000000-0000-0000-0000-000000000000.png", {
      method: "DELETE",
      headers: { ...(await authHeader({ uid: "uid123" })), Origin: "https://evil.example" },
    });
    expect(response.status).toBe(403);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
  });
});

describe("ALLOWED_ORIGINS", () => {
  const withOrigins = (value: string) => ({ ALLOWED_ORIGINS: value }) as Env;

  it("admite espacios, barras finales y entradas vacías en la lista", () => {
    expect(parseAllowedOrigins(" https://a.example/ , ,https://b.example ")).toEqual([
      "https://a.example",
      "https://b.example",
    ]);
    expect(parseAllowedOrigins(undefined)).toEqual([]);
  });

  it("la lista es configurable y localhost se acepta siempre", async () => {
    const env = withOrigins("https://mi-dominio.example");
    expect(isOriginAllowed("https://mi-dominio.example", env)).toBe(true);
    expect(isOriginAllowed(WEB_APP, env)).toBe(false);
    expect(isOriginAllowed("http://localhost:1234", env)).toBe(true);
    expect(isOriginAllowed("http://127.0.0.1:1234", env)).toBe(true);

    const allowed = await call("/health", { headers: { Origin: "https://mi-dominio.example" }, env });
    expect(allowed.headers.get("Access-Control-Allow-Origin")).toBe("https://mi-dominio.example");
    const denied = await call("/health", { headers: { Origin: WEB_APP }, env });
    expect(denied.status).toBe(403);
  });

  it("con la lista vacía solo queda localhost", () => {
    const env = withOrigins("");
    expect(isOriginAllowed(WEB_APP, env)).toBe(false);
    expect(isOriginAllowed("http://localhost:3000", env)).toBe(true);
  });
});

describe("mismo origen (la web y el BFF comparten sitio en Netlify)", () => {
  const SITE = "https://waxhub.example.netlify.app";
  // Sin ALLOWED_ORIGINS: es el caso real del sitio desplegado.
  const env = { ALLOWED_ORIGINS: "" };
  const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00]);

  it("una subida desde la propia web (el navegador envía Origin en PUT/POST) se acepta", async () => {
    const response = await call("/v1/media/covers", {
      method: "POST",
      headers: { ...(await authHeader({ uid: "web-mismo-origen" })), Origin: SITE, "Content-Type": "image/png" },
      body: PNG,
      base: SITE,
      env,
    });
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe(SITE);
  });

  it("un borrado desde la propia web se acepta", async () => {
    const response = await call("/v1/media", {
      method: "DELETE",
      headers: { ...(await authHeader({ uid: "web-mismo-origen-2" })), Origin: SITE },
      base: SITE,
      env,
    });
    expect(response.status).toBe(204);
  });

  it("vale para cualquier dominio del sitio (previews, dominio propio) sin configurar nada", async () => {
    for (const site of ["https://deploy-preview-7--waxhub.example.netlify.app", "https://waxhub.example.com"]) {
      const response = await call("/health", { headers: { Origin: site }, base: site, env });
      expect(response.status, site).toBe(200);
      expect(response.headers.get("Access-Control-Allow-Origin")).toBe(site);
    }
  });

  it("otro sitio web sigue recibiendo 403 aunque la petición sea al sitio real", async () => {
    for (const origin of ["https://evil.example", "https://waxhub.example.netlify.app.evil.example", "http://waxhub.example.netlify.app"]) {
      const response = await call("/v1/media", {
        method: "DELETE",
        headers: { ...(await authHeader({ uid: "victima-cors" })), Origin: origin },
        base: SITE,
        env,
      });
      expect(response.status, origin).toBe(403);
      expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
    }
  });

  it("isOriginAllowed reconoce el mismo origen por la URL de la petición o por la cabecera Host", () => {
    const config = { ALLOWED_ORIGINS: "" };
    expect(isOriginAllowed(SITE, config, { url: `${SITE}/v1/media` })).toBe(true);
    // Si la plataforma entregara una URL interna, la cabecera Host identifica el sitio.
    expect(isOriginAllowed(SITE, config, { url: "http://interno:3000/v1/media", host: "waxhub.example.netlify.app" })).toBe(true);
    expect(isOriginAllowed("https://evil.example", config, { url: `${SITE}/v1/media`, host: "waxhub.example.netlify.app" })).toBe(false);
    // Solo https cuenta como mismo sitio a través de Host.
    expect(isOriginAllowed("http://waxhub.example.netlify.app", config, { url: "http://interno:3000/", host: "waxhub.example.netlify.app" })).toBe(false);
    expect(isOriginAllowed(SITE, config)).toBe(false);
    expect(isOriginAllowed(SITE, config, { url: "no es una url", host: "" })).toBe(false);
  });

  it("sin ALLOWED_ORIGINS, los antiguos orígenes de Firebase Hosting ya no pasan", async () => {
    const response = await call("/health", { headers: { Origin: WEB_APP }, base: SITE, env });
    expect(response.status).toBe(403);
  });

  it("localhost sigue pudiendo llamar al BFF desplegado (flutter run -d chrome)", async () => {
    const response = await call("/health", { headers: { Origin: "http://localhost:53999" }, base: SITE, env });
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("http://localhost:53999");
  });
});
