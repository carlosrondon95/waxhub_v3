import { describe, expect, it } from "vitest";
import {
  authHeader,
  cache,
  call,
  callsTo,
  errorCode,
  json,
  mockHost,
  TEST_DISCOGS_KEY,
  TEST_DISCOGS_SECRET,
} from "./helpers";

const DISCOGS = "api.discogs.com";

describe("GET /v1/discogs/artists", () => {
  it("exige token", async () => {
    const response = await call("/v1/discogs/artists?q=bowie");
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
  });

  it("mapea id y title → { id, name } y llama a Discogs con las credenciales del servidor", async () => {
    mockHost(DISCOGS, () =>
      json({
        pagination: { items: 3 },
        results: [
          { id: 10263, title: "David Bowie", type: "artist", thumb: "https://i.discogs.com/a.jpg" },
          { id: 999, title: "  Bowie (2)  ", type: "artist" },
          { id: "no-numérico", title: "Se descarta" },
          { id: 5, title: "" },
          "basura",
        ],
      }),
    );

    const response = await call("/v1/discogs/artists?q=%20David%20%20Bowie%20", { headers: await authHeader() });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      results: [
        { id: 10263, name: "David Bowie" },
        { id: 999, name: "Bowie (2)" },
      ],
    });

    const [upstream] = callsTo(DISCOGS);
    expect(upstream?.url.origin).toBe("https://api.discogs.com");
    expect(upstream?.url.pathname).toBe("/database/search");
    expect(upstream?.url.searchParams.get("type")).toBe("artist");
    expect(upstream?.url.searchParams.get("q")).toBe("David Bowie");
    expect(upstream?.headers.get("Authorization")).toBe(
      `Discogs key=${TEST_DISCOGS_KEY}, secret=${TEST_DISCOGS_SECRET}`,
    );
    expect(upstream?.headers.get("User-Agent")).toBe("WaxHub/2.0");
  });

  it("devuelve como máximo 20 artistas", async () => {
    mockHost(DISCOGS, () =>
      json({ results: Array.from({ length: 50 }, (_, i) => ({ id: i + 1, title: `Artista ${i + 1}` })) }),
    );
    const response = await call("/v1/discogs/artists?q=artista", { headers: await authHeader() });
    const body = (await response.json()) as { results: { id: number }[] };
    expect(body.results).toHaveLength(20);
    expect(body.results[19]?.id).toBe(20);
  });

  it.each([
    ["sin q", "/v1/discogs/artists"],
    ["q de 1 carácter", "/v1/discogs/artists?q=a"],
    ["q solo con espacios", "/v1/discogs/artists?q=%20%20%20"],
    ["q demasiado largo", `/v1/discogs/artists?q=${"x".repeat(121)}`],
  ])("%s → 400 bad_request sin llamar a Discogs", async (_name, path) => {
    const response = await call(path, { headers: await authHeader() });
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
    expect(callsTo(DISCOGS)).toHaveLength(0);
  });

  it("cachea 1 h: la segunda búsqueda igual no vuelve a Discogs", async () => {
    mockHost(DISCOGS, () => json({ results: [{ id: 1, title: "Kraftwerk" }] }));
    const headers = await authHeader();

    const first = await call("/v1/discogs/artists?q=Kraftwerk", { headers });
    expect(first.headers.get("X-Cache")).toBe("MISS");
    expect(first.headers.get("Cache-Control")).toBe("private, max-age=3600");

    // Mayúsculas y espacios distintos comparten entrada de caché.
    const second = await call("/v1/discogs/artists?q=%20kraftwerk", { headers });
    expect(second.headers.get("X-Cache")).toBe("HIT");
    expect(await second.json()).toEqual({ results: [{ id: 1, name: "Kraftwerk" }] });
    expect(callsTo(DISCOGS)).toHaveLength(1);
  });

  it("la caché no se salta la autenticación", async () => {
    mockHost(DISCOGS, () => json({ results: [{ id: 2, title: "Can" }] }));
    expect((await call("/v1/discogs/artists?q=can%20band", { headers: await authHeader() })).status).toBe(200);
    expect((await call("/v1/discogs/artists?q=can%20band")).status).toBe(401);
  });
});

