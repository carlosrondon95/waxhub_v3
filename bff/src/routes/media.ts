import { Hono } from "hono";
import type { AppContext, AppEnv } from "../env";
import { requireAuth, requireVerifiedEmail } from "../lib/auth";
import { ApiError, badRequest, forbidden, notFound, upstreamError } from "../lib/errors";
import { readCapped } from "../lib/http";

/**
 * Imágenes pequeñas de usuario (avatar y portadas manuales) en el almacén de
 * blobs (`BlobStore`; en Netlify, el store `media` de Netlify Blobs).
 *
 * Claves:  avatars/<uid>/<aleatorio>.<ext>   y   covers/<uid>/<uuid>.<ext>
 * Cada subida crea un nombre nuevo, por eso las lecturas pueden cachearse
 * como inmutables: una imagen nueva siempre tiene una URL nueva.
 */
export const MEDIA_MAX_BYTES = 400 * 1024;

/**
 * Tiempo que el CDN de Netlify guarda una imagen. El navegador la guarda un año
 * (la URL es inmutable); el CDN solo un día, para que, si alguna vez fallara la
 * purga al borrar, una imagen eliminada no siga sirviéndose más de 24 h.
 */
export const MEDIA_CDN_TTL_SECONDS = 86_400;

interface ImageType {
  ext: "jpg" | "png" | "webp";
  /** Comprueba la firma del archivo (magic bytes). */
  matches: (bytes: Uint8Array) => boolean;
}

function startsWith(bytes: Uint8Array, signature: number[], offset = 0): boolean {
  if (bytes.byteLength < offset + signature.length) return false;
  return signature.every((byte, index) => bytes[offset + index] === byte);
}

const IMAGE_TYPES: Record<string, ImageType> = {
  "image/jpeg": { ext: "jpg", matches: (b) => startsWith(b, [0xff, 0xd8, 0xff]) },
  "image/png": { ext: "png", matches: (b) => startsWith(b, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) },
  // RIFF....WEBP
  "image/webp": {
    ext: "webp",
    matches: (b) => startsWith(b, [0x52, 0x49, 0x46, 0x46]) && startsWith(b, [0x57, 0x45, 0x42, 0x50], 8),
  },
};

const CONTENT_TYPE_BY_EXT: Record<string, string> = {
  jpg: "image/jpeg",
  png: "image/png",
  webp: "image/webp",
};

/** Los uid de Firebase son alfanuméricos; así no pueden romper la estructura de claves. */
const UID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;
const FILE_PATTERN = /^[A-Za-z0-9-]{8,64}\.(jpg|png|webp)$/;

type Folder = "avatars" | "covers";

// ───────────── Etiquetas de caché del CDN ─────────────
//
// Cada imagen servida lleva dos etiquetas. Al borrar se purgan en el CDN para
// que la imagen deje de servirse aunque estuviera cacheada.

/** Todas las imágenes de un usuario (se purga al borrar la cuenta). */
export function userCacheTag(uid: string): string {
  return `media-user-${uid}`;
}

/** Una imagen concreta; `file` es `<nombre>.<ext>`. Los nombres son aleatorios y no se repiten. */
export function fileCacheTag(file: string): string {
  return `media-file-${file.slice(0, file.lastIndexOf("."))}`;
}

/** Purga en el CDN; si falla no se deshace el borrado: el CDN caduca la copia en un día. */
async function purgeCdn(c: AppContext, tags: string[]): Promise<void> {
  if (tags.length === 0) return;
  try {
    await c.env.CDN.purgeTags(tags);
  } catch {
    console.error(`No se pudo purgar el CDN (${tags.length} etiquetas); las copias caducan solas en 24 h.`);
  }
}

// ───────────── Utilidades ─────────────

function storageError(): ApiError {
  return upstreamError("El almacenamiento de imágenes no está disponible en este momento.");
}

/** uid del token, validado para usarlo dentro de una clave del almacén. */
function ownerUid(c: AppContext): string {
  const { uid } = c.get("auth");
  if (!UID_PATTERN.test(uid)) throw forbidden("Tu cuenta no puede usar el almacenamiento de imágenes.");
  return uid;
}

