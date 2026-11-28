import { Hono } from "hono";
import type { AppEnv, Env } from "../env";
import { requireAuth } from "../lib/auth";
import { cacheKeyRequest, edgeCacheMatch, edgeCachePut, jsonCacheable, type CacheState } from "../lib/cache";
import { badRequest, upstreamError } from "../lib/errors";
import { discardBody, isRecord, nonEmptyString } from "../lib/http";

/**
 * Servidores públicos de Overpass, en orden: el principal y dos espejos de
 * reserva gestionados por la comunidad (OSM Francia y private.coffee).
 * Son gratuitos y a ratos se saturan; por eso hay varios.
 */
export const OVERPASS_ENDPOINTS = [
  "https://overpass-api.de/api/interpreter",
  "https://overpass.openstreetmap.fr/api/interpreter",
  "https://overpass.private.coffee/api/interpreter",
];

const OVERPASS_QUERY_TIMEOUT_SECONDS = 10;
/** Espera máxima por servidor y en total (el cliente no debe quedarse colgado). */
const OVERPASS_FETCH_TIMEOUT_MS = 10_000;
const OVERPASS_TOTAL_BUDGET_MS = 24_000;

/** Los datos se consideran frescos 24 h… */
const SHOPS_TTL_SECONDS = 24 * 60 * 60;
/** …pero se guardan 7 días para poder responder si Overpass está caído. */
const SHOPS_STALE_TTL_SECONDS = 7 * 24 * 60 * 60;
/** Una respuesta con datos antiguos se cachea poco en el cliente, para que reintente pronto. */
const SHOPS_STALE_CLIENT_TTL_SECONDS = 5 * 60;
const ATTRIBUTION = "© OpenStreetMap contributors";
const FALLBACK_NAME = "Tienda de música";

export const MIN_RADIUS = 500;
export const MAX_RADIUS = 50_000;
const DEFAULT_RADIUS = 5000;
/** Tramos de radio para la clave de caché: peticiones parecidas comparten resultado. */
const RADIUS_BUCKETS = [500, 1000, 2000, 5000, 10_000, 20_000, 50_000];
/**
 * El centro se redondea a 2 decimales (hasta ~800 m de desvío en diagonal), así
 * que la consulta a Overpass amplía el radio para no perder tiendas del borde.
 */
const ROUNDING_MARGIN_METRES = 800;

export interface Shop {
  id: string;
  name: string;
  lat: number;
  lng: number;
  address: string | null;
  phone: string | null;
  website: string | null;
  openingHours: string | null;
  vinyl: boolean;
}

// ───────────── Validación ─────────────

/** Número decimal estricto (admite la notación `1e-7` que genera Dart); nada de `0x`, espacios o `Infinity`. */
function parseNumber(raw: string | undefined): number | null {
  if (raw === undefined || raw.length > 32) return null;
  if (!/^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d{1,3})?$/i.test(raw)) return null;
  const value = Number(raw);
  return Number.isFinite(value) ? value : null;
}

export function clampRadius(radius: number): number {
  return Math.min(MAX_RADIUS, Math.max(MIN_RADIUS, Math.round(radius)));
}

export function bucketRadius(radius: number): number {
  return RADIUS_BUCKETS.find((bucket) => bucket >= radius) ?? MAX_RADIUS;
}

/** Redondeo a 2 decimales, sin `-0`. */
function round2(value: number): number {
  return Math.round(value * 100) / 100 + 0;
}

// ───────────── Overpass ─────────────

function buildQuery(lat: number, lng: number, radius: number): string {
  const around = `(around:${radius},${lat.toFixed(2)},${lng.toFixed(2)})`;
  return [
    `[out:json][timeout:${OVERPASS_QUERY_TIMEOUT_SECONDS}];`,
    "(",
    `  node["shop"="music"]${around};`,
    `  way["shop"="music"]${around};`,
    `  relation["shop"="music"]${around};`,
    ");",
    "out center tags;",
  ].join("\n");
}