describe("GET /v1/discogs/releases", () => {
  it("mapea los resultados, quita el prefijo del artista y elimina duplicados", async () => {
    mockHost(DISCOGS, () =>
      json({
        results: [
          {
            id: 101,
            title: "Pink Floyd - Animals",
            year: "1977",
            thumb: "http://i.discogs.com/animals-thumb.jpg",
            format: ["Vinyl", "LP", "Album"],
            label: ["Harvest (2)", "EMI"],
            country: "UK",
          },
          // Duplicados del primero: distinto paréntesis final y mayúsculas.
          { id: 102, title: "Pink Floyd - Animals (Remastered)", year: "2016", format: ["Vinyl"] },
          { id: 103, title: "Pink Floyd - ANIMALS", year: "1977" },
          // Sin datos opcionales → null.
          { id: 104, title: "Pink Floyd - Meddle", year: "", thumb: "", format: [], label: [], country: "" },
          // El paréntesis que no está al final no se toca.
          { id: 105, title: "Pink Floyd - (Live) At Pompeii", year: 1972, country: "Italy" },
          // Título sin prefijo de artista.
          { id: 106, title: "Relics" },
          { id: null, title: "Pink Floyd - Sin id" },
        ],
      }),
    );

    const response = await call("/v1/discogs/releases?artistId=45467&q=ani", { headers: await authHeader() });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      results: [
        {
          id: 101,
          title: "Animals",
          year: "1977",
          thumb: "https://i.discogs.com/animals-thumb.jpg",
          format: "Vinyl, LP, Album",
          label: "Harvest",
          country: "UK",
        },
        { id: 104, title: "Meddle", year: null, thumb: null, format: null, label: null, country: null },
        {
          id: 105,
          title: "(Live) At Pompeii",
          year: "1972",
          thumb: null,
          format: null,
          label: null,
          country: "Italy",
        },
        { id: 106, title: "Relics", year: null, thumb: null, format: null, label: null, country: null },
      ],
    });

    const params = callsTo(DISCOGS)[0]?.url.searchParams;
    expect(params?.get("artist_id")).toBe("45467");
    expect(params?.get("release_title")).toBe("ani");
    expect(params?.get("format")).toBe("Vinyl");
    expect(params?.get("type")).toBe("release");
  });

  it("devuelve como máximo 25 releases distintos", async () => {
    mockHost(DISCOGS, () =>
      json({
        results: Array.from({ length: 100 }, (_, i) => ({
          id: i + 1,
          // Cada título aparece dos veces (original y reedición).
          title: `Artista - Disco ${Math.floor(i / 2)}${i % 2 === 1 ? " (Reissue)" : ""}`,
        })),
      }),
    );
    const response = await call("/v1/discogs/releases?artistId=7", { headers: await authHeader() });
    const body = (await response.json()) as { results: { id: number; title: string }[] };
    expect(body.results).toHaveLength(25);
    // Se conserva siempre la primera aparición (ids impares).
    expect(body.results.map((release) => release.id)).toEqual(Array.from({ length: 25 }, (_, i) => i * 2 + 1));
    // Sin q no se envía release_title.
    expect(callsTo(DISCOGS)[0]?.url.searchParams.has("release_title")).toBe(false);
  });

  it.each([
    ["sin artistId", "/v1/discogs/releases?q=animals"],
    ["artistId no numérico", "/v1/discogs/releases?artistId=abc"],
    ["artistId cero", "/v1/discogs/releases?artistId=0"],
    ["artistId negativo", "/v1/discogs/releases?artistId=-5"],
    ["artistId decimal", "/v1/discogs/releases?artistId=1.5"],
    ["artistId con inyección de parámetros", "/v1/discogs/releases?artistId=1%26type%3Dmaster"],
  ])("%s → 400 bad_request", async (_name, path) => {
    const response = await call(path, { headers: await authHeader() });
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
    expect(callsTo(DISCOGS)).toHaveLength(0);
  });
});