/** Lee y valida el cuerpo de una subida: tipo declarado, tamaño y firma del archivo. */
async function readImageUpload(c: AppContext): Promise<{ bytes: Uint8Array; mime: string; type: ImageType }> {
  const mime = (c.req.header("Content-Type") ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
  const type = IMAGE_TYPES[mime];
  if (type === undefined) {
    throw new ApiError("unsupported_media_type", "Content-Type no admitido: usa image/jpeg, image/png o image/webp.");
  }

  const tooLarge = () => new ApiError("payload_too_large", "La imagen supera el máximo de 400 KB.");
  const declared = c.req.header("Content-Length");
  if (declared !== undefined) {
    if (!/^\d{1,12}$/.test(declared)) throw badRequest("Cabecera Content-Length no válida.");
    if (Number(declared) > MEDIA_MAX_BYTES) throw tooLarge();
  }

  const bytes = await readCapped(c.req.raw.body, MEDIA_MAX_BYTES);
  if (bytes === null) throw tooLarge();
  if (bytes.byteLength === 0) throw badRequest("El cuerpo de la petición está vacío.");
  if (!type.matches(bytes)) {
    throw new ApiError("unsupported_media_type", "El contenido no corresponde con el Content-Type declarado.");
  }
  return { bytes, mime, type };
}

async function deleteKeys(c: AppContext, keys: string[]): Promise<void> {
  const batchSize = 20;
  for (let i = 0; i < keys.length; i += batchSize) {
    await Promise.all(keys.slice(i, i + batchSize).map((key) => c.env.MEDIA.delete(key)));
  }
}

function randomHex(byteLength: number): string {
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function fileOf(key: string): string {
  return key.slice(key.lastIndexOf("/") + 1);
}

function publicUrl(c: AppContext, key: string): string {
  return `${new URL(c.req.url).origin}/v1/media/${key}`;
}

// ───────────── Rutas ─────────────

export const media = new Hono<AppEnv>();

// PUT /v1/media/avatar — sustituye el avatar del usuario.
media.put("/avatar", requireAuth, requireVerifiedEmail, async (c) => {
  const uid = ownerUid(c);
  const { bytes, mime, type } = await readImageUpload(c);
  const prefix = `avatars/${uid}/`;
  const key = `${prefix}${randomHex(16)}.${type.ext}`;

  let previous: string[];
  try {
    await c.env.MEDIA.put(key, bytes, mime);
    // Primero se guarda el nuevo y después se borran los anteriores.
    previous = (await c.env.MEDIA.list(prefix)).filter((name) => name !== key);
    await deleteKeys(c, previous);
  } catch {
    throw storageError();
  }
  await purgeCdn(c, previous.map((name) => fileCacheTag(fileOf(name))));
  return c.json({ url: publicUrl(c, key) });
});

// POST /v1/media/covers — añade una portada manual.
media.post("/covers", requireAuth, requireVerifiedEmail, async (c) => {
  const uid = ownerUid(c);
  const { bytes, mime, type } = await readImageUpload(c);
  const key = `covers/${uid}/${crypto.randomUUID()}.${type.ext}`;

  try {
    await c.env.MEDIA.put(key, bytes, mime);
  } catch {
    throw storageError();
  }
  return c.json({ url: publicUrl(c, key) });
});

// DELETE /v1/media/covers/<uid>/<file> — solo el dueño.
media.delete("/covers/:uid/:file", requireAuth, async (c) => {
  const { uid, file } = c.req.param();
  if (uid !== c.get("auth").uid) throw forbidden("Solo puedes borrar tus propias portadas.");
  if (!UID_PATTERN.test(uid) || !FILE_PATTERN.test(file)) throw badRequest("Nombre de archivo no válido.");

  try {
    await c.env.MEDIA.delete(`covers/${uid}/${file}`);
  } catch {
    throw storageError();
  }
  await purgeCdn(c, [fileCacheTag(file)]);
  return c.body(null, 204);
});

// DELETE /v1/media — borra todas las imágenes del usuario (baja de la cuenta).
media.delete("/", requireAuth, async (c) => {
  const { uid } = c.get("auth");
  // Un uid que no pasa el patrón nunca pudo subir nada: no hay nada que borrar.
  if (UID_PATTERN.test(uid)) {
    try {
      const [avatars, covers] = await Promise.all([
        c.env.MEDIA.list(`avatars/${uid}/`),
        c.env.MEDIA.list(`covers/${uid}/`),
      ]);
      await deleteKeys(c, [...avatars, ...covers]);
    } catch {
      throw storageError();
    }
    await purgeCdn(c, [userCacheTag(uid)]);
  }
  return c.body(null, 204);
});

// GET /v1/media/avatars/<uid>/<file> y /v1/media/covers/<uid>/<file> (público)
async function serve(c: AppContext, folder: Folder): Promise<Response> {
  const { uid, file } = c.req.param() as { uid: string; file: string };
  const missing = notFound("La imagen no existe.");
  if (!UID_PATTERN.test(uid) || !FILE_PATTERN.test(file)) throw missing;

  let found;
  try {
    found = await c.env.MEDIA.get(`${folder}/${uid}/${file}`);
  } catch {
    throw storageError();
  }
  if (found === null) throw missing;

  // Se sirve el tipo guardado, pero solo si es uno de los admitidos.
  const stored = found.contentType;
  const extension = file.slice(file.lastIndexOf(".") + 1);
  const contentType =
    stored !== null && stored in IMAGE_TYPES ? stored : (CONTENT_TYPE_BY_EXT[extension] ?? "application/octet-stream");

  return new Response(found.data, {
    status: 200,
    headers: {
      "Content-Type": contentType,
      "Content-Length": String(found.data.byteLength),
      "Cache-Control": "public, max-age=31536000, immutable",
      // Para el CDN de Netlify: lo cachea (también en su caché compartida) y lo
      // etiqueta para poder purgarlo cuando el usuario borra la imagen.
      "Netlify-CDN-Cache-Control": `public, max-age=${MEDIA_CDN_TTL_SECONDS}, durable`,
      "Netlify-Cache-Tag": `${userCacheTag(uid)},${fileCacheTag(file)}`,
      "Access-Control-Allow-Origin": "*",
      "Cross-Origin-Resource-Policy": "cross-origin",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

media.get("/avatars/:uid/:file", (c) => serve(c, "avatars"));
media.get("/covers/:uid/:file", (c) => serve(c, "covers"));
