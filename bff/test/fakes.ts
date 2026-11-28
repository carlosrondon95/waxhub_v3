import type { BlobStore, CdnPurger, ResponseCache, StoredBlob } from "../src/platform";

/** Almacén de imágenes en memoria. */
export class MemoryBlobStore implements BlobStore {
  private readonly blobs = new Map<string, StoredBlob>();
  /** Si se activa, toda operación falla (simula el almacén caído). */
  failing = false;

  private check(): void {
    if (this.failing) throw new Error("almacén no disponible (simulado)");
  }

  async put(key: string, data: Uint8Array, contentType: string): Promise<void> {
    this.check();
    const copy = new Uint8Array(data.byteLength);
    copy.set(data);
    this.blobs.set(key, { data: copy.buffer, contentType });
  }

  async get(key: string): Promise<StoredBlob | null> {
    this.check();
    const found = this.blobs.get(key);
    return found === undefined ? null : { data: found.data.slice(0), contentType: found.contentType };
  }

  async delete(key: string): Promise<void> {
    this.check();
    this.blobs.delete(key);
  }

  async list(prefix: string): Promise<string[]> {
    this.check();
    return [...this.blobs.keys()].filter((key) => key.startsWith(prefix)).sort();
  }
}

interface CacheEntry {
  status: number;
  headers: [string, string][];
  body: ArrayBuffer;
  expiresAt: number;
}

/**
 * Caché de respuestas en memoria. Igual que la Cache API de Netlify, la entrada
 * caduca según el `max-age` del `Cache-Control` de la respuesta guardada.
 */
export class MemoryResponseCache implements ResponseCache {
  private readonly entries = new Map<string, CacheEntry>();
  /** Si se activa, toda operación falla (la caché nunca debe romper una petición). */
  failing = false;

  async match(key: string): Promise<Response | undefined> {
    if (this.failing) throw new Error("caché no disponible (simulada)");
    const entry = this.entries.get(key);
    if (entry === undefined) return undefined;
    if (Date.now() >= entry.expiresAt) {
      this.entries.delete(key);
      return undefined;
    }
    return new Response(entry.body.slice(0), { status: entry.status, headers: entry.headers });
  }

  async put(key: string, response: Response): Promise<void> {
    if (this.failing) throw new Error("caché no disponible (simulada)");
    const maxAge = /max-age=(\d+)/.exec(response.headers.get("Cache-Control") ?? "")?.[1];
    if (maxAge === undefined) throw new Error("la respuesta cacheada necesita Cache-Control: max-age");
    this.entries.set(key, {
      status: response.status,
      headers: [...response.headers.entries()],
      body: await response.arrayBuffer(),
      expiresAt: Date.now() + Number(maxAge) * 1000,
    });
  }

  get size(): number {
    return this.entries.size;
  }
}

/** Purga del CDN que solo apunta lo que se le pide. */
export class RecordingCdnPurger implements CdnPurger {
  /** Una entrada por llamada, con las etiquetas pedidas. */
  calls: string[][] = [];
  failing = false;

  async purgeTags(tags: string[]): Promise<void> {
    this.calls.push([...tags]);
    if (this.failing) throw new Error("purga rechazada (simulada)");
  }

  get tags(): string[] {
    return this.calls.flat();
  }
}