describe("GET /v1/discogs/releases/:id", () => {
  const discogsRelease = {
    id: 249504,
    title: "Never Gonna Give You Up",
    artists: [{ name: "Rick Astley (2)", id: 72872 }, { name: "Otro Artista" }],
    year: 1987,
    genres: ["Electronic", "Pop"],
    styles: ["Synth-pop"],
    labels: [{ name: "RCA", catno: "PB 41447" }, { name: "RCA", catno: "PB 41447" }, { name: "PWL (3)" }],
    country: "UK",
    formats: [
      { name: "Vinyl", qty: "1", descriptions: ["7\"", "45 RPM", "Single"] },
      { name: "Vinyl", qty: "2", descriptions: ["LP"], text: "180 gram" },
    ],
    images: [
      { type: "secondary", uri: "http://i.discogs.com/back.jpg" },
      { type: "primary", uri: "http://i.discogs.com/front.jpg" },
    ],
    tracklist: [
      { position: "", type_: "heading", title: "Cara A", duration: "" },
      { position: "A", type_: "track", title: "Never Gonna Give You Up", duration: "3:32" },
      { position: "", type_: "heading", title: "Cara B", duration: "" },
      { position: "B", type_: "track", title: "Never Gonna Give You Up (Instrumental)" },
    ],
  };

  it("mapea el detalle: sin encabezados en el tracklist, https forzado y discogsUrl", async () => {
    mockHost(DISCOGS, () => json(discogsRelease));

    const response = await call("/v1/discogs/releases/249504", { headers: await authHeader() });
    expect(response.status).toBe(200);
    expect(response.headers.get("Cache-Control")).toBe("private, max-age=604800");
    expect(await response.json()).toEqual({
      id: 249504,
      title: "Never Gonna Give You Up",
      artists: ["Rick Astley", "Otro Artista"],
      year: "1987",
      genres: ["Electronic", "Pop"],
      styles: ["Synth-pop"],
      labels: ["RCA", "PWL"],
      country: "UK",
      formats: ["Vinyl, 7\", 45 RPM, Single", "2 × Vinyl, LP, 180 gram"],
      coverUrl: "https://i.discogs.com/front.jpg",
      tracklist: [
        { position: "A", title: "Never Gonna Give You Up", duration: "3:32" },
        { position: "B", title: "Never Gonna Give You Up (Instrumental)", duration: "" },
      ],
      discogsUrl: "https://www.discogs.com/release/249504",
    });
    expect(callsTo(DISCOGS)[0]?.url.href).toBe("https://api.discogs.com/releases/249504");
  });

  it("un release casi vacío devuelve nulos y listas vacías, nunca campos ausentes", async () => {
    mockHost(DISCOGS, () => json({ id: 77, title: "Sin datos", year: 0 }));
    const response = await call("/v1/discogs/releases/77", { headers: await authHeader() });
    expect(await response.json()).toEqual({
      id: 77,
      title: "Sin datos",
      artists: [],
      year: null,
      genres: [],
      styles: [],
      labels: [],
      country: null,
      formats: [],
      coverUrl: null,
      tracklist: [],
      discogsUrl: "https://www.discogs.com/release/77",
    });
  });

  it("cachea 7 días: la segunda lectura no vuelve a Discogs", async () => {
    mockHost(DISCOGS, () => json({ id: 4242, title: "Cacheado" }));
    const headers = await authHeader();
    expect((await call("/v1/discogs/releases/4242", { headers })).headers.get("X-Cache")).toBe("MISS");
    expect((await call("/v1/discogs/releases/4242", { headers })).headers.get("X-Cache")).toBe("HIT");
    expect(callsTo(DISCOGS)).toHaveLength(1);
  });

  it.each([["abc"], ["0"], ["-1"], ["12.5"], ["1e3"], ["9999999999999"]])(
    "id no válido (%s) → 400 bad_request",
    async (id) => {
      const response = await call(`/v1/discogs/releases/${id}`, { headers: await authHeader() });
      expect(response.status).toBe(400);
      expect(await errorCode(response)).toBe("bad_request");
      expect(callsTo(DISCOGS)).toHaveLength(0);
    },
  );

  it("un 404 de Discogs → 404 not_found", async () => {
    mockHost(DISCOGS, () => json({ message: "Release not found." }, { status: 404 }));
    const response = await call("/v1/discogs/releases/31337", { headers: await authHeader() });
    expect(response.status).toBe(404);
    expect(await errorCode(response)).toBe("not_found");
  });
});

