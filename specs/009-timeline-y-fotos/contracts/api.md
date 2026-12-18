# Contrato de la API: Timeline, me gusta, comentarios y fotos (spec 009)

Fuente del OpenAPI: los esquemas Zod de `apps/api/src/` (`pnpm contrato` →
`packages/contrato/openapi.json` → `dart run swagger_parser`). Todo bajo `/api/v1`, con Bearer.
Decisiones en [research.md](../research.md).

## 0. Reglas comunes

- **Autorización**: `requireAuth` + `requireLiveSession` (008, R11) en todas las rutas de §2 a §4.
- **`403 social_disabled`** si quien llama tiene lo social apagado: en todas las rutas de §3 y §4. Las de §2
  (mi propio completado) no lo exigen.
- **404 uniforme**: cuerpo exacto `{"error":{"code":"not_found","message":"No encontrado."}}`, siempre por
  `socialNotFound(c)` con su suelo de tiempo: publicación que no existe, retirada, de un completado
  desmarcado, de una tarea borrada, de un grupo no visible, de alguien que no es mi amigo, con lo social
  apagado, con un bloqueo en cualquier sentido, oculta por mí; completado que no existe, está desmarcado o es
  de otra cuenta; id mal formado. Nunca otro texto ni otro código.
- **Respuesta estricta**: toda respuesta 200/201 de §3 y §4 se valida con su esquema `.strict()`
  (`respondStrict`); un campo de más es un 500.
- **Ids**: `postId` es el id aleatorio de la publicación (no el del completado). `completionId` es el id del
  completado (el de la sincronización). `commentId`, UUID aleatorio del servidor; la idempotencia del alta
  va por `clientId` (UUIDv7 del cliente), que nunca sale en una respuesta (T026).
- **429 rate_limited** con `Retry-After` según research R10, antes de consultar nada.
- Tags OpenAPI: `Publicaciones` (§3, §4) y `Completados` (§2).

## 1. Sincronización y perfil

### `TaskCompletionInput` (push)

```json
{ "taskId": "…", "occurrenceDate": "2026-12-17", "completedAt": "2026-12-17T18:05:00.000Z",
  "comment": "¡Por fin!", "publish": true }
```

- `comment` (opcional): texto de 1 a 200 caracteres tras recortar; vacío, solo espacios o sin ningún
  carácter visible (p. ej. solo U+200B) = `null`; sin caracteres de control salvo `\n` y sin controles
  bidireccionales U+202A–U+202E y U+2066–U+2069. Más largo o con esos caracteres → el cambio es `rejected`
  con `validation_error` (la app los quita antes de enviar). Misma regla en `PUT …/comment` (422). Casos en
  `packages/contrato/casos/textos.json` (T028).
- `publish` (opcional, por defecto `false`).
- **Los dos solo se aplican en el alta o al revivir.** Sobre un completado vivo, el cambio es `unchanged` y
  se ignoran. `publish: true` solo publica si la tarea tiene un grupo vivo y visible para los amigos en ese
  momento (`privacidad.json` → `publicar`); si no, se guarda sin publicar.
- El cliente **nunca** fija `publishedAt`, `postId`, `photoKey` ni `hasPhoto`: si llegan, se ignoran.

### `TaskCompletionRow` (pull y resultados)

Gana:

| Campo | Tipo |
| :--- | :--- |
| `comment` | `string \| null` |
| `publishedAt` | `string (date-time) \| null` |
| `postId` | `string (uuid) \| null` |
| `hasPhoto` | `boolean` |

### `User` (`GET /me` y respuestas de sesión)

Gana `photosEnabled: boolean` (el servidor tiene almacenamiento de fotos configurado). Solo lectura: `PATCH
/me` lo ignora.

## 2. Mi completado: publicar, comentario y foto (R2, R3)

Todas: completado mío y vivo o 404 uniforme. Toman el cerrojo de sincronización del usuario, escriben con el
disparador de sincronización (nueva `version` y `server_seq`), avisan a mis otros dispositivos
(`syncNotifier`) y devuelven `200 { "taskCompletion": TaskCompletionRow }` (salvo la URL de la foto).
Límite `completionSocial` (30/min) salvo la subida (`photoUpload`).

### `PUT /me/completions/{completionId}/publication`

Publica. Sin cuerpo. Ya publicado → 200 sin cambios (mismo `postId`). `409 group_not_visible` si la tarea
no tiene un grupo vivo y visible para los amigos.

### `DELETE /me/completions/{completionId}/publication`

