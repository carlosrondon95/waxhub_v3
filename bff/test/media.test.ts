import { describe, expect, it, vi } from "vitest";
import { fileCacheTag, MEDIA_CDN_TTL_SECONDS, MEDIA_MAX_BYTES, userCacheTag } from "../src/routes/media";
import { authHeader, BASE, call, cdn, errorCode, media, outbound, type TokenOptions } from "./helpers";

// Cabeceras mínimas de cada formato (magic bytes) con relleno.
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x01, 0x02, 0x03]);
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d]);
const WEBP = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50, 0x56, 0x50]);
const GIF = new Uint8Array([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00]);

async function upload(
  route: "avatar" | "covers",
  body: Uint8Array | string,
  contentType: string | null,
  token: TokenOptions | null = {},
): Promise<Response> {
  const headers: Record<string, string> = token === null ? {} : await authHeader(token);
  if (contentType !== null) headers["Content-Type"] = contentType;
  return call(route === "avatar" ? "/v1/media/avatar" : "/v1/media/covers", {
    method: route === "avatar" ? "PUT" : "POST",
    headers,
    body,
  });
}

async function uploadedUrl(response: Response): Promise<string> {
  expect(response.status).toBe(200);
  const body = (await response.json()) as { url: string };
  expect(Object.keys(body)).toEqual(["url"]);
  return body.url;
}

/** Ruta relativa de una URL devuelta por el BFF. */
function pathOf(url: string): string {
  expect(url.startsWith(`${BASE}/v1/media/`)).toBe(true);
  return url.slice(BASE.length);
}

async function keysOf(uid: string): Promise<string[]> {
  const [avatars, covers] = await Promise.all([media.list(`avatars/${uid}/`), media.list(`covers/${uid}/`)]);
  return [...avatars, ...covers];
}

describe("subida de imágenes: validación", () => {
  it.each([["avatar"], ["covers"]] as const)("%s exige token → 401", async (route) => {
    const response = await upload(route, JPEG, "image/jpeg", null);
    expect(response.status).toBe(401);
    expect(await errorCode(response)).toBe("unauthorized");
  });

  it.each([["avatar"], ["covers"]] as const)("%s exige correo verificado → 403", async (route) => {
    const uid = `sin-verificar-${route}`;
    const response = await upload(route, JPEG, "image/jpeg", { uid, emailVerified: false });
    expect(response.status).toBe(403);
    expect(await errorCode(response)).toBe("forbidden");
    expect(await keysOf(uid)).toEqual([]);
  });

  it("un token sin el claim email_verified cuenta como no verificado → 403", async () => {
    const response = await upload("covers", JPEG, "image/jpeg", { claims: { email_verified: undefined } });
    expect(response.status).toBe(403);
    // Tampoco vale el texto "true": tiene que ser el booleano.
    const asText = await upload("covers", JPEG, "image/jpeg", { claims: { email_verified: "true" } });
    expect(asText.status).toBe(403);
  });

  it.each([
    ["image/gif", GIF],
    ["image/svg+xml", "<svg xmlns='http://www.w3.org/2000/svg'/>"],
    ["application/octet-stream", JPEG],
    ["text/plain", "hola"],
    [null, JPEG],
  ] as const)("Content-Type %s → 415 unsupported_media_type", async (contentType, body) => {
    const response = await upload("covers", body, contentType, { uid: "tipos" });
    expect(response.status).toBe(415);
    expect(await errorCode(response)).toBe("unsupported_media_type");
    expect(await keysOf("tipos")).toEqual([]);
  });

  it.each([
    ["dice JPEG pero es PNG", "image/jpeg", PNG],
    ["dice PNG pero es JPEG", "image/png", JPEG],
    ["dice WebP pero es PNG", "image/webp", PNG],
    ["dice PNG pero es HTML", "image/png", new TextEncoder().encode("<script>alert(1)</script>")],
    ["RIFF que no es WebP (WAV)", "image/webp", new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x41, 0x56, 0x45])],
    ["archivo truncado", "image/png", new Uint8Array([0x89, 0x50])],
  ])("magic bytes que no coinciden (%s) → 415", async (_name, contentType, body) => {
    const response = await upload("avatar", body, contentType, { uid: "magia" });
    expect(response.status).toBe(415);
    expect(await errorCode(response)).toBe("unsupported_media_type");
    expect(await keysOf("magia")).toEqual([]);
  });

  it("más de 400 KB → 413 payload_too_large", async () => {
    const tooBig = new Uint8Array(MEDIA_MAX_BYTES + 1);
    tooBig.set(JPEG);
    const response = await upload("covers", tooBig, "image/jpeg", { uid: "grande" });
    expect(response.status).toBe(413);
    expect(await errorCode(response)).toBe("payload_too_large");
    expect(await keysOf("grande")).toEqual([]);
  });

  it("exactamente 400 KB se acepta", async () => {
    const limit = new Uint8Array(MEDIA_MAX_BYTES);
    limit.set(JPEG);
    const response = await upload("covers", limit, "image/jpeg", { uid: "justo" });
    expect(response.status).toBe(200);
  });

  it("cuerpo vacío → 400 bad_request", async () => {
    const response = await upload("avatar", new Uint8Array(0), "image/png");
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("acepta el Content-Type con parámetros y en mayúsculas", async () => {
    const response = await upload("covers", PNG, "IMAGE/PNG; charset=binary", { uid: "mayusculas" });
    expect(response.status).toBe(200);
  });
});

