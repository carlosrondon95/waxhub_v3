import { describe, expect, it } from "vitest";
import { IMG_MAX_BYTES } from "../src/routes/img";
import { cache, call, callsTo, errorCode, mockHost, outbound } from "./helpers";

const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]);

function imgPath(target: string): string {
  return `/v1/img?u=${encodeURIComponent(target)}`;
}

function jpegResponse(init: ResponseInit = {}): Response {
  return new Response(JPEG, { ...init, headers: { "Content-Type": "image/jpeg", ...init.headers } });
}

describe("GET /v1/img", () => {
  it("sirve una imagen de Discogs sin token, con CORS abierto y caché de 1 día", async () => {
    mockHost("i.discogs.com", () => jpegResponse());

    const target = "https://i.discogs.com/abc123/rs:fit/g:sm/q:90/h:600/w:600/czM6Ly9kaXNjb2dz/cover.jpeg";
    const response = await call(imgPath(target), { headers: { Origin: "https://cualquier-sitio.example" } });

    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe("image/jpeg");
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("*");
    expect(response.headers.get("Cache-Control")).toBe("public, max-age=86400");
    expect(new Uint8Array(await response.arrayBuffer())).toEqual(JPEG);

    const [upstream] = callsTo("i.discogs.com");
    expect(upstream?.url.href).toBe(target);
    expect(upstream?.headers.get("User-Agent")).toBe("WaxHub/2.0");
    // Al host externo no se le reenvía nada del cliente.
    expect(upstream?.headers.get("Origin")).toBeNull();
    expect(upstream?.headers.get("Authorization")).toBeNull();
  });

  it.each([["i.discogs.com"], ["img.discogs.com"], ["st.discogs.com"]])("permite el host %s", async (host) => {
    mockHost(host, () => jpegResponse());
    const response = await call(imgPath(`https://${host}/permitido-${host}.jpg`));
    expect(response.status).toBe(200);
    expect(callsTo(host)).toHaveLength(1);
  });

  it.each([
    ["sin parámetro u", "/v1/img"],
    ["u vacío", "/v1/img?u="],
    ["no es una URL", imgPath("cover.jpg")],
    ["otro host", imgPath("https://example.com/cover.jpg")],
    ["http en vez de https", imgPath("http://i.discogs.com/cover.jpg")],
    ["subdominio no listado", imgPath("https://api.discogs.com/releases/1")],
    ["host que solo empieza igual", imgPath("https://i.discogs.com.evil.example/cover.jpg")],
    ["host que solo termina igual", imgPath("https://evil-i.discogs.com/cover.jpg")],
    ["host real escondido como usuario", imgPath("https://i.discogs.com@evil.example/cover.jpg")],
    ["credenciales en la URL", imgPath("https://user:pass@i.discogs.com/cover.jpg")],
    ["puerto explícito", imgPath("https://i.discogs.com:8443/cover.jpg")],
    ["punto final en el host", imgPath("https://i.discogs.com./cover.jpg")],
    ["barra invertida para confundir al parser", imgPath("https://evil.example\\@i.discogs.com/cover.jpg")],
    ["IP interna", imgPath("https://127.0.0.1/cover.jpg")],
    ["metadatos de nube", imgPath("https://169.254.169.254/latest/meta-data/")],
    ["esquema file", imgPath("file:///etc/passwd")],
    ["esquema data", imgPath("data:image/png;base64,iVBORw0KGgo=")],
    ["URL enorme", imgPath(`https://i.discogs.com/${"a".repeat(2100)}.jpg`)],
  ])("rechaza %s → 400 sin hacer ninguna petición saliente", async (_name, path) => {
    const response = await call(path);
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
    expect(outbound).toHaveLength(0);
  });

  it.each([
    ["HTML", "text/html; charset=utf-8"],
    ["JSON", "application/json"],
    ["binario genérico", "application/octet-stream"],
    ["sin Content-Type", ""],
  ])("rechaza respuestas que no son imagen (%s) → 400", async (_name, contentType) => {
    mockHost("i.discogs.com", () => {
      const headers = new Headers();
      if (contentType !== "") headers.set("Content-Type", contentType);
      return new Response("<html>no soy una imagen</html>", { headers });
    });
    const response = await call(imgPath(`https://i.discogs.com/no-imagen-${encodeURIComponent(contentType)}.jpg`));
    expect(response.status).toBe(400);
    const text = await response.clone().text();
    expect(text).not.toContain("no soy una imagen");
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("rechaza respuestas de error del origen aunque digan ser imagen → 400", async () => {
    mockHost("i.discogs.com", () => jpegResponse({ status: 404 }));
    const response = await call(imgPath("https://i.discogs.com/no-existe.jpg"));
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("rechaza imágenes de más de 5 MB anunciadas en Content-Length → 400", async () => {
    mockHost("i.discogs.com", () => jpegResponse({ headers: { "Content-Length": String(IMG_MAX_BYTES + 1) } }));
    const response = await call(imgPath("https://i.discogs.com/enorme-declarada.jpg"));
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("rechaza imágenes de más de 5 MB aunque no anuncien su tamaño → 400", async () => {
    mockHost("i.discogs.com", () => {
      // Flujo sin Content-Length que supera el tope.
      const chunk = new Uint8Array(1024 * 1024);
      let sent = 0;
      const body = new ReadableStream<Uint8Array>({
        pull(controller) {
          if (sent >= 6) return controller.close();
          sent++;
          controller.enqueue(chunk);
        },
      });
      return new Response(body, { headers: { "Content-Type": "image/jpeg" } });
    });
    const response = await call(imgPath("https://i.discogs.com/enorme-en-streaming.jpg"));
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("acepta una imagen justo en el límite de 5 MB", async () => {
    mockHost("i.discogs.com", () =>
      new Response(new Uint8Array(IMG_MAX_BYTES), { headers: { "Content-Type": "image/png" } }),
    );
    const response = await call(imgPath("https://i.discogs.com/justo-en-el-limite.png"));
    expect(response.status).toBe(200);
    expect((await response.arrayBuffer()).byteLength).toBe(IMG_MAX_BYTES);
  });

  describe("redirecciones", () => {
    it("no sigue una redirección hacia un host no permitido → 400", async () => {
      mockHost("i.discogs.com", () =>
        new Response(null, { status: 302, headers: { Location: "https://evil.example/robar.jpg" } }),
      );
      const response = await call(imgPath("https://i.discogs.com/redirige-fuera.jpg"));
      expect(response.status).toBe(400);
      expect(await errorCode(response)).toBe("bad_request");
      expect(callsTo("evil.example")).toHaveLength(0);
    });

    it("no sigue una redirección que baja a http → 400", async () => {
      mockHost("i.discogs.com", () =>
        new Response(null, { status: 301, headers: { Location: "http://i.discogs.com/inseguro.jpg" } }),
      );
      const response = await call(imgPath("https://i.discogs.com/redirige-a-http.jpg"));
      expect(response.status).toBe(400);
      expect(outbound).toHaveLength(1);
    });

    it("sigue una redirección entre hosts permitidos", async () => {
      mockHost("img.discogs.com", () =>
        new Response(null, { status: 301, headers: { Location: "https://i.discogs.com/nuevo-sitio.jpg" } }),
      );
      mockHost("i.discogs.com", () => jpegResponse());
      const response = await call(imgPath("https://img.discogs.com/sitio-antiguo.jpg"));
      expect(response.status).toBe(200);
      expect(callsTo("i.discogs.com")[0]?.url.pathname).toBe("/nuevo-sitio.jpg");
    });

    it("corta las cadenas de redirecciones → 400", async () => {
      let hops = 0;
      mockHost("i.discogs.com", () =>
        new Response(null, { status: 302, headers: { Location: `https://i.discogs.com/bucle-${++hops}.jpg` } }),
      );
      const response = await call(imgPath("https://i.discogs.com/bucle-0.jpg"));
      expect(response.status).toBe(400);
      expect(hops).toBeLessThanOrEqual(4);
    });
  });

  it("si la descarga falla por red → 502 upstream_error", async () => {
    mockHost("i.discogs.com", () => {
      throw new TypeError("connection refused");
    });
    const response = await call(imgPath("https://i.discogs.com/sin-red.jpg"));
    expect(response.status).toBe(502);
    expect(await errorCode(response)).toBe("upstream_error");
    // También los errores de la ruta pública se pueden leer desde cualquier origen.
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("*");
  });

  it("cachea la respuesta: la segunda petición no vuelve a Discogs", async () => {
    mockHost("i.discogs.com", () => jpegResponse());
    const path = imgPath("https://i.discogs.com/cacheada.jpg");

    expect((await call(path)).status).toBe(200);
    const second = await call(path);
    expect(second.status).toBe(200);
    expect(second.headers.get("Access-Control-Allow-Origin")).toBe("*");
    expect(second.headers.get("Content-Type")).toBe("image/jpeg");
    expect(new Uint8Array(await second.arrayBuffer())).toEqual(JPEG);
    expect(callsTo("i.discogs.com")).toHaveLength(1);
  });

  it("los errores no se cachean", async () => {
    const path = imgPath("https://i.discogs.com/primero-falla.jpg");
    mockHost("i.discogs.com", () => new Response("mantenimiento", { status: 503 }));
    expect((await call(path)).status).toBe(400);

    mockHost("i.discogs.com", () => jpegResponse());
    expect((await call(path)).status).toBe(200);
  });

  describe("caché del CDN de Netlify", () => {
    it("la imagen se cachea en el CDN un día y la clave solo depende de `u`", async () => {
      mockHost("i.discogs.com", () => jpegResponse());
      const path = imgPath("https://i.discogs.com/cdn-portada.jpg");

      for (const response of [await call(path), await call(path)]) {
        // Igual en la primera respuesta que en la servida desde la caché de la función.
        expect(response.headers.get("Cache-Control")).toBe("public, max-age=86400");
        expect(response.headers.get("Netlify-CDN-Cache-Control")).toBe("public, max-age=86400, durable");
        expect(response.headers.get("Netlify-Vary")).toBe("query=u");
      }
    });

    it("los errores no se cachean en el CDN", async () => {
      const rejected = await call(imgPath("https://example.com/no.jpg"));
      expect(rejected.status).toBe(400);
      expect(rejected.headers.get("Cache-Control")).toBe("no-store");
      expect(rejected.headers.get("Netlify-CDN-Cache-Control")).toBeNull();
    });
  });

  it("si la caché de respuestas falla, la imagen se sirve igualmente", async () => {
    mockHost("i.discogs.com", () => jpegResponse());
    cache.failing = true;
    const path = imgPath("https://i.discogs.com/sin-cache.jpg");

    expect((await call(path)).status).toBe(200);
    expect((await call(path)).status).toBe(200);
    expect(callsTo("i.discogs.com")).toHaveLength(2);
  });
});