Retira: `publishedAt` y `postId` a `null`, borra sus me gusta, comentarios y ocultaciones (disparador) y
**quita la foto** (se borra del almacenamiento en la pasada inmediata, research R5). No publicado → 200 sin
cambios.

### `PUT /me/completions/{completionId}/comment`

`{ "comment": "texto" | null }`. Mismas reglas que en el push. Si está publicado, el cambio se ve en la
siguiente consulta del timeline.

### `PUT /me/completions/{completionId}/photo`

- Cuerpo: los bytes del WebP, `Content-Type: image/webp`, hasta **300 000 bytes**.
- `200 { taskCompletion }` con `hasPhoto: true`. Si ya tenía foto, la anterior queda sin referencia y se
  borra en la pasada inmediata.
- `413 payload_too_large` ("La foto es demasiado grande.").
- `422 invalid_photo` ("La foto no es una imagen WebP válida.").
- `429 photo_quota` ("Has llegado al máximo de 20 fotos en 24 horas.") con `Retry-After`.
- `503 photos_unavailable` ("Las fotos no están disponibles ahora.") con las fotos desactivadas o el
  almacenamiento sin responder.

### `DELETE /me/completions/{completionId}/photo`

Quita la foto. Sin foto → 200 sin cambios.

### `GET /me/completions/{completionId}/photo`

`200 { "url": "https://…", "expiresAt": "ISO" }` (300 s). Sin foto o fotos desactivadas → 404 uniforme.

## 3. Timeline (US2)

### `GET /timeline?cursor=<opaco>&limit=20`

`limit` 1..50 (20 por defecto). `cursor` ausente = desde la más reciente; mal formado → `422
validation_error`.

```json
{
  "items": [
    {
      "postId": "3f0…",
      "author": { "userId": "…", "username": "ana", "displayName": "Ana" },
      "taskTitle": "Correr 5 km",
      "groupName": "Deporte",
      "colorHex": "#22C55E",
      "completedAt": "2026-12-17T07:42:10.123Z",
      "completedOn": "2026-12-17",
      "publishedAt": "2026-12-17T07:42:12.000Z",
      "comment": "Con lluvia",
      "photo": { "url": "https://<cuenta>.r2.cloudflarestorage.com/taskillo-assets/p/…webp?X-Amz-…", "expiresAt": "2026-12-17T08:47:12Z" },
      "likeCount": 3,
      "likedByMe": false,
      "commentCount": 1,
      "isMine": false
    }
  ],
  "nextCursor": "eyJ…" 
}
```

- Solo publicaciones de amigos `accepted` con lo social encendido, sin bloqueos en ningún sentido,
  publicadas, de completados vivos, de tareas vivas con grupo vivo y visible, no ocultas por mí. Las mías no
  salen (`isMine` es siempre `false` aquí).
- Orden `publishedAt DESC, postId DESC`; `nextCursor` es `null` en la última página.
- `photo` es `null` sin foto o con las fotos desactivadas.
- `likeCount` y `commentCount` con la regla de visibilidad de research R8.
- Límite `timelineRead`.

### `GET /posts/{postId}`

`200 { "post": TimelinePost }` (la URL de la foto, recién firmada). Mi propia publicación también (con
`isMine: true`), aunque su grupo ya no sea visible; si su tarea ya no tiene un grupo **vivo** (sin grupo o
grupo borrado), `groupName` y `colorHex` son `null` (T029). Sirve para el detalle y para renovar una URL caducada.

## 4. Me gusta, comentarios y ocultar (US3, US4)

Todas exigen el acceso de `GET /posts/{postId}`; si no, 404 uniforme.

### `PUT /posts/{postId}/like` · `DELETE /posts/{postId}/like`

`200 { "liked": true|false, "likeCount": 3 }`. Idempotentes. Límite `postLike`.

### `GET /posts/{postId}/comments?cursor=&limit=50`

```json
{
  "items": [
    { "commentId": "…", "author": { "username": "beto", "displayName": "Beto", "isMe": false },
      "body": "¡Bien!\nMañana voy", "createdAt": "ISO", "canDelete": false }
  ],
  "nextCursor": null
}
```

Orden cronológico (`createdAt, commentId`). `canDelete`: soy el autor del comentario o de la publicación.
Límite `timelineRead`.

### `POST /posts/{postId}/comments`

