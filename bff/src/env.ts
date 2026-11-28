import type { Context, MiddlewareHandler } from "hono";

/** Bindings del Worker (ver `wrangler.jsonc` y `.dev.vars.example`). */
export interface Env {
  /** Id del proyecto Firebase que emite los ID tokens (p. ej. `waxhub95`). */
  FIREBASE_PROJECT_ID: string;
  /** Orígenes web permitidos, separados por comas. */
  ALLOWED_ORIGINS: string;
  /** User-Agent que se envía a Discogs, Overpass y al proxy de imágenes. */
  USER_AGENT: string;
  /** Solo desarrollo local: `"true"` acepta tokens sin firma del emulador de Auth. */
  AUTH_EMULATOR?: string;
  /** Secreto: consumer key de Discogs. */
  DISCOGS_KEY: string;
  /** Secreto: consumer secret de Discogs. */
  DISCOGS_SECRET: string;
  /** KV con avatares y portadas manuales. */
  MEDIA: KVNamespace;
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
