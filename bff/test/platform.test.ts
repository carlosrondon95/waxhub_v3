import { describe, expect, it, vi } from "vitest";
import handler, { config as functionConfig } from "../netlify/functions/api.mts";
import { DEFAULT_FIREBASE_PROJECT_ID, DEFAULT_USER_AGENT, readConfig } from "../src/config";
import {
  DISCOGS_TIMEOUT_MS,
  FUNCTION_TIME_LIMIT_MS,
  IMG_TOTAL_BUDGET_MS,
  JWKS_TIMEOUT_MS,
  OVERPASS_FETCH_TIMEOUT_MS,
  OVERPASS_TOTAL_BUDGET_MS,
} from "../src/lib/timeouts";
import {
  createBlobStore,
  createCdnPurger,
  createResponseCache,
  type CacheApiClient,
  type NetlifyBlobsClient,
} from "../src/platform/netlify";
import { errorCode, makeToken } from "./helpers";

describe("configuración por variables de entorno", () => {
  it("sin variables usa los valores por defecto", () => {
    expect(readConfig({})).toEqual({
      FIREBASE_PROJECT_ID: "waxhub95",
      ALLOWED_ORIGINS: "",
      USER_AGENT: "WaxHub/2.0",
      AUTH_EMULATOR: "",
      DISCOGS_KEY: "",
      DISCOGS_SECRET: "",
    });
    expect(DEFAULT_FIREBASE_PROJECT_ID).toBe("waxhub95");
    expect(DEFAULT_USER_AGENT).toBe("WaxHub/2.0");
  });

  it("lee cada variable y recorta espacios", () => {
    expect(
      readConfig({
        FIREBASE_PROJECT_ID: " otro-proyecto ",
        ALLOWED_ORIGINS: "https://a.example, https://b.example",
        USER_AGENT: "MiApp/1.0",
        AUTH_EMULATOR: "true",
        DISCOGS_KEY: " clave ",
        DISCOGS_SECRET: "secreto",
        OTRA_VARIABLE: "se ignora",
      }),
    ).toEqual({
      FIREBASE_PROJECT_ID: "otro-proyecto",
      ALLOWED_ORIGINS: "https://a.example, https://b.example",
      USER_AGENT: "MiApp/1.0",
      AUTH_EMULATOR: "true",
      DISCOGS_KEY: "clave",
      DISCOGS_SECRET: "secreto",
    });
  });

  it("una variable vacía cuenta como no definida", () => {
    const config = readConfig({ FIREBASE_PROJECT_ID: "", USER_AGENT: "   " });
    expect(config.FIREBASE_PROJECT_ID).toBe("waxhub95");
    expect(config.USER_AGENT).toBe("WaxHub/2.0");
  });
});

describe("tiempos máximos frente al límite de ejecución de Netlify", () => {
  it("el peor caso de cada ruta queda por debajo del límite, con margen", () => {
    const margin = 5_000;
    // Tiendas: verificar el token (descarga del JWKS) + agotar Overpass y sus espejos.
    expect(JWKS_TIMEOUT_MS + OVERPASS_TOTAL_BUDGET_MS).toBeLessThanOrEqual(FUNCTION_TIME_LIMIT_MS - margin);
    // Discogs: verificar el token + una llamada.
    expect(JWKS_TIMEOUT_MS + DISCOGS_TIMEOUT_MS).toBeLessThanOrEqual(FUNCTION_TIME_LIMIT_MS - margin);
    // Portadas (ruta pública): todas las redirecciones juntas.
    expect(IMG_TOTAL_BUDGET_MS).toBeLessThanOrEqual(FUNCTION_TIME_LIMIT_MS - margin);
    // Caben al menos dos intentos completos de Overpass (principal + un espejo).
    expect(OVERPASS_TOTAL_BUDGET_MS).toBeGreaterThanOrEqual(2 * OVERPASS_FETCH_TIMEOUT_MS);
    // Se diseña para el límite más estricto conocido (30 s), no para los 60 s de la documentación.
    expect(FUNCTION_TIME_LIMIT_MS).toBeLessThanOrEqual(30_000);
  });
});