/** Prueba cada servidor en orden hasta que uno devuelve un resultado válido. */
async function queryOverpass(env: Env, query: string): Promise<unknown[]> {
  const body = `data=${encodeURIComponent(query)}`;
  const startedAt = Date.now();

  for (const endpoint of OVERPASS_ENDPOINTS) {
    const remaining = OVERPASS_TOTAL_BUDGET_MS - (Date.now() - startedAt);
    if (remaining < 1000) break;

    let response: Response;
    try {
      response = await fetch(endpoint, {
        method: "POST",
        headers: {
          "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
          "User-Agent": env.USER_AGENT,
          Accept: "application/json",
        },
        body,
        signal: AbortSignal.timeout(Math.min(OVERPASS_FETCH_TIMEOUT_MS, remaining)),
      });
    } catch {
      continue;
    }
    if (!response.ok) {
      console.error(`Overpass (${new URL(endpoint).hostname}) respondió con estado ${response.status}.`);
      await discardBody(response);
      continue;
    }
    try {
      const data: unknown = await response.json();
      // Si la consulta agota el tiempo, Overpass responde 200 con un `remark` y datos incompletos.
      if (isRecord(data) && Array.isArray(data.elements) && data.remark === undefined) {
        return data.elements;
      }
    } catch {
      // Respuesta ilegible: se prueba el siguiente servidor.
    }
  }
  throw upstreamError("No se pudo consultar OpenStreetMap (Overpass). Inténtalo de nuevo más tarde.");
}

// ───────────── Mapeo ─────────────

function tag(tags: Record<string, unknown>, ...names: string[]): string | null {
  for (const name of names) {
    const value = nonEmptyString(tags[name]);
    if (value !== null) return value;
  }
  return null;
}

/** `"Calle Mayor 12, 28013 Madrid"` a partir de las etiquetas `addr:*`. */
function buildAddress(tags: Record<string, unknown>): string | null {
  const full = tag(tags, "addr:full");
  if (full !== null) return full;

  const street = tag(tags, "addr:street", "addr:place");
  const number = tag(tags, "addr:housenumber");
  const line = [street, number].filter((part) => part !== null).join(" ");
  const locality = [tag(tags, "addr:postcode"), tag(tags, "addr:city", "addr:town", "addr:village")]
    .filter((part) => part !== null)
    .join(" ");

  const address = [line, locality].filter((part) => part !== "").join(", ");
  return address === "" ? null : address;
}

