import { Hono } from "hono";
import type { Config } from "../config";
import type { AppEnv } from "../env";
import { requireAuth } from "../lib/auth";
import { cachedJson, jsonCacheable } from "../lib/cache";
import { badRequest, notFound, rateLimited, upstreamError } from "../lib/errors";
import { discardBody, forceHttps, isRecord, nonEmptyString } from "../lib/http";
import { DISCOGS_TIMEOUT_MS } from "../lib/timeouts";

const DISCOGS_BASE = "https://api.discogs.com";
/** Discogs limita por minuto: si no indica `Retry-After`, se espera una ventana completa. */
const DEFAULT_RETRY_AFTER_SECONDS = 60;

const SEARCH_TTL_SECONDS = 60 * 60;
const RELEASE_TTL_SECONDS = 7 * 24 * 60 * 60;

const MAX_ARTISTS = 20;
const MAX_RELEASES = 25;
const MAX_QUERY_LENGTH = 120;

// ───────────── Tipos del contrato ─────────────

export interface ArtistResult {
  id: number;
  name: string;
}

export interface ReleaseResult {
  id: number;
  title: string;
  year: string | null;
  thumb: string | null;
  format: string | null;
  label: string | null;
  country: string | null;
}

export interface ReleaseDetail {
  id: number;
  title: string;
  artists: string[];
  year: string | null;
  genres: string[];
  styles: string[];
  labels: string[];
  country: string | null;
  formats: string[];
  coverUrl: string | null;
  tracklist: { position: string; title: string; duration: string }[];
  discogsUrl: string;
}

// ───────────── Cliente de Discogs ─────────────

function parseRetryAfter(header: string | null): number {
  const seconds = Number(header);
  if (header !== null && Number.isInteger(seconds) && seconds >= 1 && seconds <= 3600) return seconds;
  return DEFAULT_RETRY_AFTER_SECONDS;
}

/**
 * GET a la API de Discogs con las credenciales del servidor.
 * Los errores devuelven mensajes fijos: nunca el cuerpo de Discogs ni las claves.
 */
async function discogsGet(
  env: Config,
  path: string,
  params?: URLSearchParams,
  /** Si se indica, un 404 de Discogs se traduce a `not_found` con este mensaje. */
  notFoundMessage?: string,
): Promise<unknown> {
  if (!env.DISCOGS_KEY || !env.DISCOGS_SECRET) {
    console.error("Faltan los secretos DISCOGS_KEY / DISCOGS_SECRET.");
    throw upstreamError("El servicio de Discogs no está configurado en el servidor.");
  }

  const query = params ? `?${params.toString()}` : "";
  let response: Response;
  try {
    response = await fetch(`${DISCOGS_BASE}${path}${query}`, {
      headers: {
        Authorization: `Discogs key=${env.DISCOGS_KEY}, secret=${env.DISCOGS_SECRET}`,
        "User-Agent": env.USER_AGENT,
        Accept: "application/json",
      },
      signal: AbortSignal.timeout(DISCOGS_TIMEOUT_MS),
    });
  } catch {
    throw upstreamError("No se pudo conectar con Discogs.");
  }

  if (response.status === 429) {
    const retryAfter = parseRetryAfter(response.headers.get("Retry-After"));
    await discardBody(response);
    throw rateLimited("Discogs ha limitado las peticiones. Inténtalo de nuevo en un momento.", retryAfter);
  }
  if (response.status === 404 && notFoundMessage !== undefined) {
    await discardBody(response);
    throw notFound(notFoundMessage);
  }
  if (!response.ok) {
    console.error(`Discogs respondió con estado ${response.status} en ${path}.`);
    await discardBody(response);
    throw upstreamError("Discogs devolvió un error.");
  }

  try {
    return await response.json();
  } catch {
    throw upstreamError("Discogs devolvió una respuesta que no se pudo leer.");
  }
}

// ───────────── Mapeos ─────────────

function resultsOf(data: unknown): unknown[] {
  return isRecord(data) && Array.isArray(data.results) ? data.results : [];
}

function positiveInteger(value: unknown): number | null {
  return typeof value === "number" && Number.isSafeInteger(value) && value > 0 ? value : null;
}