describe("adaptador de Netlify Blobs", () => {
  function fakeClient() {
    const objects = new Map<string, { data: ArrayBuffer; metadata: Record<string, unknown> }>();
    const client: NetlifyBlobsClient = {
      set: vi.fn(async (key, data, options) => {
        objects.set(key, { data, metadata: options.metadata });
      }),
      getWithMetadata: vi.fn(async (key) => objects.get(key) ?? null),
      delete: vi.fn(async (key) => {
        objects.delete(key);
      }),
      list: vi.fn(async ({ prefix }) => ({
        blobs: [...objects.keys()].filter((key) => key.startsWith(prefix)).map((key) => ({ key, etag: "x" })),
      })),
    };
    return { client, objects };
  }

  it("guarda los bytes como ArrayBuffer y el tipo de contenido como metadato", async () => {
    const { client, objects } = fakeClient();
    const store = createBlobStore(() => client);

    // Una vista sobre un búfer mayor: solo deben guardarse sus bytes.
    const view = new Uint8Array([9, 9, 1, 2, 3, 9]).subarray(2, 5);
    await store.put("covers/u1/a.png", view, "image/png");

    const saved = objects.get("covers/u1/a.png");
    expect(saved?.data).toBeInstanceOf(ArrayBuffer);
    expect([...new Uint8Array(saved?.data ?? new ArrayBuffer(0))]).toEqual([1, 2, 3]);
    expect(saved?.metadata).toEqual({ contentType: "image/png" });
    expect(client.set).toHaveBeenCalledWith("covers/u1/a.png", expect.any(ArrayBuffer), {
      metadata: { contentType: "image/png" },
    });
  });

  it("lee bytes y tipo; una clave inexistente es null", async () => {
    const { client } = fakeClient();
    const store = createBlobStore(() => client);
    await store.put("avatars/u1/b.jpg", new Uint8Array([7, 8]), "image/jpeg");

    const found = await store.get("avatars/u1/b.jpg");
    expect([...new Uint8Array(found?.data ?? new ArrayBuffer(0))]).toEqual([7, 8]);
    expect(found?.contentType).toBe("image/jpeg");
    expect(client.getWithMetadata).toHaveBeenCalledWith("avatars/u1/b.jpg", { type: "arrayBuffer" });
    expect(await store.get("avatars/u1/no-existe.jpg")).toBeNull();
  });

  it("un objeto sin metadato de tipo devuelve contentType null", async () => {
    const { client, objects } = fakeClient();
    objects.set("covers/u1/viejo.png", { data: new ArrayBuffer(1), metadata: {} });
    objects.set("covers/u1/raro.png", { data: new ArrayBuffer(1), metadata: { contentType: 42 } });
    const store = createBlobStore(() => client);
    expect((await store.get("covers/u1/viejo.png"))?.contentType).toBeNull();
    expect((await store.get("covers/u1/raro.png"))?.contentType).toBeNull();
  });

  it("lista por prefijo y borra", async () => {
    const { client } = fakeClient();
    const store = createBlobStore(() => client);
    await store.put("covers/u1/a.png", new Uint8Array([1]), "image/png");
    await store.put("covers/u1/b.png", new Uint8Array([1]), "image/png");
    await store.put("covers/u10/c.png", new Uint8Array([1]), "image/png");

    expect(await store.list("covers/u1/")).toEqual(["covers/u1/a.png", "covers/u1/b.png"]);
    expect(client.list).toHaveBeenCalledWith({ prefix: "covers/u1/" });

    await store.delete("covers/u1/a.png");
    expect(await store.list("covers/u1/")).toEqual(["covers/u1/b.png"]);
    // Borrar algo que no existe no es un error.
    await expect(store.delete("covers/u1/no-existe.png")).resolves.toBeUndefined();
  });

  it("abre el store una sola vez y solo cuando hace falta", async () => {
    const { client } = fakeClient();
    const open = vi.fn(() => client);
    const store = createBlobStore(open);
    expect(open).not.toHaveBeenCalled();
    await store.list("covers/u1/");
    await store.get("covers/u1/a.png");
    expect(open).toHaveBeenCalledTimes(1);
  });

  it("propaga el error si Blobs no está disponible (la ruta lo convierte en 502)", async () => {
    const store = createBlobStore(() => {
      throw new Error("MissingBlobsEnvironmentError");
    });
    await expect(store.get("covers/u1/a.png")).rejects.toThrow();
  });
});

describe("adaptador de la Cache API", () => {
  it("delega match y put en la caché abierta, que se abre una sola vez", async () => {
    const stored = new Map<string, Response>();
    const client: CacheApiClient = {
      match: vi.fn(async (key) => stored.get(key)?.clone()),
      put: vi.fn(async (key, response) => {
        stored.set(key, response);
      }),
    };
    const open = vi.fn(async () => client);
    const cache = createResponseCache(open);
    expect(open).not.toHaveBeenCalled();

    const key = "https://edge-cache.waxhub.internal/discogs/releases/1";
    expect(await cache.match(key)).toBeUndefined();
    await cache.put(key, new Response("hola", { headers: { "Cache-Control": "public, max-age=60" } }));
    expect(await (await cache.match(key))?.text()).toBe("hola");
    expect(open).toHaveBeenCalledTimes(1);
    expect(client.put).toHaveBeenCalledWith(key, expect.any(Response));
  });
});

