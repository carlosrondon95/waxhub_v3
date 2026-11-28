# WaxHub BFF

Backend ligero de WaxHub sobre **Netlify Functions**. Vive en el mismo sitio de
Netlify que la web de Flutter (mismo origen) y hace cuatro cosas:

1. **Discogs**: busca artistas y discos sin exponer las credenciales de la API en la app.
2. **Tiendas de discos**: las localiza con OpenStreetMap (API Overpass), sin Google Maps.
3. **Proxy de portadas**: sirve las imágenes de Discogs con CORS para Flutter web.
4. **Imágenes de usuario**: guarda avatares y portadas manuales en Netlify Blobs.

Stack: TypeScript, [Hono](https://hono.dev), `jose` (JWT), `@netlify/blobs`,
`@netlify/cache` y vitest.

## Cómo está montado

```
petición ──► Netlify ──► netlify/functions/api.mts ──► app de Hono (src/)
                          (lo específico de Netlify)    (no sabe nada de Netlify)
```

- **`netlify/functions/api.mts`** es la única función. Atiende `/v1/*` y `/health`
  (`export const config = { path: ["/v1/*", "/health"] }`) y le pasa la petición a la app.
- **`src/`** es la app, independiente de la plataforma. Lo que depende de Netlify está
  detrás de tres interfaces pequeñas (`src/platform.ts`): almacén de imágenes
  (`BlobStore`), caché de respuestas (`ResponseCache`) y purga del CDN (`CdnPurger`).
  En producción se le pasan los adaptadores de `src/platform/netlify.ts`; en los tests,
  dobles en memoria (`test/fakes.ts`).
- **La autenticación** está aislada en `src/lib/auth.ts`. Las rutas solo conocen
  `{ uid, emailVerified }`, así que cambiar de proveedor de identidad no las toca.

---

## Puesta en marcha en local

Requisitos: Node.js 22.12 o superior.

```bash
cd bff
npm install
```

### 1. Variables de entorno

Crea un archivo `.env` en la **raíz del repositorio** (junto a `netlify.toml`) con el
contenido de [`.env.example`](.env.example) y tus credenciales de Discogs
(<https://www.discogs.com/settings/developers>):

```
DISCOGS_KEY=tu_consumer_key
DISCOGS_SECRET=tu_consumer_secret
```

> **El repositorio es público.** `.env` está en `.gitignore` y nunca debe subirse.
> No escribas claves reales en `netlify.toml`, en el código ni en este README.

Sin esas dos variables todo arranca igual, pero las rutas de Discogs responden
`502 upstream_error`.

### 2. Arrancar

Desde la raíz del repositorio:

```bash
npx netlify dev
```

La web y el BFF quedan en `http://localhost:8888`:

```bash
curl http://localhost:8888/health
# {"ok":true}

curl -i "http://localhost:8888/v1/discogs/artists?q=bowie"
# 401 {"error":{"code":"unauthorized", ...}}   (falta el token)
```

Desde el emulador de Android, el PC es `http://10.0.2.2:8888`.

### 3. Probar con el emulador de Firebase Auth

Las rutas protegidas piden un ID token de Firebase. Para trabajar contra el
**emulador de Auth** (cuyos tokens no van firmados), añade al `.env` de la raíz:

```
AUTH_EMULATOR=true
```

En ese modo no se comprueba la firma, pero se siguen validando `aud`, `iss`, `sub` y
la caducidad.

> **Nunca definas `AUTH_EMULATOR` en el sitio de Netlify**: cualquiera podría
> fabricarse un token. Como defensa extra, el código solo lo respeta cuando la
> petición llega a un host local (`localhost`, `127.0.0.1`, `10.x`, `192.168.x`…);
> en el sitio desplegado se ignora aunque la variable esté puesta.

### Diferencias de `netlify dev` respecto a producción

- **Imágenes**: Netlify Blobs funciona en un almacén local aislado (dentro de
  `.netlify/`); no ve ni toca los datos de producción.
- **Caché de respuestas**: en local la Cache API no guarda nada, así que cada
  petición vuelve a Discogs u Overpass (`X-Cache: MISS` siempre).
- **CDN**: no hay; las cabeceras de caché se envían pero nadie las aplica, y no se
  hacen purgas.
- **Velocidad**: cada invocación tarda ~0,5 s. Además, el proxy local reintenta
  cuatro variantes de la URL (`.html`, `/index.html`…) cuando la función responde
  403 o 404 en una ruta sin extensión; la función lo compensa para devolver la
  respuesta correcta, pero esas respuestas tardan ~2,5 s. Solo pasa en local.

---

## Tests

```bash
npm test          # 244 tests en Node, sin red
npm run typecheck # comprobación de tipos de src/, netlify/ y test/
```

Todo `fetch` saliente está simulado y el almacén de imágenes, la caché y la purga
son dobles en memoria. Cubren: autenticación (cabecera ausente o mal formada,
`aud`/`iss` incorrectos, token caducado, firma ajena, token válido), modo emulador
encendido y apagado, mapeo y duplicados de cada ruta de Discogs, tiendas (mapeo,
límites del radio, espejos, datos antiguos), proxy de imágenes (lista de hosts,
redirecciones, tamaños), media (tipo, tamaño, firma del archivo, correo sin
verificar, ida y vuelta, propiedad al borrar, purga del CDN), CORS (lista, mismo
origen, localhost), los adaptadores de Netlify y el punto de entrada.

Los tests no necesitan `.env` ni usan claves reales.

---

## Configuración

Variables de entorno que lee la función:

| Variable | Por defecto | Para qué |
| --- | --- | --- |
| `DISCOGS_KEY` | — (obligatoria) | Secreto: consumer key de Discogs. |
| `DISCOGS_SECRET` | — (obligatoria) | Secreto: consumer secret de Discogs. |
| `FIREBASE_PROJECT_ID` | `waxhub95` | Proyecto que emite los ID tokens (`aud` e `iss`). |
| `USER_AGENT` | `WaxHub/2.0` | Se envía a Discogs, Overpass y al descargar portadas. |
| `ALLOWED_ORIGINS` | vacío | Orígenes web **adicionales**, separados por comas. No hace falta para la web del propio sitio ni para `http://localhost:<puerto>`. |
| `AUTH_EMULATOR` | vacío | Solo en local: `true` acepta tokens del emulador de Auth. |

Además usa dos variables que define el propio `netlify dev` (`NETLIFY_DEV`,
`NETLIFY_LOCAL`) para saber que está en local.

En producción se definen como variables de entorno **del sitio** (panel de Netlify o
`netlify env:set`). Las que se declaran dentro de `netlify.toml` no llegan a las
funciones.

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
| `upstream_error` | 502 | Discogs, Overpass, Google (claves) o el almacén de imágenes no responden. Un fallo interno inesperado usa este mismo código con estado 500 |

Los mensajes son textos fijos del BFF: nunca incluyen respuestas de terceros ni secretos.

Si Netlify cortara la función por tiempo o por tamaño, la respuesta sería la suya y
no tendría esta forma; por eso todas las llamadas externas llevan su propio tope
(ver «Límites»).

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
  **En la práctica casi ninguna tienda lleva esas etiquetas**, así que sirve como
  distintivo, no como filtro.
- Nombre por defecto: `"Tienda de música"`.

**Proxy de imágenes**
- Solo `https`, solo `i.discogs.com`, `img.discogs.com` y `st.discogs.com`, solo
  respuestas `image/*` y hasta 5 MB. Cualquier otra cosa → `400`.
- Las redirecciones se siguen a mano y cada salto se valida contra la misma lista,
  así que no puede usarse como proxy abierto.

**Media**
- Cuerpo en crudo, `Content-Type` `image/jpeg`, `image/png` o `image/webp`, máx. 400 KB
  (409 600 bytes). Se comprueba la firma del archivo (magic bytes).
- Se guardan en el store `media` de Netlify Blobs con las claves
  `avatars/<uid>/<aleatorio>.<ext>` y `covers/<uid>/<uuid>.<ext>`, y el tipo de
  contenido como metadato. El store se lee con consistencia fuerte: una imagen
  recién subida se puede pedir de inmediato.
- Subir un avatar borra los anteriores del usuario. Cada subida tiene un nombre nuevo,
  por eso el navegador puede guardarlas como inmutables durante un año.
- Las subidas responden `200`.

**CORS**
- Rutas JSON: se aceptan la propia web (mismo origen), `http://localhost:<puerto>`
  y los orígenes de `ALLOWED_ORIGINS`. Un navegador desde otro origen recibe `403`.
  Las apps nativas no envían `Origin` y no se ven afectadas.
- Imágenes públicas (`/v1/img` y lecturas de media): `Access-Control-Allow-Origin: *`.

**Límite de peticiones**: ≈60 por minuto y usuario, en memoria (orientativo: cada
instancia de la función lleva su propia cuenta).

### Cachés

Hay tres niveles; ninguno cambia lo que ve el cliente:

| Qué | Dónde | Duración |
| --- | --- | --- |
| Respuestas de Discogs y tiendas | Cache API de las funciones (clave sintética, sin datos del usuario; el token se comprueba siempre antes) | 1 h / 7 días / 24 h |
| Portadas (`/v1/img`) | Cache API + CDN de Netlify (`Netlify-CDN-Cache-Control: public, max-age=86400, durable`, `Netlify-Vary: query=u`) | 1 día |
| Imágenes de usuario (lecturas) | CDN de Netlify (`Netlify-CDN-Cache-Control: public, max-age=86400, durable`) + navegador (1 año, inmutable) | 1 día en el CDN |

- Con las portadas y las imágenes de usuario en el CDN, las vistas repetidas no
  ejecutan la función.
- Las imágenes de usuario van etiquetadas (`Netlify-Cache-Tag`) por usuario y por
  archivo. Al borrar una imagen o la cuenta se **purgan** esas etiquetas en el CDN
  para que deje de servirse al momento. Si la purga fallara, el borrado se completa
  igual y la copia del CDN caduca sola en 24 h (por eso el CDN guarda un día y no un año).
- Las respuestas JSON llevan `Cache-Control: private`: el CDN nunca las guarda.

Se eligió la **Cache API** (y no un store de Blobs con caducidad) porque caduca las
entradas sola según su `max-age` y no acumula datos que haya que limpiar. A cambio,
se vacía en cada despliegue y no guarda nada en local.

---

## Despliegue

El sitio se configura en el `netlify.toml` de la raíz, que apunta las funciones a
esta carpeta:

```toml
[functions]
  directory = "bff/netlify/functions"
  node_bundler = "esbuild"
```

Lo que hay que saber del lado del BFF:

1. **Las dependencias se instalan en `bff/`.** Al desplegar, Netlify empaqueta la
   función con lo que haya en `bff/node_modules`, así que antes hay que ejecutar:

   ```bash
   npm ci --prefix bff
   ```

2. **Los secretos son variables de entorno del sitio**: `DISCOGS_KEY` y
   `DISCOGS_SECRET`. El resto son opcionales (ver «Configuración»).

3. **No hay nada más que crear.** El store `media` de Blobs aparece con la primera
   subida y se conserva entre despliegues. La caché de respuestas y la purga del
   CDN no necesitan configuración ni tokens.

4. **Comprobar tras desplegar**

   ```bash
   curl https://<tu-sitio>/health
   ```

   - Una búsqueda repetida debe devolver `X-Cache: HIT` la segunda vez.
   - Una portada repetida debe llegar desde el CDN (cabecera `Cache-Status` de
     Netlify con `hit`) sin aparecer en el registro de la función.
   - Subir una imagen, verla, borrarla y volver a pedirla debe dar `404`.

### Límites que conviene conocer

- **Tiempo de ejecución.** La documentación de Netlify indica 60 s para funciones
  síncronas; el paquete `@netlify/functions` trae 30 s como valor por defecto. El
  BFF se diseña para el más estricto (`src/lib/timeouts.ts`):

  | Llamada | Tope |
  | --- | --- |
  | Claves públicas de Firebase (solo si no están en memoria) | 5 s |
  | Discogs | 8 s |
  | Overpass | 9 s por servidor, 18 s en total entre el principal y los espejos |
  | Portadas | 8 s por salto, 15 s en total |

  Peor caso: unos 23 s (token + Overpass agotado).
- **Tamaño.** Las peticiones admiten hasta 6 MB (unos 4,5 MB si son binarias); las
  subidas del BFF son de 400 KB como mucho. La función se construye en modo
  *streaming*, cuyo límite de respuesta es de 20 MB; las portadas tienen tope de 5 MB.
- **Cache API.** Se vacía en cada despliegue (también los datos antiguos de tiendas),
  no se replica entre regiones y admite 100 lecturas y 20 escrituras por invocación
  (el BFF hace una de cada como mucho).
- **CDN.** Cada despliegue invalida lo cacheado. Una misma etiqueta solo se puede
  purgar dos veces cada 5 s.
- **Blobs.** No tiene caducidad automática ni cuota por usuario: quien abuse de las
  subidas ocupa espacio hasta que se borre. La lectura con consistencia fuerte es
  algo más lenta, pero las imágenes se sirven casi siempre desde el CDN.
- **`DELETE /v1/media`** borra las imágenes de 20 en 20; con miles de imágenes de un
  mismo usuario podría acercarse al límite de tiempo.
- **Límite de peticiones** en memoria: es orientativo, cada instancia cuenta por separado.
- **Overpass** es un servicio comunitario gratuito y a veces está saturado. Por eso
  hay servidores de reserva, caché de 24 h y respuesta con datos antiguos.

---

## Estructura

```
bff/
├─ netlify/functions/
│  └─ api.mts            Función de Netlify: conecta Blobs, caché y purga con la app
├─ .env.example          Plantilla de variables de entorno (sin secretos)
├─ src/
│  ├─ app.ts             App de Hono: rutas y gestión de errores
│  ├─ config.ts          Lectura de variables de entorno y valores por defecto
│  ├─ env.ts             Tipos del contexto de cada petición
│  ├─ platform.ts        Interfaces de plataforma (BlobStore, ResponseCache, CdnPurger)
│  ├─ platform/
│  │  └─ netlify.ts      Adaptadores de Netlify para esas interfaces
│  ├─ lib/
│  │  ├─ auth.ts         Verificación del ID token y modo emulador (todo lo de Firebase)
│  │  ├─ cors.ts         CORS por origen
│  │  ├─ cache.ts        Caché de respuestas
│  │  ├─ errors.ts       Forma de error del contrato
│  │  ├─ rateLimit.ts    Límite por usuario
│  │  ├─ timeouts.ts     Topes de tiempo de las llamadas externas
│  │  └─ http.ts         Utilidades (lectura con tope, etc.)
│  └─ routes/
│     ├─ discogs.ts      Artistas, discos y detalle
│     ├─ shops.ts        Tiendas (Overpass)
│     ├─ img.ts          Proxy de portadas
│     └─ media.ts        Avatares y portadas
└─ test/                 Tests por área, helpers.ts y fakes.ts (dobles en memoria)
```