describe("ida y vuelta", () => {
  it.each([
    ["image/jpeg", JPEG, "jpg"],
    ["image/png", PNG, "png"],
    ["image/webp", WEBP, "webp"],
  ])("portada %s: se sube y se lee igual, pública y cacheable", async (contentType, bytes, ext) => {
    const uid = `portadas-${ext}`;
    const url = await uploadedUrl(await upload("covers", bytes, contentType, { uid }));
    expect(url).toMatch(new RegExp(`^${BASE}/v1/media/covers/${uid}/[0-9a-f-]{36}\\.${ext}$`));

    // Lectura sin token y desde cualquier origen.
    const response = await call(pathOf(url), { headers: { Origin: "https://otro-sitio.example" } });
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe(contentType);
    expect(response.headers.get("Cache-Control")).toBe("public, max-age=31536000, immutable");
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe("*");
    expect(new Uint8Array(await response.arrayBuffer())).toEqual(bytes);
    // Nada de esto necesita red.
    expect(outbound.filter((entry) => entry.url.hostname !== "www.googleapis.com")).toHaveLength(0);
  });

  it("la URL usa el origen por el que llegó la petición", async () => {
    const response = await call("/v1/media/covers", {
      method: "POST",
      headers: { ...(await authHeader({ uid: "origen" })), "Content-Type": "image/png" },
      body: PNG,
      base: "https://waxhub.example.netlify.app",
    });
    const { url } = (await response.json()) as { url: string };
    expect(url.startsWith("https://waxhub.example.netlify.app/v1/media/covers/origen/")).toBe(true);
  });

  it("avatar: cada subida sustituye a la anterior", async () => {
    const uid = "con-avatar";
    const first = await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid }));
    expect(first).toMatch(new RegExp(`^${BASE}/v1/media/avatars/${uid}/[0-9a-f]{32}\\.jpg$`));
    expect((await call(pathOf(first))).status).toBe(200);

    const second = await uploadedUrl(await upload("avatar", PNG, "image/png", { uid }));
    expect(second).not.toBe(first);
    expect(second.endsWith(".png")).toBe(true);

    // El anterior desaparece y solo queda una clave de avatar.
    const old = await call(pathOf(first));
    expect(old.status).toBe(404);
    expect(await errorCode(old)).toBe("not_found");
    const current = await call(pathOf(second));
    expect(current.headers.get("Content-Type")).toBe("image/png");
    expect(new Uint8Array(await current.arrayBuffer())).toEqual(PNG);
    expect(await keysOf(uid)).toHaveLength(1);
  });

  it("cambiar el avatar no toca las portadas ni los avatares de otros usuarios", async () => {
    const cover = await uploadedUrl(await upload("covers", PNG, "image/png", { uid: "ana" }));
    const otherAvatar = await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid: "ana2" }));
    await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid: "ana" }));
    await uploadedUrl(await upload("avatar", WEBP, "image/webp", { uid: "ana" }));

    expect((await call(pathOf(cover))).status).toBe(200);
    expect((await call(pathOf(otherAvatar))).status).toBe(200);
    expect(await keysOf("ana")).toHaveLength(2);
  });

  it.each([
    ["no existe", "/v1/media/covers/alguien/00000000-0000-0000-0000-000000000000.png"],
    ["extensión no admitida", "/v1/media/covers/alguien/00000000-0000-0000-0000-000000000000.gif"],
    ["nombre con caracteres raros", "/v1/media/avatars/alguien/..%2F..%2Fsecreto.png"],
    ["carpeta desconocida", "/v1/media/otros/alguien/00000000-0000-0000-0000-000000000000.png"],
  ])("lectura de una imagen que %s → 404 not_found", async (_name, path) => {
    const response = await call(path);
    expect(response.status).toBe(404);
    expect(await errorCode(response)).toBe("not_found");
  });
});

