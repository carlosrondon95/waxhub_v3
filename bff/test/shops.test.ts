import { describe, expect, it, vi } from "vitest";
import { bucketRadius, clampRadius, OVERPASS_ENDPOINTS } from "../src/routes/shops";
import { authHeader, call, callsTo, errorCode, json, mockHost, outbound, type OutboundCall } from "./helpers";

const [MAIN, MIRROR, MIRROR_2] = OVERPASS_ENDPOINTS.map((endpoint) => new URL(endpoint).hostname) as [
  string,
  string,
  string,
];

/** Consulta Overpass QL que recibió el servidor simulado. */
function overpassQuery(request: OutboundCall | undefined): string {
  return new URLSearchParams(request?.body ?? "").get("data") ?? "";
}

/** Radio (en metros) de la cláusula `around` de la consulta. */
function aroundOf(request: OutboundCall | undefined): { radius: number; lat: string; lng: string } {
  const match = overpassQuery(request).match(/\(around:(\d+),(-?[\d.]+),(-?[\d.]+)\)/);
  return { radius: Number(match?.[1]), lat: match?.[2] ?? "", lng: match?.[3] ?? "" };
}

describe("GET /v1/shops", () => {
  it("exige token", async () => {
    const response = await call("/v1/shops?lat=40.4168&lng=-3.7038&radius=5000");
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
    expect(outbound).toHaveLength(0);
  });

  it("mapea nodos, vías y relaciones de OpenStreetMap al contrato", async () => {
    mockHost(MAIN, () =>
      json({
        version: 0.6,
        elements: [
          {
            type: "node",
            id: 111,
            lat: 40.4201,
            lon: -3.7051,
            tags: {
              shop: "music",
              name: "Discos Babel",
              "addr:street": "Calle del Pez",
              "addr:housenumber": "12",
              "addr:postcode": "28004",
              "addr:city": "Madrid",
              phone: "+34 910 000 000",
              website: "https://discosbabel.example",
              opening_hours: "Mo-Sa 10:00-20:00",
              music: "vinyl;cd",
            },
          },
          {
            // Vía: las coordenadas vienen en `center`.
            type: "way",
            id: 222,
            center: { lat: 40.4159, lon: -3.7074 },
            tags: {
              shop: "music",
              name: "La Metralleta",
              "contact:phone": "+34 911 111 111",
              "contact:website": "www.lametralleta.example",
              vinyl: "only",
            },
          },
          {
            // Relación sin nombre ni datos: nombre por defecto y nulos.
            type: "relation",
            id: 333,
            center: { lat: 40.425, lon: -3.695 },
            tags: { shop: "music", music: "instruments", vinyl: "no" },
          },
          // Se descartan: sin coordenadas y tipo desconocido.
          { type: "way", id: 444, tags: { shop: "music", name: "Sin centro" } },
          { type: "area", id: 555, lat: 40.41, lon: -3.7, tags: { name: "Tipo raro" } },
        ],
      }),
    );

    const response = await call("/v1/shops?lat=40.4168&lng=-3.7038&radius=5000", { headers: await authHeader() });
    expect(response.status).toBe(200);
    const body = (await response.json()) as { results: { id: string }[]; attribution: string };

    expect(body.attribution).toBe("© OpenStreetMap contributors");
    // Ordenadas de más cerca a más lejos del punto pedido.
    expect(body.results).toEqual([
      {
        id: "way/222",
        name: "La Metralleta",
        lat: 40.4159,
        lng: -3.7074,
        address: null,
        phone: "+34 911 111 111",
        website: "https://www.lametralleta.example",
        openingHours: null,
        vinyl: true,
      },
      {
        id: "node/111",
        name: "Discos Babel",
        lat: 40.4201,
        lng: -3.7051,
        address: "Calle del Pez 12, 28004 Madrid",
        phone: "+34 910 000 000",
        website: "https://discosbabel.example",
        openingHours: "Mo-Sa 10:00-20:00",
        vinyl: true,
      },
      {
        id: "relation/333",
        name: "Tienda de música",
        lat: 40.425,
        lng: -3.695,
        address: null,
        phone: null,
        website: null,
        openingHours: null,
        vinyl: false,
      },
    ]);
  });

  it("consulta shop=music en nodos, vías y relaciones con `out center tags` y el User-Agent configurado", async () => {
    mockHost(MAIN, () => json({ elements: [] }));
    await call("/v1/shops?lat=48.8566&lng=2.3522&radius=2000", { headers: await authHeader() });

    const [request] = callsTo(MAIN);
    expect(request?.method).toBe("POST");
    expect(request?.url.href).toBe(OVERPASS_ENDPOINTS[0]);
    expect(request?.headers.get("User-Agent")).toBe("WaxHub/2.0");

    const query = overpassQuery(request);
    expect(query).toContain('node["shop"="music"](around:');
    expect(query).toContain('way["shop"="music"](around:');
    expect(query).toContain('relation["shop"="music"](around:');
    expect(query).toContain("out center tags;");
    // Centro redondeado a 2 decimales.
    expect(aroundOf(request)).toMatchObject({ lat: "48.86", lng: "2.35" });
  });

  it("no ejecuta enlaces con esquemas peligrosos en `website`", async () => {
    mockHost(MAIN, () =>
      json({
        elements: [{ type: "node", id: 1, lat: 10.001, lon: 10.001, tags: { name: "Rara", website: "javascript:alert(1)" } }],
      }),
    );
    const response = await call("/v1/shops?lat=10&lng=10&radius=1000", { headers: await authHeader() });
    const body = (await response.json()) as { results: { website: string | null }[] };
    expect(body.results[0]?.website).toBeNull();
  });

  describe("radio", () => {
    it("clampRadius limita a 500–50000 m y bucketRadius agrupa por tramos", () => {
      expect(clampRadius(-10)).toBe(500);
      expect(clampRadius(1)).toBe(500);
      expect(clampRadius(500)).toBe(500);
      expect(clampRadius(7300.4)).toBe(7300);
      expect(clampRadius(50_000)).toBe(50_000);
      expect(clampRadius(9_999_999)).toBe(50_000);

      expect(bucketRadius(500)).toBe(500);
      expect(bucketRadius(501)).toBe(1000);
      expect(bucketRadius(7300)).toBe(10_000);
      expect(bucketRadius(50_000)).toBe(50_000);
    });

    it("un radio menor que el mínimo se sube a 500 m", async () => {
      mockHost(MAIN, () =>
        json({
          elements: [
            { type: "node", id: 1, lat: 20.003, lon: 20, tags: { name: "A 330 m" } },
            { type: "node", id: 2, lat: 20.007, lon: 20, tags: { name: "A 780 m" } },
          ],
        }),
      );
      const response = await call("/v1/shops?lat=20&lng=20&radius=1", { headers: await authHeader() });
      expect(response.status).toBe(200);
      const body = (await response.json()) as { results: { name: string }[] };
      // Con radio 1 m no saldría ninguna; con el mínimo de 500 m sale la primera.
      expect(body.results.map((shop) => shop.name)).toEqual(["A 330 m"]);
      // Tramo de 500 m más el margen por redondear el centro.
      expect(aroundOf(callsTo(MAIN)[0]).radius).toBe(500 + 800);
    });

    it("un radio mayor que el máximo se baja a 50 km", async () => {
      mockHost(MAIN, () =>
        json({
          elements: [
            { type: "node", id: 1, lat: 30.4, lon: 30, tags: { name: "A 44 km" } },
            { type: "node", id: 2, lat: 30.6, lon: 30, tags: { name: "A 67 km" } },
          ],
        }),
      );
      const response = await call("/v1/shops?lat=30&lng=30&radius=900000", { headers: await authHeader() });
      const body = (await response.json()) as { results: { name: string }[] };
      expect(body.results.map((shop) => shop.name)).toEqual(["A 44 km"]);
      expect(aroundOf(callsTo(MAIN)[0]).radius).toBe(50_000 + 800);
    });

    it("sin radius usa 5 km por defecto", async () => {
      mockHost(MAIN, () => json({ elements: [] }));
      const response = await call("/v1/shops?lat=35&lng=35", { headers: await authHeader() });
      expect(response.status).toBe(200);
      expect(aroundOf(callsTo(MAIN)[0]).radius).toBe(5000 + 800);
    });
  });

  it.each([
    ["sin lat", "/v1/shops?lng=2&radius=1000"],
    ["sin lng", "/v1/shops?lat=2&radius=1000"],
    ["lat no numérico", "/v1/shops?lat=abc&lng=2"],
    ["lat fuera de rango", "/v1/shops?lat=91&lng=2"],
    ["lng fuera de rango", "/v1/shops?lat=2&lng=-181"],
    ["lat vacío", "/v1/shops?lat=&lng=2"],
    ["lat infinito", "/v1/shops?lat=Infinity&lng=2"],
    ["lat hexadecimal", "/v1/shops?lat=0x10&lng=2"],
    ["radius no numérico", "/v1/shops?lat=2&lng=2&radius=cerca"],
    ["inyección en lat", "/v1/shops?lat=2);node(1&lng=2"],
  ])("%s → 400 bad_request sin consultar Overpass", async (_name, path) => {
    const response = await call(path, { headers: await authHeader() });
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
    expect(callsTo(MAIN)).toHaveLength(0);
  });

  it("cachea 24 h por centro redondeado y tramo de radio", async () => {
    mockHost(MAIN, () =>
      json({ elements: [{ type: "node", id: 9, lat: 51.5001, lon: -0.1201, tags: { name: "Rough Trade" } }] }),
    );
    const headers = await authHeader();

    const first = await call("/v1/shops?lat=51.5012&lng=-0.1193&radius=4000", { headers });
    expect(first.headers.get("X-Cache")).toBe("MISS");
    expect(first.headers.get("Cache-Control")).toBe("private, max-age=86400");

    // Otro usuario a unos metros, con un radio del mismo tramo (2001–5000 m).
    const second = await call("/v1/shops?lat=51.4996&lng=-0.1204&radius=5000", {
      headers: await authHeader({ uid: "vecino" }),
    });
    expect(second.headers.get("X-Cache")).toBe("HIT");
    expect(((await second.json()) as { results: unknown[] }).results).toHaveLength(1);
    expect(callsTo(MAIN)).toHaveLength(1);

    // Un tramo de radio distinto es otra consulta.
    await call("/v1/shops?lat=51.5012&lng=-0.1193&radius=20000", { headers });
    expect(callsTo(MAIN)).toHaveLength(2);
  });

  describe("servidores de reserva", () => {
    it("si el principal falla, usa el espejo", async () => {
      mockHost(MAIN, () => new Response("Gateway Timeout", { status: 504 }));
      mockHost(MIRROR, () =>
        json({ elements: [{ type: "node", id: 5, lat: 60.001, lon: 60.001, tags: { name: "Del espejo" } }] }),
      );
      const response = await call("/v1/shops?lat=60&lng=60&radius=1000", { headers: await authHeader() });
      expect(response.status).toBe(200);
      const body = (await response.json()) as { results: { name: string }[] };
      expect(body.results[0]?.name).toBe("Del espejo");
      expect(callsTo(MAIN)).toHaveLength(1);
      expect(callsTo(MIRROR)).toHaveLength(1);
      expect(callsTo(MIRROR_2)).toHaveLength(0);
    });

    it("un `remark` de Overpass (consulta agotada) cuenta como fallo", async () => {
      mockHost(MAIN, () => json({ elements: [], remark: "runtime error: Query timed out" }));
      mockHost(MIRROR, () => {
        throw new TypeError("network error");
      });
      mockHost(MIRROR_2, () => json({ elements: [{ type: "node", id: 6, lat: 61.001, lon: 61.001 }] }));
      const response = await call("/v1/shops?lat=61&lng=61&radius=1000", { headers: await authHeader() });
      expect(response.status).toBe(200);
      expect(((await response.json()) as { results: unknown[] }).results).toHaveLength(1);
    });

    it("si fallan todos → 502 upstream_error sin copiar la respuesta de Overpass, y no se cachea", async () => {
      for (const host of [MAIN, MIRROR, MIRROR_2]) {
        mockHost(host, () => new Response("rate_limited: detalle interno de overpass", { status: 429 }));
      }
      const headers = await authHeader();
      const failed = await call("/v1/shops?lat=62&lng=62&radius=1000", { headers });
      expect(failed.status).toBe(502);
      const text = await failed.clone().text();
      expect(text).not.toContain("detalle interno");
      expect(await errorCode(failed)).toBe("upstream_error");

      mockHost(MAIN, () => json({ elements: [] }));
      const ok = await call("/v1/shops?lat=62&lng=62&radius=1000", { headers });
      expect(ok.status).toBe(200);
      expect(ok.headers.get("X-Cache")).toBe("MISS");
    });

    it("si Overpass está caído pero hay datos de hace más de 24 h, se sirven (STALE)", async () => {
      const path = "/v1/shops?lat=63&lng=63&radius=1000";
      const failAll = () => {
        for (const host of [MAIN, MIRROR, MIRROR_2]) mockHost(host, () => new Response("busy", { status: 502 }));
      };

      mockHost(MAIN, () => json({ elements: [{ type: "node", id: 7, lat: 63.001, lon: 63.001, tags: { name: "Antigua" } }] }));
      const fresh = await call(path, { headers: await authHeader() });
      expect(fresh.headers.get("X-Cache")).toBe("MISS");

      vi.useFakeTimers({ toFake: ["Date"] });
      try {
        // 25 horas después los datos ya no son frescos y Overpass no responde.
        vi.setSystemTime(Date.now() + 25 * 60 * 60 * 1000);
        failAll();
        const stale = await call(path, { headers: await authHeader() });
        expect(stale.status).toBe(200);
        expect(stale.headers.get("X-Cache")).toBe("STALE");
        // El cliente la guarda poco tiempo para volver a intentarlo pronto.
        expect(stale.headers.get("Cache-Control")).toBe("private, max-age=300");
        const staleBody = (await stale.json()) as { results: { name: string }[]; attribution: string };
        expect(staleBody.results.map((shop) => shop.name)).toEqual(["Antigua"]);
        expect(staleBody.attribution).toBe("© OpenStreetMap contributors");
        expect(callsTo(MAIN)).toHaveLength(2);

        // Cuando Overpass vuelve, se actualiza.
        mockHost(MAIN, () =>
          json({
            elements: [
              { type: "node", id: 7, lat: 63.001, lon: 63.001, tags: { name: "Antigua" } },
              { type: "node", id: 8, lat: 63.002, lon: 63.002, tags: { name: "Nueva" } },
            ],
          }),
        );
        const refreshed = await call(path, { headers: await authHeader() });
        expect(refreshed.headers.get("X-Cache")).toBe("MISS");
        expect(((await refreshed.json()) as { results: unknown[] }).results).toHaveLength(2);
      } finally {
        vi.useRealTimers();
      }
    });
  });
});