function stringList(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const out: string[] = [];
  for (const item of value) {
    const text = nonEmptyString(item);
    if (text !== null) out.push(text);
  }
  return out;
}

/** Año como texto; Discogs usa `0` o vacío cuando no lo conoce. */
function toYear(value: unknown): string | null {
  if (typeof value === "number") return Number.isInteger(value) && value > 0 ? String(value) : null;
  const text = nonEmptyString(value);
  return text === null || text === "0" ? null : text;
}

/** Quita el sufijo de desambiguación de Discogs: `"Nirvana (2)"` → `"Nirvana"`. */
function cleanDiscogsName(name: string): string {
  return name.replace(/\s+\(\d+\)$/, "").trim() || name;
}

/** `"Pink Floyd - Animals"` → `"Animals"`. */
export function stripArtistPrefix(rawTitle: string): string {
  const separator = rawTitle.indexOf(" - ");
  if (separator <= 0) return rawTitle;
  return rawTitle.slice(separator + 3).trim() || rawTitle;
}

/** Clave de duplicados: minúsculas y sin el paréntesis final (`"Animals (Remastered)"` → `"animals"`). */
export function dedupeKey(title: string): string {
  const lower = title.toLowerCase().trim();
  return lower.replace(/\s*\([^()]*\)\s*$/, "").trim() || lower;
}

export function mapArtists(data: unknown): ArtistResult[] {
  const artists: ArtistResult[] = [];
  for (const item of resultsOf(data)) {
    if (!isRecord(item)) continue;
    const id = positiveInteger(item.id);
    const name = nonEmptyString(item.title);
    if (id === null || name === null) continue;
    artists.push({ id, name });
    if (artists.length >= MAX_ARTISTS) break;
  }
  return artists;
}

export function mapReleases(data: unknown): ReleaseResult[] {
  const releases: ReleaseResult[] = [];
  const seen = new Set<string>();

  for (const item of resultsOf(data)) {
    if (!isRecord(item)) continue;
    const id = positiveInteger(item.id);
    const rawTitle = nonEmptyString(item.title);
    if (id === null || rawTitle === null) continue;

    const title = stripArtistPrefix(rawTitle);
    const key = dedupeKey(title);
    if (seen.has(key)) continue;
    seen.add(key);

    const formats = stringList(item.format);
    const label = Array.isArray(item.label) ? (stringList(item.label)[0] ?? null) : nonEmptyString(item.label);

    releases.push({
      id,
      title,
      year: toYear(item.year),
      thumb: forceHttps(item.thumb),
      format: formats.length > 0 ? formats.join(", ") : nonEmptyString(item.format),
      label: label === null ? null : cleanDiscogsName(label),
      country: nonEmptyString(item.country),
    });
    if (releases.length >= MAX_RELEASES) break;
  }
  return releases;
}

function namesOf(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const names: string[] = [];
  for (const item of value) {
    const name = isRecord(item) ? nonEmptyString(item.name) : null;
    if (name === null) continue;
    const clean = cleanDiscogsName(name);
    if (!names.includes(clean)) names.push(clean);
  }
  return names;
}

/** `{ name: "Vinyl", qty: "2", descriptions: ["LP", "Album"] }` → `"2 × Vinyl, LP, Album"`. */
function formatsOf(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const formats: string[] = [];
  for (const item of value) {
    if (!isRecord(item)) continue;
    const name = nonEmptyString(item.name);
    if (name === null) continue;
    const quantity = Number(item.qty);
    const head = Number.isInteger(quantity) && quantity > 1 ? `${quantity} × ${name}` : name;
    const parts = [head, ...stringList(item.descriptions)];
    const text = nonEmptyString(item.text);
    if (text !== null) parts.push(text);
    formats.push(parts.join(", "));
  }
  return formats;
}

/** Imagen principal del release (o la primera que haya). */
function coverOf(images: unknown): string | null {
  if (!Array.isArray(images)) return null;
  const records = images.filter(isRecord);
  const primary = records.find((image) => image.type === "primary") ?? records[0];
  if (primary === undefined) return null;
  return forceHttps(primary.uri) ?? forceHttps(primary.resource_url);
}