describe("borrado y propiedad", () => {
  it("el dueño borra su portada → 204 y deja de servirse", async () => {
    const uid = "borra-lo-suyo";
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));

    const response = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(response.status).toBe(204);
    expect(await response.text()).toBe("");
    expect((await call(pathOf(url))).status).toBe(404);

    // Borrar dos veces no es un error.
    const again = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(again.status).toBe(204);
  });

  it("otro usuario no puede borrarla → 403 forbidden y la imagen sigue ahí", async () => {
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid: "victima" }));

    const response = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid: "atacante" }) });
    expect(response.status).toBe(403);
    expect(await errorCode(response)).toBe("forbidden");
    expect((await call(pathOf(url))).status).toBe(200);
  });

  it("borrar sin token → 401 y la imagen sigue ahí", async () => {
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid: "anonimo-no" }));
    const response = await call(pathOf(url), { method: "DELETE" });
    expect(response.status).toBe(401);
    expect((await call(pathOf(url))).status).toBe(200);
  });

  it("un usuario sin correo verificado sí puede borrar lo suyo", async () => {
    const uid = "ya-no-verificado";
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));
    const response = await call(pathOf(url), {
      method: "DELETE",
      headers: await authHeader({ uid, emailVerified: false }),
    });
    expect(response.status).toBe(204);
  });

  it("nombre de archivo no válido en el borrado → 400", async () => {
    const response = await call("/v1/media/covers/quien/archivo.exe", {
      method: "DELETE",
      headers: await authHeader({ uid: "quien" }),
    });
    expect(response.status).toBe(400);
    expect(await errorCode(response)).toBe("bad_request");
  });

  it("DELETE /v1/media borra todo lo del usuario y nada de los demás", async () => {
    const mine = [
      await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid: "se-va" })),
      await uploadedUrl(await upload("covers", PNG, "image/png", { uid: "se-va" })),
      await uploadedUrl(await upload("covers", WEBP, "image/webp", { uid: "se-va" })),
    ];
    // Otro usuario cuyo uid empieza igual: no debe verse afectado.
    const theirs = [
      await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid: "se-va-2" })),
      await uploadedUrl(await upload("covers", PNG, "image/png", { uid: "se-va-2" })),
    ];

    const response = await call("/v1/media", { method: "DELETE", headers: await authHeader({ uid: "se-va" }) });
    expect(response.status).toBe(204);
    expect(await response.text()).toBe("");

    for (const url of mine) expect((await call(pathOf(url))).status).toBe(404);
    for (const url of theirs) expect((await call(pathOf(url))).status).toBe(200);
    expect(await keysOf("se-va")).toEqual([]);
    expect(await keysOf("se-va-2")).toHaveLength(2);
  });

  it("DELETE /v1/media exige token y funciona aunque no haya nada que borrar", async () => {
    const anonymous = await call("/v1/media", { method: "DELETE" });
    expect(anonymous.status).toBe(401);
    expect(await errorCode(anonymous)).toBe("unauthorized");

    const empty = await call("/v1/media", { method: "DELETE", headers: await authHeader({ uid: "sin-nada" }) });
    expect(empty.status).toBe(204);
  });
});

