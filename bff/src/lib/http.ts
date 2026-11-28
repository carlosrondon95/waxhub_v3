/**
 * Lee un cuerpo en streaming con un tope de bytes.
 * Devuelve `null` si se supera el tope (y deja de leer), para no cargar en
 * memoria cuerpos enormes aunque la cabecera `Content-Length` mienta o falte.
 */
export async function readCapped(
  body: ReadableStream<Uint8Array> | null,
  maxBytes: number,
): Promise<Uint8Array | null> {
  if (body === null) return new Uint8Array(0);

  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;

  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > maxBytes) {
      await reader.cancel().catch(() => undefined);
      return null;
    }
    chunks.push(value);
  }

  const out = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return out;
}

/** Descarta un cuerpo que no se va a leer, para liberar la conexión. */
export async function discardBody(response: Response): Promise<void> {
  try {
    await response.body?.cancel();
  } catch {
    // Sin importancia: solo es limpieza.
  }
}

/** Devuelve la cadena recortada, o `null` si no es una cadena con contenido. */
export function nonEmptyString(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed === "" ? null : trimmed;
}

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** Fuerza `https` en una URL de imagen; `null` si no es una URL http(s). */
export function forceHttps(value: unknown): string | null {
  const text = nonEmptyString(value);
  if (text === null) return null;
  if (text.startsWith("https://")) return text;
  if (text.startsWith("http://")) return `https://${text.slice("http://".length)}`;
  return null;
}
