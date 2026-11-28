# WaxHub BFF

Backend ligero de WaxHub sobre **Cloudflare Workers (plan gratuito)**. Sustituye a las
antiguas Cloud Functions y hace cuatro cosas:

1. **Discogs**: busca artistas y discos sin exponer las credenciales de la API en la app.
2. **Tiendas de discos**: las localiza con OpenStreetMap (API Overpass), sin Google Maps.
3. **Proxy de portadas**: sirve las imágenes de Discogs con CORS para Flutter web.
4. **Imágenes de usuario**: guarda avatares y portadas manuales en Workers KV.

Solo usa Workers + KV + Cache API. Nada de R2, D1, Durable Objects ni servicios de pago.

Stack: TypeScript, [Hono](https://hono.dev), `jose` (JWT), wrangler, vitest con
`@cloudflare/vitest-plugin` (los tests corren dentro del runtime real de Workers).

---

## Puesta en marcha en local

No hace falta cuenta de Cloudflare para desarrollar ni para pasar los tests.

Requisitos: Node.js 22.12 o superior (lo exigen wrangler y vitest).

```bash
cd bff
npm install
```

### 1. Secretos locales (`.dev.vars`)

Copia el ejemplo y pon tus credenciales de Discogs
(se crean en <https://www.discogs.com/settings/developers>):

```powershell
Copy-Item .dev.vars.example .dev.vars
```

```
DISCOGS_KEY=tu_consumer_key
DISCOGS_SECRET=tu_consumer_secret
```

> **El repositorio es público.** `.dev.vars` está en `.gitignore` y nunca debe subirse.
> No escribas claves reales en `wrangler.jsonc`, en el código ni en este README.

Sin `.dev.vars` el servidor arranca igual (con un aviso), pero las rutas de Discogs
responden `502 upstream_error`.

### 2. Arrancar

```bash
npm run dev
```

```bash
curl http://localhost:8787/health
# {"ok":true}

curl -i "http://localhost:8787/v1/discogs/artists?q=bowie"
# 401 {"error":{"code":"unauthorized", ...}}   (falta el token)
```

KV y la caché se simulan en disco dentro de `.wrangler/` (ignorado por git).

### 3. Probar con el emulador de Firebase Auth

Las rutas protegidas piden un ID token de Firebase. Para trabajar contra el
**emulador de Auth** (cuyos tokens no van firmados) arranca así:

```bash
npm run dev:emulator
```

Esto ejecuta `wrangler dev --var AUTH_EMULATOR:true`. En ese modo el Worker no
comprueba la firma, pero sigue validando `aud`, `iss`, `sub` y la caducidad.

El emulador de Auth emite los tokens a nombre del proyecto con el que se arranca,
así que hay que lanzarlo con el mismo id que usan la app y este Worker:
`firebase emulators:start --only auth,firestore --project waxhub95`. Con otro id
(por ejemplo `demo-…`) el Worker responde 401 y el propio SDK de Firebase rechaza
el token en operaciones como cambiar el nombre.

> **Nunca actives `AUTH_EMULATOR` en producción**: cualquiera podría fabricarse un token.
> Por eso no está en `wrangler.jsonc`, y además el código solo lo respeta cuando la
> petición llega a un host local (`localhost`, `127.0.0.1`, `10.x`, `192.168.x`…);
> en un Worker desplegado se ignora aunque la variable esté puesta.
>
> Ojo: ponerlo en `.dev.vars` **no funciona**. Como `wrangler.jsonc` declara los
> secretos obligatorios, wrangler solo carga de `.dev.vars` esas dos claves.

Desde el emulador de Android, el PC es `http://10.0.2.2:8787`.

---

## Tests

```bash
npm test          # 195 tests, sin red: todo fetch saliente está simulado
npm run typecheck # comprobación de tipos de src/ y test/
```

Cubren: autenticación (cabecera ausente o mal formada, `aud`/`iss` incorrectos, token
caducado, firma ajena, token válido), modo emulador encendido y apagado, mapeo y
duplicados de cada ruta de Discogs, mapeo de tiendas y límites del radio, lista de
hosts del proxy de imágenes, validación de subidas (tipo, tamaño, firma del archivo,
correo sin verificar), ida y vuelta de media, propiedad al borrar y CORS.

Los tests no necesitan `.dev.vars` ni usan tus claves reales.

---

## Configuración

Variables en `wrangler.jsonc` (públicas, no sensibles):

| Variable | Valor | Para qué |
| --- | --- | --- |
| `FIREBASE_PROJECT_ID` | `waxhub95` | Proyecto que emite los ID tokens (`aud` e `iss`). |
| `ALLOWED_ORIGINS` | `https://waxhub95.web.app,https://waxhub95.firebaseapp.com` | Orígenes web permitidos, separados por comas. `http://localhost:<puerto>` se acepta siempre. |
| `USER_AGENT` | `WaxHub/2.0` | Se envía a Discogs, Overpass y al descargar portadas. |

Secretos (nunca en git): `DISCOGS_KEY`, `DISCOGS_SECRET`.

Binding de KV: `MEDIA`.

Variable opcional, solo local: `AUTH_EMULATOR` (ver arriba).

---

## API

Las rutas marcadas con 🔒 exigen `Authorization: Bearer <ID token de Firebase>`.
El token se verifica con las claves públicas de Google (RS256, `iss`, `aud`, `sub`, caducidad).

| Método y ruta | Acceso | Respuesta |
| --- | --- | --- |
| `GET /health` | público | `{ "ok": true }` |
| `GET /v1/discogs/artists?q=` | 🔒 | `{ "results": [{ "id", "name" }] }` — máx. 20, `q` ≥ 2 caracteres |
| `GET /v1/discogs/releases?artistId=&q=` | 🔒 | `{ "results": [{ "id", "title", "year", "thumb", "format", "label", "country" }] }` — máx. 25, solo vinilo |
| `GET /v1/discogs/releases/:id` | 🔒 | Detalle: `id`, `title`, `artists`, `year`, `genres`, `styles`, `labels`, `country`, `formats`, `coverUrl`, `tracklist`, `discogsUrl` |
| `GET /v1/shops?lat=&lng=&radius=` | 🔒 | `{ "results": [{ "id", "name", "lat", "lng", "address", "phone", "website", "openingHours", "vinyl" }], "attribution" }` |
| `GET /v1/img?u=<url https codificada>` | público | Bytes de la imagen (solo hosts de imágenes de Discogs) |
| `PUT /v1/media/avatar` | 🔒 + correo verificado | `{ "url" }` |
| `POST /v1/media/covers` | 🔒 + correo verificado | `{ "url" }` |
| `DELETE /v1/media/covers/<uid>/<file>` | 🔒 solo el dueño | `204` |
| `DELETE /v1/media` | 🔒 | `204` — borra todas las imágenes del usuario |
| `GET /v1/media/avatars/<uid>/<file>` · `GET /v1/media/covers/<uid>/<file>` | público | Bytes de la imagen |

### Errores

Toda respuesta que no sea 2xx tiene esta forma:

```json
{ "error": { "code": "unauthorized", "message": "Falta la cabecera Authorization…" } }
```

| `code` | Estado | Cuándo |
| --- | --- | --- |
| `unauthorized` | 401 | Falta el token, está mal formado, caducado o no es de este proyecto |
| `forbidden` | 403 | Correo sin verificar al subir, borrar algo ajeno, origen web no permitido |
| `bad_request` | 400 | Parámetros no válidos; en `/v1/img`, cualquier URL o respuesta no permitida |
| `not_found` | 404 | Ruta o imagen inexistente; release que no existe en Discogs |
| `rate_limited` | 429 | Límite por usuario (≈60/min) o límite de Discogs; lleva `Retry-After` |
| `payload_too_large` | 413 | Imagen de más de 400 KB |
| `unsupported_media_type` | 415 | Tipo no admitido o contenido que no coincide con el `Content-Type` |
| `upstream_error` | 502 | Discogs, Overpass, Google (claves) o KV no responden. Un fallo interno inesperado usa este mismo código con estado 500 |

Los mensajes son textos fijos del BFF: nunca incluyen respuestas de terceros ni secretos.

### Detalles de comportamiento

**Discogs**
- `title` de la búsqueda de discos va sin el prefijo `"Artista - "`.
- Duplicados: se comparan los títulos en minúsculas y sin el paréntesis final
  (`"Animals (Remastered)"` = `"Animals"`); se conserva el primero. Se piden 100
  resultados a Discogs para que tras quitar reediciones queden hasta 25 distintos.
- En `releases`, `q` es opcional (sin él se listan los vinilos del artista).
- En el detalle se quita el sufijo de desambiguación de Discogs en artistas y sellos
  (`"Nirvana (2)"` → `"Nirvana"`), los encabezados del tracklist se omiten y las URLs
  de imagen se fuerzan a `https`.
- Caché: 1 h las búsquedas, 7 días el detalle.

**Tiendas**
- Consulta nodos, vías y relaciones `shop=music` en Overpass, con dos servidores de
  reserva (`OVERPASS_ENDPOINTS` en `src/routes/shops.ts`).
- `radius` en metros, se ajusta a 500–50 000 (5 000 si no se envía).
- Para compartir caché entre usuarios cercanos, el centro se redondea a 2 decimales
  y el radio se agrupa por tramos (0,5 / 1 / 2 / 5 / 10 / 20 / 50 km). La respuesta
  se filtra después al radio pedido y se ordena de más cerca a más lejos.
- Caché de 24 h. Si Overpass está caído y hay datos de hasta 7 días, se sirven esos
  (cabecera `X-Cache: STALE`) en vez de un error.
- `vinyl` es `true` si la etiqueta `music` contiene `vinyl` o `vinyl` es `yes`/`only`.
  **En la práctica casi ninguna tienda lleva esas etiquetas** (0 de 29 en el centro de
  Madrid al probarlo), así que sirve como distintivo, no como filtro.
- Nombre por defecto: `"Tienda de música"`.

**Proxy de imágenes**
- Solo `https`, solo `i.discogs.com`, `img.discogs.com` y `st.discogs.com`, solo
  respuestas `image/*` y hasta 5 MB. Cualquier otra cosa → `400`.
- Las redirecciones se siguen a mano y cada salto se valida contra la misma lista,
  así que no puede usarse como proxy abierto.

**Media**
- Cuerpo en crudo, `Content-Type` `image/jpeg`, `image/png` o `image/webp`, máx. 400 KB
  (409 600 bytes). Se comprueba la firma del archivo (magic bytes).
- Subir un avatar borra los anteriores del usuario. Cada subida tiene un nombre nuevo,
  por eso las lecturas se sirven como inmutables durante un año.
- Las subidas responden `200`.

**CORS**
- Rutas JSON: solo `ALLOWED_ORIGINS` y `http://localhost:<puerto>`. Un navegador desde
  otro origen recibe `403`. Las apps nativas no envían `Origin` y no se ven afectadas.
- Imágenes públicas (`/v1/img` y lecturas de media): `Access-Control-Allow-Origin: *`.

**Límite de peticiones**: ≈60 por minuto y usuario, en memoria (orientativo: cada
instancia del Worker lleva su propia cuenta).

---

## Despliegue (cuando haya cuenta de Cloudflare)

Todo cabe en el plan gratuito. Desde `bff/`:

1. **Iniciar sesión**

   ```bash
   npx wrangler login
   ```

2. **Crear el namespace de KV**

   ```bash
   npx wrangler kv namespace create MEDIA
   ```

   El comando imprime un `id`. Añádelo en `wrangler.jsonc`:

   ```jsonc
   "kv_namespaces": [{ "binding": "MEDIA", "id": "<id que imprime el comando>" }]
   ```

   El `id` no es un secreto y puede subirse a git. (Según la documentación de
   wrangler, si lo dejas sin `id`, `wrangler deploy` crea el namespace y escribe el
   `id` en el archivo por ti.)

3. **Guardar los secretos de Discogs** (te los pide por teclado; no quedan en ningún archivo)

   ```bash
   npx wrangler secret put DISCOGS_KEY
   ```

   ```bash
   npx wrangler secret put DISCOGS_SECRET
   ```

   Si wrangler avisa de que el Worker todavía no existe y ofrece crearlo, acepta.

4. **Desplegar**

   ```bash
   npx wrangler deploy
   ```

   `wrangler.jsonc` declara los dos secretos como obligatorios: si falta alguno, el
   despliegue falla con un mensaje claro en vez de publicar un Worker a medias.

5. **Comprobar**

   ```bash
   curl https://waxhub-bff.<tu-subdominio>.workers.dev/health
   ```

   Pon esa URL como base del BFF en la app de Flutter. Si la web se sirve desde otro
   dominio, añádelo a `ALLOWED_ORIGINS` y vuelve a desplegar.

### Límites del plan gratuito que conviene conocer

- **Workers**: 100 000 peticiones/día y 10 ms de CPU por petición. Cada portada que
  pasa por `/v1/img` cuenta como una petición (la caché del navegador ayuda).
- **KV**: 1 000 escrituras, 1 000 borrados y 1 000 listados al día, 100 000 lecturas
  al día y 1 GB en total. Cada subida gasta una escritura; cambiar el avatar gasta
  además un listado y un borrado. No hay cuota por usuario: si alguien abusara de
  las subidas podría agotar la cuota diaria de todos.
- **KV es de consistencia eventual**: una imagen recién subida o borrada puede tardar
  hasta un minuto en verse igual en todas las regiones.
- **`DELETE /v1/media`** borra hasta unas 900 imágenes por llamada (límite de
  operaciones por petición); de sobra para un uso normal.
- **Overpass** es un servicio comunitario gratuito y a veces está saturado. Por eso
  hay servidores de reserva, caché de 24 h y respuesta con datos antiguos.
- **Cache API**: la documentación solo garantiza la caché de borde en dominios
  propios. Si en `*.workers.dev` no actuara, todo sigue funcionando, solo que con
  más llamadas a Discogs y Overpass. Tras desplegar se puede comprobar con la
  cabecera `X-Cache` (`MISS` la primera vez, `HIT` la segunda).

---

## Estructura

```
bff/
├─ wrangler.jsonc        Configuración del Worker (sin secretos)
├─ .dev.vars.example     Plantilla de secretos locales
├─ vitest.config.ts      Tests dentro del runtime de Workers
├─ src/
│  ├─ index.ts           Montaje de rutas y gestión de errores
│  ├─ env.ts             Tipos de bindings y contexto
│  ├─ lib/
│  │  ├─ auth.ts         Verificación del ID token y modo emulador
│  │  ├─ cors.ts         CORS por origen
│  │  ├─ cache.ts        Caché de borde (Cache API)
│  │  ├─ errors.ts       Forma de error del contrato
│  │  ├─ rateLimit.ts    Límite por usuario
│  │  └─ http.ts         Utilidades (lectura con tope, etc.)
│  └─ routes/
│     ├─ discogs.ts      Artistas, discos y detalle
│     ├─ shops.ts        Tiendas (Overpass)
│     ├─ img.ts          Proxy de portadas
│     └─ media.ts        Avatares y portadas en KV
└─ test/                 Un archivo de tests por área + helpers.ts
```