describe("adaptador de purga del CDN", () => {
  it("purga las etiquetas pedidas", async () => {
    const purge = vi.fn(async () => undefined);
    await createCdnPurger(purge, true).purgeTags(["media-user-u1", "media-file-abc"]);
    expect(purge).toHaveBeenCalledWith(["media-user-u1", "media-file-abc"]);
  });

  it("sin etiquetas, o desactivado (desarrollo local), no llama a Netlify", async () => {
    const purge = vi.fn(async () => undefined);
    await createCdnPurger(purge, true).purgeTags([]);
    await createCdnPurger(purge, false).purgeTags(["media-user-u1"]);
    expect(purge).not.toHaveBeenCalled();
  });

  it("propaga el fallo de la purga (la ruta decide qué hacer)", async () => {
    const purger = createCdnPurger(async () => {
      throw new Error("429");
    }, true);
    await expect(purger.purgeTags(["media-user-u1"])).rejects.toThrow();
  });
});

describe("función de Netlify (netlify/functions/api.mts)", () => {
  // El contexto que pasa Netlify; aquí solo hace falta `waitUntil`.
  const context = { waitUntil: () => undefined } as unknown as Parameters<typeof handler>[1];

  it("declara las rutas que atiende", () => {
    expect(functionConfig).toEqual({ path: ["/v1/*", "/health"] });
  });

  it("GET /health responde sin depender de Blobs ni de la caché", async () => {
    const response = await handler(new Request("https://waxhub.example.netlify.app/health"), context);
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true });
  });

  it("una ruta protegida sin token responde 401 con la forma del contrato", async () => {
    const response = await handler(
      new Request("https://waxhub.example.netlify.app/v1/discogs/artists?q=bowie"),
      context,
    );
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
  });

  it("funciona aunque el contexto no traiga waitUntil (CLI antiguo)", async () => {
    const response = await handler(
      new Request("https://waxhub.example.netlify.app/v1/img?u=https%3A%2F%2Fexample.com%2Fa.jpg"),
      {} as unknown as Parameters<typeof handler>[1],
    );
    expect(response.status).toBe(400);
  });

  describe("reintentos del proxy de `netlify dev`", () => {
    // En local, el proxy del CLI reintenta `<ruta>.html`, `<ruta>/index.htm`… cuando
    // la función responde 403 o 404, y devuelve la última respuesta.
    const retries = ["/v1/media/covers.html", "/v1/media/covers.htm", "/v1/media/covers/index.html", "/v1/media/covers/index.htm"];

    function unverifiedUpload(path: string): Request {
      // Token del emulador con el correo sin verificar: la respuesta correcta es 403.
      const claims = { iss: "https://securetoken.google.com/waxhub95", aud: "waxhub95", sub: "dev-user", exp: Math.floor(Date.now() / 1000) + 600, email_verified: false };
      const encode = (value: unknown) => Buffer.from(JSON.stringify(value)).toString("base64url");
      return new Request(`http://localhost:8888${path}`, {
        method: "POST",
        headers: { Authorization: `Bearer ${encode({ alg: "none" })}.${encode(claims)}.`, "Content-Type": "image/png" },
        body: new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      });
    }

    it("en local, cada reintento recibe la misma respuesta que la ruta original (403, no 404)", async () => {
      vi.stubEnv("NETLIFY_DEV", "true");
      vi.stubEnv("AUTH_EMULATOR", "true");
      try {
        for (const path of ["/v1/media/covers", ...retries]) {
          const response = await handler(unverifiedUpload(path), context);
          expect(response.status, path).toBe(403);
          expect(await errorCode(response)).toBe("forbidden");
        }
        const health = await handler(new Request("http://localhost:8888/health/index.htm"), context);
        expect(await health.json()).toEqual({ ok: true });
      } finally {
        vi.unstubAllEnvs();
      }
    });

    it("en producción no se toca la ruta: esas variantes no existen (404)", async () => {
      vi.stubEnv("NETLIFY_DEV", "");
      vi.stubEnv("NETLIFY_LOCAL", "");
      try {
        for (const path of retries) {
          const response = await handler(new Request(`https://waxhub.example.netlify.app${path}`, { method: "POST" }), context);
          expect(response.status, path).toBe(404);
        }
      } finally {
        vi.unstubAllEnvs();
      }
    });
  });

  it("fuera de Netlify (sin Blobs configurado) las rutas de media responden 502, no se caen", async () => {
    // Aquí no hay entorno de Netlify: el SDK de Blobs falla al abrir el store.
    const response = await handler(
      new Request("https://waxhub.example.netlify.app/v1/media", {
        method: "DELETE",
        headers: { Authorization: `Bearer ${await makeToken({ uid: "fuera-de-netlify" })}` },
      }),
      context,
    );
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
  });
});
