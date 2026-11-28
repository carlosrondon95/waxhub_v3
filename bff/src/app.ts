import { Hono } from "hono";
import { HTTPException } from "hono/http-exception";
import type { AppEnv } from "./env";
import { cors } from "./lib/cors";
import { ApiError, errorResponse } from "./lib/errors";
import { discogs } from "./routes/discogs";
import { img } from "./routes/img";
import { media } from "./routes/media";
import { shops } from "./routes/shops";

/**
 * BFF de WaxHub. Esta app no sabe en qué plataforma corre: recibe la
 * configuración y las piezas de plataforma (almacén de imágenes, caché, purga
 * del CDN) en cada petición. En producción la invoca la función de Netlify
 * `netlify/functions/api.mts`; en los tests, `test/helpers.ts`.
 *
 *   GET    /health                          público
 *   GET    /v1/discogs/artists?q=           token
 *   GET    /v1/discogs/releases?artistId=&q= token
 *   GET    /v1/discogs/releases/:id         token
 *   GET    /v1/shops?lat=&lng=&radius=      token
 *   GET    /v1/img?u=                       público (solo imágenes de Discogs)
 *   PUT    /v1/media/avatar                 token + correo verificado
 *   POST   /v1/media/covers                 token + correo verificado
 *   DELETE /v1/media/covers/:uid/:file      token (solo el dueño)
 *   DELETE /v1/media                        token
 *   GET    /v1/media/{avatars|covers}/:uid/:file   público
 */
const app = new Hono<AppEnv>();

app.use("*", cors);

app.get("/health", (c) => c.json({ ok: true }));

app.route("/v1/discogs", discogs);
app.route("/v1/shops", shops);
app.route("/v1/img", img);
app.route("/v1/media", media);

app.notFound(() => errorResponse("not_found", "Ruta no encontrada."));

// Todas las respuestas de error salen de aquí con la forma del contrato.
app.onError((error) => {
  if (error instanceof ApiError) return error.toResponse();

  if (error instanceof HTTPException) {
    if (error.status === 404) return errorResponse("not_found", "Ruta no encontrada.");
    if (error.status === 413) return errorResponse("payload_too_large", "La petición es demasiado grande.");
    if (error.status >= 400 && error.status < 500) return errorResponse("bad_request", "Petición no válida.");
  }

  // Error inesperado: se registra el detalle, pero al cliente solo le llega un mensaje genérico.
  console.error("Error no controlado:", error);
  return errorResponse("upstream_error", "Error interno del servidor.", { status: 500 });
});

export default app;