`{ "clientId": "<uuid>", "body": "texto" }` (cambiado el 2026-12-18, T026: antes `commentId`). `clientId` es
una clave de idempotencia del cliente (UUIDv7, una por borrador); el `commentId` de la respuesta lo genera el
servidor y es distinto. Texto plano de 1 a 500 caracteres tras recortar, sin caracteres de control salvo
`\n`, con al menos un carácter visible y sin controles bidireccionales de incrustación, anulación o
aislamiento (U+202A–U+202E, U+2066–U+2069) (T028; casos en `packages/contrato/casos/textos.json`).

- `201 { "comment": PostComment }`; el mismo `clientId` otra vez (mismo autor y publicación) → `200` con el
  mismo comentario, sin duplicar (aunque el texto reenviado sea otro).
- `422 validation_error` ("El comentario debe tener entre 1 y 500 caracteres."). **No hay 409**: un
  `clientId` usado en otra publicación o por otra persona no choca (un 409 delataría comentarios y
  publicaciones a las que quien llama no tiene acceso).
- Una publicación retirada en el mismo instante → 404 uniforme, nunca 500 (T027; también en me gusta y
  ocultar).
- Límite `postComment` (10/min) y `postCommentDay` (200/día): `429` ("Has escrito muchos comentarios
  seguidos. Espera un momento.").

### `DELETE /posts/{postId}/comments/{commentId}`

`204` siempre que pueda ver la publicación (borra si soy el autor del comentario o de la publicación; si no,
no hace nada). Límite `socialWrite`.

### `POST /posts/{postId}/hide`

`204` (idempotente). Deja de verla en el timeline y en `GET /posts/{postId}` (404 uniforme), solo yo. No
se puede ocultar una publicación propia (404 uniforme). Límite `socialWrite`.

Bloquear al autor: `POST /blocks { "userId": author.userId }` de la 008.

## 5. Pantallas de la app

| Ruta / lugar | Llama a |
| :--- | :--- |
| Ficha de la tarea (sin completar) | push (`comment`, `publish`) y, al haber red, `PUT …/photo` |
| Ficha (completada) y hoja del completado | `PUT`/`DELETE …/publication`, `PUT …/comment`, `PUT`/`DELETE`/`GET …/photo` |
| `/perfil/historial` | base local; la hoja del completado |
| `/social` (segmento Timeline) | `GET /timeline`, `PUT`/`DELETE …/like`, `POST …/hide`, `POST /blocks` |
| `/social/publicaciones/:postId` | `GET /posts/{id}`, comentarios (`GET`, `POST`, `DELETE`), me gusta |

## 6. Textos de la app

| Código o caso | Texto |
| :--- | :--- |
| `not_found` (publicación) | "Esta publicación ya no está disponible." |
| `group_not_visible` | "El grupo de esta tarea no es visible para tus amigos." |
| `invalid_photo` | "La foto no es una imagen válida." |
| `payload_too_large` (foto) | "La foto es demasiado grande." |
| `photo_quota` | "Has llegado al máximo de 20 fotos en 24 horas. Se subirá más tarde." |
| `photos_unavailable` | "Las fotos no están disponibles ahora. Se subirá más tarde." |
| `validation_error` (comentario) | "El comentario debe tener entre 1 y 500 caracteres." |
| `rate_limited` (comentarios) | "Has escrito muchos comentarios seguidos. Espera un momento." |
| `social_disabled` | "Activa lo social en Privacidad para usar esta función." (008) |
| red | "Necesitas conexión para esto." |
| sin conexión (timeline) | "Sin conexión. El timeline no se guarda en el dispositivo." |
| foto descartada a los 7 días | "No se pudo subir la foto de «<tarea>». La publicación sigue, sin foto." |
| no se publicó al sincronizar | "«<tarea>» no se publicó: su grupo ya no es visible para tus amigos." |
| formato no admitido | "No se puede usar esta imagen. Prueba con otra." |
| confirmar retirar | "Se retirará del timeline y se borrarán sus me gusta, comentarios y la foto." |
| confirmar desmarcar publicado | "Desmarcarla retira la publicación y borra sus me gusta, comentarios, el comentario y la foto." |
| partir con publicaciones (diálogo "Esta y las siguientes", T033) | "Lo que hayas publicado de los días que cambian se retirará del timeline, con sus me gusta, comentarios y foto. Tu comentario se conserva y podrás volver a publicarlo desde el historial." |
| vacío del timeline | "Aquí verás lo que completan tus amigos cuando lo publiquen. Para publicar, marca «Publicar en el timeline» al completar una tarea de un grupo visible." + "Añadir amigos" |
