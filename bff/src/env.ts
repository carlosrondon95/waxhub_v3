import type { Context, MiddlewareHandler } from "hono";
import type { Config } from "./config";
import type { BlobStore, CdnPurger, ResponseCache } from "./platform";

/** Lo que recibe la app en cada petición: configuración y piezas de plataforma. */
export interface Env extends Config {
  /** Imágenes de usuario (avatares y portadas manuales). */
  MEDIA: BlobStore;
  /** Caché de respuestas de Discogs, tiendas y portadas. */
  CACHE: ResponseCache;
  /** Purga del CDN al borrar imágenes. */
  CDN: CdnPurger;
}

/** Datos del usuario autenticado que se exponen a los handlers. */
export interface AuthInfo {
  uid: string;
  emailVerified: boolean;
}

export type AppEnv = {
  Bindings: Env;
  Variables: { auth: AuthInfo };
};

export type AppContext = Context<AppEnv>;
export type AppMiddleware = MiddlewareHandler<AppEnv>;