function tracklistOf(value: unknown): ReleaseDetail["tracklist"] {
  if (!Array.isArray(value)) return [];
  const tracks: ReleaseDetail["tracklist"] = [];
  for (const row of value) {
    // Los encabezados ("Cara A", "Disco 2"…) no son pistas.
    if (!isRecord(row) || row.type_ === "heading") continue;
    const title = nonEmptyString(row.title);
    if (title === null) continue;
    tracks.push({
      position: nonEmptyString(row.position) ?? "",
      title,
      duration: nonEmptyString(row.duration) ?? "",
    });
  }
  return tracks;
}

export function mapReleaseDetail(data: unknown, requestedId: number): ReleaseDetail {
  if (!isRecord(data)) throw upstreamError("Discogs devolvió una respuesta que no se pudo leer.");
  const id = positiveInteger(data.id) ?? requestedId;
  return {
    id,
    title: nonEmptyString(data.title) ?? "",
    artists: namesOf(data.artists),
    year: toYear(data.year),
    genres: stringList(data.genres),
    styles: stringList(data.styles),
    labels: namesOf(data.labels),
    country: nonEmptyString(data.country),
    formats: formatsOf(data.formats),
    coverUrl: coverOf(data.images),
    tracklist: tracklistOf(data.tracklist),
    discogsUrl: `https://www.discogs.com/release/${id}`,
  };
}

// ───────────── Validación ─────────────

/** Recorta y colapsa espacios. */
function normalizeQuery(raw: string | undefined): string {
  return (raw ?? "").trim().replace(/\s+/g, " ");
}

function parseId(raw: string | undefined): number | null {
  if (raw === undefined || !/^[1-9]\d{0,11}$/.test(raw)) return null;
  return Number(raw);
}

// ───────────── Rutas ─────────────

export const discogs = new Hono<AppEnv>();

discogs.use("*", requireAuth);

// GET /v1/discogs/artists?q=
discogs.get("/artists", async (c) => {
  const q = normalizeQuery(c.req.query("q"));
  if (q.length < 2) throw badRequest("El parámetro q debe tener al menos 2 caracteres.");
  if (q.length > MAX_QUERY_LENGTH) throw badRequest(`El parámetro q no puede superar ${MAX_QUERY_LENGTH} caracteres.`);

  const key = `/discogs/artists?q=${encodeURIComponent(q.toLowerCase())}`;
  const { value, hit } = await cachedJson(c, key, SEARCH_TTL_SECONDS, async () => {
    const params = new URLSearchParams({ q, type: "artist", per_page: String(MAX_ARTISTS), page: "1" });
    return { results: mapArtists(await discogsGet(c.env, "/database/search", params)) };
  });
  return jsonCacheable(value, SEARCH_TTL_SECONDS, hit);
});

// GET /v1/discogs/releases?artistId=&q=
discogs.get("/releases", async (c) => {
  const artistId = parseId(c.req.query("artistId"));
  if (artistId === null) throw badRequest("El parámetro artistId debe ser un entero positivo.");
  const q = normalizeQuery(c.req.query("q"));
  if (q.length > MAX_QUERY_LENGTH) throw badRequest(`El parámetro q no puede superar ${MAX_QUERY_LENGTH} caracteres.`);

  const key = `/discogs/releases?artistId=${artistId}&q=${encodeURIComponent(q.toLowerCase())}`;
  const { value, hit } = await cachedJson(c, key, SEARCH_TTL_SECONDS, async () => {
    // Se piden 100 para que, tras quitar duplicados (reediciones), queden hasta 25 distintos.
    const params = new URLSearchParams({
      artist_id: String(artistId),
      format: "Vinyl",
      type: "release",
      per_page: "100",
      page: "1",
    });
    if (q !== "") params.set("release_title", q);
    return { results: mapReleases(await discogsGet(c.env, "/database/search", params)) };
  });
  return jsonCacheable(value, SEARCH_TTL_SECONDS, hit);
});

// GET /v1/discogs/releases/:id
discogs.get("/releases/:id", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) throw badRequest("El id del release debe ser un entero positivo.");

  const { value, hit } = await cachedJson(c, `/discogs/releases/${id}`, RELEASE_TTL_SECONDS, async () =>
    mapReleaseDetail(await discogsGet(c.env, `/releases/${id}`, undefined, "Ese release no existe en Discogs."), id),
  );
  return jsonCacheable(value, RELEASE_TTL_SECONDS, hit);
});
