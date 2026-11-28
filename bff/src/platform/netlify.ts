import type { BlobStore, CdnPurger, ResponseCache } from "../platform";

/**
 * Adaptadores de Netlify para las interfaces de `platform.ts`.
 *
 * No importan los SDK directamente: reciben el cliente ya creado (o una función
 * que lo crea), así el punto de entrada decide cómo abrirlo y los tests pueden
 * comprobar los adaptadores con clientes simulados.
 */

/** Parte del cliente de Netlify Blobs (`Store`) que usa el BFF. */
export interface NetlifyBlobsClient {
  set(key: string, data: ArrayBuffer, options: { metadata: Record<string, unknown> }): Promise<unknown>;
  getWithMetadata(
    key: string,
    options: { type: "arrayBuffer" },
  ): Promise<{ data: ArrayBuffer | null; metadata: Record<string, unknown> } | null>;
  delete(key: string): Promise<void>;
  list(options: { prefix: string }): Promise<{ blobs: { key: string }[] }>;
}

/**
 * Almacén de imágenes sobre Netlify Blobs. El tipo de contenido va como
 * metadato del objeto. El cliente se abre en el primer uso de cada petición:
 * las rutas que no tocan imágenes no dependen de Blobs.
 */
export function createBlobStore(open: () => NetlifyBlobsClient): BlobStore {
  let client: NetlifyBlobsClient | undefined;
  const store = () => (client ??= open());

  return {
    async put(key, data, contentType) {
      // Copia a un ArrayBuffer propio: Blobs no acepta vistas (`Uint8Array`).
      const copy = new Uint8Array(data.byteLength);
      copy.set(data);
      await store().set(key, copy.buffer, { metadata: { contentType } });
    },
    async get(key) {
      const found = await store().getWithMetadata(key, { type: "arrayBuffer" });
      if (found === null || found.data === null) return null;
      const contentType = found.metadata?.contentType;
      return { data: found.data, contentType: typeof contentType === "string" ? contentType : null };
    },
    async delete(key) {
      await store().delete(key);
    },
    async list(prefix) {
      const { blobs } = await store().list({ prefix });
      return blobs.map((blob) => blob.key);
    },
  };
}

/** Parte de la Cache API (`Cache`) que usa el BFF. */
export interface CacheApiClient {
  match(key: string): Promise<Response | undefined>;
  put(key: string, response: Response): Promise<void>;
}

/** Caché de respuestas sobre la Cache API de las funciones de Netlify. */
export function createResponseCache(open: () => Promise<CacheApiClient>): ResponseCache {
  let opened: Promise<CacheApiClient> | undefined;
  const cache = () => (opened ??= open());

  return {
    async match(key) {
      return (await cache()).match(key);
    },
    async put(key, response) {
      await (await cache()).put(key, response);
    },
  };
}

/**
 * Purga del CDN por etiquetas. Con `enabled: false` no hace nada (en local no
 * hay CDN que purgar).
 */
export function createCdnPurger(purge: (tags: string[]) => Promise<void>, enabled: boolean): CdnPurger {
  return {
    async purgeTags(tags) {
      if (!enabled || tags.length === 0) return;
      await purge(tags);
    },
  };
}
