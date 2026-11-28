/** Configuración del BFF. Sale de variables de entorno (ver `.env.example`). */
export interface Config {
  /** Id del proyecto Firebase que emite los ID tokens. */
  FIREBASE_PROJECT_ID: string;
  /** Orígenes web adicionales permitidos, separados por comas (puede estar vacío). */
  ALLOWED_ORIGINS: string;
  /** User-Agent que se envía a Discogs, Overpass y al descargar portadas. */
  USER_AGENT: string;
  /** Solo desarrollo local: `"true"` acepta tokens sin firma del emulador de Auth. */
  AUTH_EMULATOR?: string;
  /** Secreto: consumer key de Discogs. */
  DISCOGS_KEY: string;
  /** Secreto: consumer secret de Discogs. */
  DISCOGS_SECRET: string;
}

export const DEFAULT_FIREBASE_PROJECT_ID = "waxhub95";
export const DEFAULT_USER_AGENT = "WaxHub/2.0";

function read(source: Record<string, string | undefined>, name: string): string {
  return (source[name] ?? "").trim();
}

/** Lee la configuración de un mapa de variables (`process.env`), aplicando los valores por defecto. */
export function readConfig(source: Record<string, string | undefined>): Config {
  return {
    FIREBASE_PROJECT_ID: read(source, "FIREBASE_PROJECT_ID") || DEFAULT_FIREBASE_PROJECT_ID,
    ALLOWED_ORIGINS: read(source, "ALLOWED_ORIGINS"),
    USER_AGENT: read(source, "USER_AGENT") || DEFAULT_USER_AGENT,
    AUTH_EMULATOR: read(source, "AUTH_EMULATOR"),
    DISCOGS_KEY: read(source, "DISCOGS_KEY"),
    DISCOGS_SECRET: read(source, "DISCOGS_SECRET"),
  };
}
