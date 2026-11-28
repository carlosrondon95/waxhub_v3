/**
 * Piezas que dependen de la plataforma (hoy Netlify), detrás de interfaces
 * pequeñas. La app de Hono solo conoce estas interfaces: en producción se le
 * pasan los adaptadores de `platform/netlify.ts` y en los tests, dobles en memoria.
 */

/** Imagen guardada junto con su tipo de contenido. */
export interface StoredBlob {
  data: ArrayBuffer;
  contentType: string | null;
}

/** Almacén de imágenes de usuario (avatares y portadas). */
export interface BlobStore {
  put(key: string, data: Uint8Array, contentType: string): Promise<void>;
  /** `null` si la clave no existe. */
  get(key: string): Promise<StoredBlob | null>;
  /** Borrar una clave inexistente no es un error. */
  delete(key: string): Promise<void>;
  /** Todas las claves que empiezan por `prefix`. */
  list(prefix: string): Promise<string[]>;
}

/**
 * Caché de respuestas ya calculadas (Discogs, tiendas, portadas).
 * La clave es una URL sintética; la duración sale del `Cache-Control: max-age`
 * de la respuesta que se guarda.
 */
export interface ResponseCache {
  match(key: string): Promise<Response | undefined>;
  put(key: string, response: Response): Promise<void>;
}

/** Invalidación de lo que el CDN tenga cacheado bajo unas etiquetas. */
export interface CdnPurger {
  purgeTags(tags: string[]): Promise<void>;
}
