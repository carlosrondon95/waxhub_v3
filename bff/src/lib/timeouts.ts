/**
 * Tiempos máximos de las llamadas a servicios externos.
 *
 * Una función síncrona de Netlify tiene un límite de ejecución: la documentación
 * indica 60 s y el paquete `@netlify/functions` trae 30 s como valor por defecto
 * (`SYNCHRONOUS_FUNCTION_TIMEOUT`). Se diseña para el más estricto: en el peor
 * caso (verificar el token + agotar los reintentos de Overpass) una petición
 * termina en unos 23 s, con margen de sobra.
 *
 * Si Netlify corta la función por tiempo, el cliente recibe un error sin la
 * forma del contrato; por eso cada `fetch` saliente lleva su propio tope.
 */
export const FUNCTION_TIME_LIMIT_MS = 30_000;

/** Claves públicas de Firebase (solo cuando no están ya en memoria). */
export const JWKS_TIMEOUT_MS = 5_000;

/** Una llamada a la API de Discogs. */
export const DISCOGS_TIMEOUT_MS = 8_000;

/** Overpass: espera por servidor y total entre el principal y los espejos. */
export const OVERPASS_FETCH_TIMEOUT_MS = 9_000;
export const OVERPASS_TOTAL_BUDGET_MS = 18_000;
/** No se prueba otro servidor si queda menos de esto. */
export const OVERPASS_MIN_ATTEMPT_MS = 2_000;

/** Proxy de portadas: espera por salto (redirecciones) y total. */
export const IMG_FETCH_TIMEOUT_MS = 8_000;
export const IMG_TOTAL_BUDGET_MS = 15_000;
