import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

/**
 * Cableado del punto de entrada con los SDK de Netlify.
 *
 * Aquí se sustituyen `@netlify/blobs` y `@netlify/cache` por dobles para
 * comprobar que la función los usa como debe (store `media` con consistencia
 * fuerte, caché de respuestas, purga del CDN) pasando por la app real.
 */
const sdk = vi.hoisted(() => {
  const objects = new Map<string, { data: ArrayBuffer; metadata: Record<string, unknown> }>();
  const cached = new Map<string, Response>();

  const store = {
    set: vi.fn(async (key: string, data: ArrayBuffer, options: { metadata: Record<string, unknown> }) => {
      objects.set(key, { data, metadata: options.metadata });
    }),
    getWithMetadata: vi.fn(async (key: string) => objects.get(key) ?? null),
    delete: vi.fn(async (key: string) => {
      objects.delete(key);
    }),
    list: vi.fn(async ({ prefix }: { prefix: string }) => ({
      blobs: [...objects.keys()].filter((key) => key.startsWith(prefix)).map((key) => ({ key, etag: "e" })),
      directories: [],
    })),
  };
  const cache = {
    match: vi.fn(async (key: string) => cached.get(key)?.clone()),
    put: vi.fn(async (key: string, response: Response) => {
      cached.set(key, response);
    }),
  };

  return {
    objects,
    cached,
    store,
    cache,
    getStore: vi.fn(() => store),
    openCache: vi.fn(async () => cache),
    purgeCache: vi.fn(async (_options: { tags: string[] }) => undefined),
  };
});

vi.mock("@netlify/blobs", () => ({ getStore: sdk.getStore }));
vi.mock("@netlify/cache", () => ({ caches: { open: sdk.openCache }, purgeCache: sdk.purgeCache }));

import handler from "../netlify/functions/api.mts";
import { authHeader, callsTo, mockHost } from "./helpers";

const SITE = "https://waxhub.example.netlify.app";
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x01, 0x02]);

/** Promesas que la función deja en segundo plano con `context.waitUntil`. */
let background: Promise<unknown>[] = [];
const waitUntil = vi.fn((promise: Promise<unknown>) => void background.push(promise));

async function invoke(path: string, init: RequestInit = {}): Promise<Response> {
  const context = { waitUntil } as unknown as Parameters<typeof handler>[1];
  const response = await handler(new Request(`${SITE}${path}`, init), context);
  await Promise.all(background);
  return response;
}

async function uploadCover(uid: string): Promise<string> {
  const response = await invoke("/v1/media/covers", {
    method: "POST",
    headers: { ...(await authHeader({ uid })), "Content-Type": "image/png" },
    body: PNG,
  });
  expect(response.status).toBe(200);
  return ((await response.json()) as { url: string }).url;
}

beforeEach(() => {
  background = [];
  sdk.objects.clear();
  sdk.cached.clear();
  vi.clearAllMocks();
  // Como en producción: sin las variables que define `netlify dev`.
  vi.stubEnv("NETLIFY_DEV", "");
  vi.stubEnv("NETLIFY_LOCAL", "");
});

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("media en Netlify Blobs", () => {
  it("usa el store `media` con consistencia fuerte y guarda el tipo como metadato", async () => {
    const url = await uploadCover("blobs-u1");

    expect(sdk.getStore).toHaveBeenCalledWith({ name: "media", consistency: "strong" });
    const key = url.slice(`${SITE}/v1/media/`.length);
    expect(key).toMatch(/^covers\/blobs-u1\/[0-9a-f-]{36}\.png$/);
    const saved = sdk.objects.get(key);
    expect([...new Uint8Array(saved?.data ?? new ArrayBuffer(0))]).toEqual([...PNG]);
    expect(saved?.metadata).toEqual({ contentType: "image/png" });
  });

  it("una imagen recién subida se lee de inmediato por su URL pública", async () => {
    const url = await uploadCover("blobs-u2");
    const response = await invoke(url.slice(SITE.length));

    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe("image/png");
    expect(response.headers.get("Cache-Control")).toBe("public, max-age=31536000, immutable");
    expect([...new Uint8Array(await response.arrayBuffer())]).toEqual([...PNG]);
    expect(sdk.store.getWithMetadata).toHaveBeenCalledWith(expect.stringContaining("covers/blobs-u2/"), {
      type: "arrayBuffer",
    });
  });

  it("las rutas que no tocan imágenes no abren el store", async () => {
    expect((await invoke("/health")).status).toBe(200);
    expect((await invoke("/v1/discogs/artists?q=bowie")).status).toBe(401);
    expect(sdk.getStore).not.toHaveBeenCalled();
  });
});

describe("purga del CDN", () => {
  it("en producción, borrar purga las etiquetas con purgeCache", async () => {
    const uid = "purga-u1";
    const url = await uploadCover(uid);
    const file = url.slice(url.lastIndexOf("/") + 1, url.lastIndexOf("."));

    const deleted = await invoke(url.slice(SITE.length), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(deleted.status).toBe(204);
    expect(sdk.purgeCache).toHaveBeenCalledWith({ tags: [`media-file-${file}`] });

    const all = await invoke("/v1/media", { method: "DELETE", headers: await authHeader({ uid }) });
    expect(all.status).toBe(204);
    expect(sdk.purgeCache).toHaveBeenLastCalledWith({ tags: [`media-user-${uid}`] });
  });

  it("bajo `netlify dev` no se llama a la purga (no hay CDN)", async () => {
    vi.stubEnv("NETLIFY_DEV", "true");
    const uid = "purga-local";
    const url = await uploadCover(uid);
    const deleted = await invoke(url.slice(SITE.length), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(deleted.status).toBe(204);
    expect(sdk.purgeCache).not.toHaveBeenCalled();
  });
});

describe("caché de respuestas (Cache API de Netlify)", () => {
  const target = "https://i.discogs.com/entrada-netlify.jpg";
  const path = `/v1/img?u=${encodeURIComponent(target)}`;

  it("guarda la respuesta con su max-age, en segundo plano, y la reutiliza", async () => {
    mockHost("i.discogs.com", () => new Response(new Uint8Array([0xff, 0xd8, 0xff]), { headers: { "Content-Type": "image/jpeg" } }));

    const first = await invoke(path);
    expect(first.status).toBe(200);
    expect(sdk.openCache).toHaveBeenCalledWith("waxhub-bff");
    // La escritura no retrasa la respuesta: se entrega a `context.waitUntil`.
    expect(waitUntil).toHaveBeenCalledTimes(1);

    const [key, stored] = sdk.cache.put.mock.calls[0] ?? [];
    expect(key).toBe(`https://edge-cache.waxhub.internal/img?u=${encodeURIComponent(target)}`);
    // La Cache API de Netlify exige `max-age` y un estado 2xx para guardar la respuesta.
    expect(stored?.status).toBe(200);
    expect(stored?.headers.get("Cache-Control")).toBe("public, max-age=86400");

    const second = await invoke(path);
    expect(second.status).toBe(200);
    expect([...new Uint8Array(await second.arrayBuffer())]).toEqual([0xff, 0xd8, 0xff]);
    expect(callsTo("i.discogs.com")).toHaveLength(1);
  });

  it("si la Cache API falla, la petición sigue adelante", async () => {
    mockHost("i.discogs.com", () => new Response(new Uint8Array([0xff, 0xd8, 0xff]), { headers: { "Content-Type": "image/jpeg" } }));
    sdk.openCache.mockRejectedValueOnce(new Error("cache caída"));

    const response = await invoke(path);
    expect(response.status).toBe(200);
  });
});