describe("caché del CDN de Netlify", () => {
  /** Etiqueta de archivo que corresponde a una URL devuelta por el BFF. */
  function fileTag(url: string): string {
    const file = url.slice(url.lastIndexOf("/") + 1);
    return fileCacheTag(file);
  }

  it("las lecturas se cachean en el CDN un día, con etiquetas de usuario y de archivo", async () => {
    const url = await uploadedUrl(await upload("covers", PNG, "image/png", { uid: "cdn-lectura" }));
    const response = await call(pathOf(url));

    // El navegador la guarda un año (contrato); el CDN, un día y en su caché compartida.
    expect(response.headers.get("Cache-Control")).toBe("public, max-age=31536000, immutable");
    expect(response.headers.get("Netlify-CDN-Cache-Control")).toBe(`public, max-age=${MEDIA_CDN_TTL_SECONDS}, durable`);
    expect(MEDIA_CDN_TTL_SECONDS).toBe(86_400);
    const tags = response.headers.get("Netlify-Cache-Tag")?.split(",") ?? [];
    expect(tags).toEqual([userCacheTag("cdn-lectura"), fileTag(url)]);
    expect(tags).toEqual(["media-user-cdn-lectura", expect.stringMatching(/^media-file-[0-9a-f-]{36}$/)]);
  });

  it("los errores de lectura no se cachean en el CDN", async () => {
    const response = await call("/v1/media/covers/cdn-nadie/00000000-0000-0000-0000-000000000000.png");
    expect(response.status).toBe(404);
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    expect(response.headers.get("Netlify-CDN-Cache-Control")).toBeNull();
  });

  it("subir no purga nada (es una URL nueva)", async () => {
    await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid: "cdn-subida" }));
    await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid: "cdn-subida" }));
    expect(cdn.calls).toEqual([]);
  });

  it("borrar una portada purga su etiqueta", async () => {
    const uid = "cdn-borra-portada";
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));
    const response = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(response.status).toBe(204);
    expect(cdn.calls).toEqual([[fileTag(url)]]);
  });

  it("cambiar el avatar purga solo el avatar anterior", async () => {
    const uid = "cdn-cambia-avatar";
    const first = await uploadedUrl(await upload("avatar", JPEG, "image/jpeg", { uid }));
    expect(cdn.calls).toEqual([]);
    await uploadedUrl(await upload("avatar", PNG, "image/png", { uid }));
    expect(cdn.calls).toEqual([[fileTag(first)]]);
  });

  it("DELETE /v1/media purga la etiqueta del usuario", async () => {
    const uid = "cdn-baja";
    await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));
    const response = await call("/v1/media", { method: "DELETE", headers: await authHeader({ uid }) });
    expect(response.status).toBe(204);
    expect(cdn.calls).toEqual([[userCacheTag(uid)]]);
  });

  it("un intento de borrado ajeno no purga nada", async () => {
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid: "cdn-victima" }));
    const response = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid: "cdn-atacante" }) });
    expect(response.status).toBe(403);
    expect(cdn.calls).toEqual([]);
  });

  it("si la purga falla, el borrado se completa igualmente (204)", async () => {
    const uid = "cdn-purga-falla";
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));
    cdn.failing = true;
    const logged = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const response = await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid }) });
    expect(response.status).toBe(204);
    expect(await keysOf(uid)).toEqual([]);
    expect(logged).toHaveBeenCalledTimes(1);
    // El aviso no incluye el uid ni el nombre del archivo.
    expect(String(logged.mock.calls[0]?.[0])).not.toContain(uid);
  });
});

describe("almacén de imágenes no disponible", () => {
  it("subir, leer y borrar responden 502 upstream_error sin detalles internos", async () => {
    const uid = "almacen-caido";
    const url = await uploadedUrl(await upload("covers", JPEG, "image/jpeg", { uid }));
    media.failing = true;

    const responses = [
      await upload("covers", JPEG, "image/jpeg", { uid }),
      await upload("avatar", JPEG, "image/jpeg", { uid }),
      await call(pathOf(url)),
      await call(pathOf(url), { method: "DELETE", headers: await authHeader({ uid }) }),
      await call("/v1/media", { method: "DELETE", headers: await authHeader({ uid }) }),
    ];
    for (const response of responses) {
      expect(response.status).toBe(502);
      const text = await response.clone().text();
      expect(text).not.toContain("simulado");
      expect(await errorCode(response)).toBe("upstream_error");
    }
    // Sin borrado confirmado no se purga nada.
    expect(cdn.calls).toEqual([]);

    media.failing = false;
    expect((await call(pathOf(url))).status).toBe(200);
  });
});