/** Solo enlaces http(s); a los que no traen esquema (`www.tienda.es`) se les pone `https://`. */
function buildWebsite(tags: Record<string, unknown>): string | null {
  const raw = tag(tags, "website", "contact:website", "url");
  if (raw === null) return null;
  if (/^https?:\/\//i.test(raw)) return raw;
  if (/^[a-z][a-z0-9+.-]*:/i.test(raw)) return null;
  return `https://${raw}`;
}

function sellsVinyl(tags: Record<string, unknown>): boolean {
  const music = tag(tags, "music")?.toLowerCase() ?? "";
  const vinyl = tag(tags, "vinyl")?.toLowerCase() ?? "";
  return music.includes("vinyl") || vinyl === "yes" || vinyl === "only";
}

function coordinate(value: unknown, limit: number): number | null {
  return typeof value === "number" && Number.isFinite(value) && Math.abs(value) <= limit ? value : null;
}

export function mapShops(elements: unknown[]): Shop[] {
  const shops: Shop[] = [];
  const seen = new Set<string>();

  for (const element of elements) {
    if (!isRecord(element)) continue;
    const type = element.type;
    if (type !== "node" && type !== "way" && type !== "relation") continue;
    if (typeof element.id !== "number" || !Number.isSafeInteger(element.id)) continue;

    // Los nodos traen lat/lon; vías y relaciones traen `center` (por `out center`).
    const point = isRecord(element.center) ? element.center : element;
    const lat = coordinate(point.lat, 90);
    const lng = coordinate(point.lon, 180);
    if (lat === null || lng === null) continue;

    const id = `${type}/${element.id}`;
    if (seen.has(id)) continue;
    seen.add(id);

    const tags = isRecord(element.tags) ? element.tags : {};
    shops.push({
      id,
      name: tag(tags, "name") ?? FALLBACK_NAME,
      lat,
      lng,
      address: buildAddress(tags),
      phone: tag(tags, "phone", "contact:phone", "mobile", "contact:mobile"),
      website: buildWebsite(tags),
      openingHours: tag(tags, "opening_hours"),
      vinyl: sellsVinyl(tags),
    });
  }
  return shops;
}

/** Distancia en metros entre dos puntos (haversine). */
export function distanceMetres(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const toRad = Math.PI / 180;
  const dLat = (lat2 - lat1) * toRad;
  const dLng = (lng2 - lng1) * toRad;
  const a =
    Math.sin(dLat / 2) ** 2 + Math.cos(lat1 * toRad) * Math.cos(lat2 * toRad) * Math.sin(dLng / 2) ** 2;
  return 2 * 6_371_000 * Math.asin(Math.min(1, Math.sqrt(a)));
}

// ───────────── Caché de zonas ─────────────

/** Lo que se guarda en la caché de borde: todas las tiendas de una zona y cuándo se consultaron. */
interface CachedArea {
  fetchedAt: number;
  shops: Shop[];
}

async function readArea(cacheKey: Request): Promise<CachedArea | null> {
  const response = await edgeCacheMatch(cacheKey);
  if (response === undefined) return null;
  try {
    const data: unknown = await response.json();
    if (isRecord(data) && typeof data.fetchedAt === "number" && Array.isArray(data.shops)) {
      return { fetchedAt: data.fetchedAt, shops: data.shops as Shop[] };
    }
  } catch {
    // Entrada corrupta: se ignora.
  }
  return null;
}

// ───────────── Ruta ─────────────

export const shops = new Hono<AppEnv>();

shops.use("*", requireAuth);

// GET /v1/shops?lat=&lng=&radius=
shops.get("/", async (c) => {
  const lat = parseNumber(c.req.query("lat"));
  const lng = parseNumber(c.req.query("lng"));
  if (lat === null || Math.abs(lat) > 90) throw badRequest("El parámetro lat debe ser un número entre -90 y 90.");
  if (lng === null || Math.abs(lng) > 180) throw badRequest("El parámetro lng debe ser un número entre -180 y 180.");

  const rawRadius = c.req.query("radius");
  let radius = DEFAULT_RADIUS;
  if (rawRadius !== undefined && rawRadius !== "") {
    const parsed = parseNumber(rawRadius);
    if (parsed === null) throw badRequest("El parámetro radius debe ser un número de metros.");
    radius = parsed;
  }
  radius = clampRadius(radius);

  // La caché se comparte entre usuarios cercanos: centro redondeado y radio por tramos.
  const centreLat = round2(lat);
  const centreLng = round2(lng);
  const bucket = bucketRadius(radius);
  const key = `/shops?lat=${centreLat.toFixed(2)}&lng=${centreLng.toFixed(2)}&r=${bucket}`;

  const cacheKey = cacheKeyRequest(key);
  const cached = await readArea(cacheKey);

  let area: Shop[];
  let state: CacheState;
  if (cached !== null && Date.now() - cached.fetchedAt < SHOPS_TTL_SECONDS * 1000) {
    area = cached.shops;
    state = "HIT";
  } else {
    try {
      const query = buildQuery(centreLat, centreLng, bucket + ROUNDING_MARGIN_METRES);
      area = mapShops(await queryOverpass(c.env, query));
      state = "MISS";
      const entry: CachedArea = { fetchedAt: Date.now(), shops: area };
      edgeCachePut(
        c,
        cacheKey,
        new Response(JSON.stringify(entry), {
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": `public, max-age=${SHOPS_STALE_TTL_SECONDS}`,
          },
        }),
      );
    } catch (error) {
      // Overpass caído: mejor datos de hace unos días que un error.
      if (cached === null) throw error;
      area = cached.shops;
      state = "STALE";
    }
  }

  // De la zona cacheada, solo las tiendas dentro del radio pedido, de más cerca a más lejos.
  const results = area
    .map((shop) => ({ shop, distance: distanceMetres(lat, lng, shop.lat, shop.lng) }))
    .filter((entry) => entry.distance <= radius)
    .sort((a, b) => a.distance - b.distance)
    .map((entry) => entry.shop);

  const clientTtl = state === "STALE" ? SHOPS_STALE_CLIENT_TTL_SECONDS : SHOPS_TTL_SECONDS;
  return jsonCacheable({ results, attribution: ATTRIBUTION }, clientTtl, state);
});