describe("errores de Discogs", () => {
  it("429 → rate_limited conservando Retry-After", async () => {
    mockHost(DISCOGS, () => json({ message: "You are making requests too quickly." }, { status: 429, headers: { "Retry-After": "17" } }));
    const response = await call("/v1/discogs/artists?q=limite%20uno", { headers: await authHeader() });
    expect(response.status).toBe(429);
    expect(response.headers.get("Retry-After")).toBe("17");
    expect(await errorCode(response)).toBe("rate_limited");
  });

  it("429 sin Retry-After → se indica 60 s", async () => {
    mockHost(DISCOGS, () => json({ message: "Too many requests" }, { status: 429 }));
    const response = await call("/v1/discogs/releases?artistId=429", { headers: await authHeader() });
    expect(response.status).toBe(429);
    expect(response.headers.get("Retry-After")).toBe("60");
  });

  it.each([[500], [503], [401], [403]])("estado %i → 502 upstream_error", async (status) => {
    mockHost(DISCOGS, () => new Response("fallo interno secreto de Discogs", { status }));
    const response = await call(`/v1/discogs/artists?q=error%20${status}`, { headers: await authHeader() });
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
  });

  it("un 404 en una búsqueda es un fallo de Discogs → 502 upstream_error", async () => {
    mockHost(DISCOGS, () => json({ message: "not found" }, { status: 404 }));
    const response = await call("/v1/discogs/artists?q=error%20404", { headers: await authHeader() });
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
  });

  it("fallo de red o JSON ilegible → 502 upstream_error", async () => {
    mockHost(DISCOGS, () => {
      throw new TypeError("connection reset");
    });
    const network = await call("/v1/discogs/artists?q=sin%20red", { headers: await authHeader() });
    expect(network.status).toBe(502);
    expect(await errorCode(network)).toBe("upstream_error");

    mockHost(DISCOGS, () => new Response("<html>mantenimiento</html>", { status: 200 }));
    const garbage = await call("/v1/discogs/artists?q=html%20roto", { headers: await authHeader() });
    expect(garbage.status).toBe(502);
    expect(await errorCode(garbage)).toBe("upstream_error");
  });

  it("los errores nunca contienen el cuerpo de Discogs ni los secretos, y no se cachean", async () => {
    mockHost(DISCOGS, () => new Response(`detalle interno key=${TEST_DISCOGS_KEY}`, { status: 500 }));
    const headers = await authHeader();
    const failed = await call("/v1/discogs/artists?q=no%20filtrar", { headers });
    const text = await failed.text();
    expect(text).not.toContain("detalle interno");
    expect(text).not.toContain(TEST_DISCOGS_KEY);
    expect(text).not.toContain(TEST_DISCOGS_SECRET);
    expect(failed.headers.get("Cache-Control")).toBe("no-store");

    // Cuando Discogs se recupera, la misma búsqueda funciona (el error no quedó en caché).
    mockHost(DISCOGS, () => json({ results: [{ id: 8, title: "Recuperado" }] }));
    const ok = await call("/v1/discogs/artists?q=no%20filtrar", { headers });
    expect(ok.status).toBe(200);
    expect(await ok.json()).toEqual({ results: [{ id: 8, name: "Recuperado" }] });
  });

  it("sin secretos configurados → 502 sin llamar a Discogs", async () => {
    const response = await call("/v1/discogs/artists?q=sin%20claves", {
      headers: await authHeader(),
      env: { DISCOGS_KEY: "", DISCOGS_SECRET: "" },
    });
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
    expect(callsTo(DISCOGS)).toHaveLength(0);
  });
});

describe("caché de respuestas", () => {
  it("si la caché falla, la búsqueda funciona igual (solo se pierde la optimización)", async () => {
    mockHost(DISCOGS, () => json({ results: [{ id: 3, title: "Sin caché" }] }));
    cache.failing = true;
    const headers = await authHeader();

    for (let i = 0; i < 2; i++) {
      const response = await call("/v1/discogs/artists?q=cache%20caida", { headers });
      expect(response.status).toBe(200);
      expect(response.headers.get("X-Cache")).toBe("MISS");
      expect(await response.json()).toEqual({ results: [{ id: 3, name: "Sin caché" }] });
    }
    expect(callsTo(DISCOGS)).toHaveLength(2);
  });

  it("las respuestas JSON son privadas: el CDN de Netlify no debe guardarlas", async () => {
    mockHost(DISCOGS, () => json({ results: [] }));
    const response = await call("/v1/discogs/artists?q=no%20cdn", { headers: await authHeader() });
    expect(response.headers.get("Cache-Control")).toBe("private, max-age=3600");
    expect(response.headers.get("Netlify-CDN-Cache-Control")).toBeNull();
    expect(response.headers.get("Netlify-Cache-Tag")).toBeNull();
  });
});
