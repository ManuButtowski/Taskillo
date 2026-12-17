# Research: Timeline, me gusta, comentarios y fotos (spec 009)

Planificado con Opus (privacidad, esquema de datos, sincronización y almacenamiento externo). Cada
decisión lleva su porqué y las alternativas descartadas. Lo marcado **(supuesto)** es un valor por
defecto que Manuel puede cambiar (lista de dudas en `.claude/informes/009-timeline-y-fotos/decisiones.md`);
si lo cambia, el Director ajusta la tarea afectada antes de empezarla.

## R0. Supuestos de la spec que no se cumplen en el código

- **`comment`, `photo_key` y `published_at` no existen.** §5.2 los dibuja en `task_completions` y la spec
  los da por parte del completado, pero la 003 los dejó fuera por el principio VI
  (`apps/api/src/db/schema.ts`, comentario "Sin las columnas de FR-014 de la Fase 4") y
  `apps/api/test/db/sync-schema.test.ts` **exige que falten**. Tampoco existen `post_likes` ni
  `post_comments`, ni nada en la base local (drift v6). La migración `0008_timeline` los crea (R1) y el
  test de esquema se actualiza en la misma tarea.
- **No hay "historial de completados" en la app.** La spec lo nombra (US1, FR-003, FR-004) como si
  existiera. Se crea: una pantalla `/perfil/historial` y la sección del completado en la ficha (R9).
- **No hay función de borrar la cuenta** (lo dejó anotado la 008, R0). El caso límite "borrar la cuenta"
  se cubre por construcción: todas las FK nuevas en cascada y la recolección de fotos huérfanas (R5),
  con un test a nivel SQL (`DELETE FROM users`) que deja el almacenamiento vacío (SC-007).
- **"Borrar un completado"** no es una acción distinta de desmarcar: en Taskillo desmarcar es el borrado
  lógico del completado. Borrar la **tarea** no borra sus completados (spec 007: conservan sus copas); la
  009 decide que **borrar la tarea retira sus publicaciones y borra sus fotos** (R1), porque su título ya
  no existe para el dueño y no debe seguir a la vista de otros.
- **§4.3 dice que el cliente sube la foto directamente a R2 con una URL prefirmada.** Se cambia: la foto
  se sube **a través de la API** (R3). La lectura sí es por URL prefirmada de corta duración, como manda
  la constitución ("Reglas de privacidad", punto 5).
- **FR-002 frente a FR-003/FR-008/SC-007.** Un completado puede tener foto sin publicar (solo la ve su
  dueño), pero retirar la publicación "borra la foto del almacenamiento". Se aplica la letra de la spec:
  **retirar borra la foto** también para el dueño, con aviso antes de confirmar **(supuesto, duda 1)**.
- **`post_comments.deleted_at` de §5.2** sobra: los comentarios no se sincronizan, así que borrar es
  `DELETE` (el texto desaparece de verdad).

## R1. Esquema (migración `0008_timeline`)

**Decisión** (detalle en `data-model.md`):

- `task_completions` gana `comment` (1..200 caracteres), `published_at`, `post_id` (UUID aleatorio,
  único) y `photo_key` (FK a `photo_objects`).
- **La publicación tiene un id propio y aleatorio, `post_id`**, distinto del id del completado, y nuevo
  en **cada** publicación (publicar → retirar → publicar da otro id).
- Tablas nuevas: `post_likes`, `post_comments`, `hidden_posts` (las tres con FK a
  `task_completions(post_id)` en cascada) y `photo_objects` (registro de cada objeto subido a R2, R5).
- Restricciones que hacen imposibles los estados inválidos:
  - `(published_at IS NULL) = (post_id IS NULL)`;
  - un completado borrado (desmarcado) no lleva nada social:
    `deleted_at IS NULL OR (published_at IS NULL AND comment IS NULL AND photo_key IS NULL)`;
  - un me gusta por persona y publicación (`PRIMARY KEY (post_id, user_id)`);
  - comentario de 1 a 500 caracteres, sin espacios al principio ni al final.
- **Disparador `trg_task_completions_social` (`BEFORE UPDATE`)**, por construcción:
  - al marcar `deleted_at` (desmarcar) pone a `NULL` `published_at`, `post_id`, `comment` y `photo_key`;
  - si `post_id` cambia o pasa a `NULL` (retirar, desmarcar, volver a publicar), borra los me gusta,
    comentarios y ocultaciones de la publicación anterior.
  Así ningún camino de código (push, rutas, purga, SQL a mano) puede dejar me gusta o comentarios
  colgados de una publicación retirada (FR-003, FR-005, FR-016).
- **Borrar una tarea** (gancho `onDeleted` de la tarea, en el mismo SAVEPOINT del push) retira las
  publicaciones de sus completados y les quita la foto (`published_at`, `post_id` y `photo_key` a
  `NULL`); el comentario y la copa se conservan.
- Índice del timeline: `idx_task_completions_published (user_id, published_at DESC, post_id DESC) WHERE
  published_at IS NOT NULL`.
- `published_at` se escribe truncado a milisegundos (`date_trunc('milliseconds', now())`), igual que
  `completed_at`: el cursor del timeline viaja en milisegundos y no debe perder orden (R7).

**Por qué `post_id` aleatorio y no el id del completado.**

- El id del completado es un **UUIDv5 derivado** de `(task_id, occurrence_date)` (spec 003): es estable
  para siempre. Con él como id de publicación, un enlace o un id visto antes de retirar volvería a
  apuntar a la misma publicación al publicarla de nuevo, y los me gusta de entonces podrían revivir.
- Con un id nuevo por publicación, retirar mata para siempre todo lo que apuntaba a ella (ids, me gusta,
  comentarios, ocultaciones) y ningún id real de la base del dueño (completado, tarea, grupo) sale nunca
  hacia otra persona (como los ids aleatorios del cuadrante de la 008).

**Alternativas descartadas.**

- Tabla `posts` aparte (`posts.completion_id`): retirar sería un `DELETE` con cascadas naturales, pero el
  estado "publicado" tiene que viajar con el completado a los dispositivos del dueño (FR-004), y el
  `pull` lee filas de `task_completions`; habría que tocar el completado igualmente.
- Me gusta y comentarios colgando de `completion_id`: retirar y volver a publicar resucitaría lo antiguo
  salvo que cada camino de código se acordara de borrarlo.
- Borrado lógico de comentarios (`deleted_at` de §5.2): conserva el texto sin motivo.

## R2. Sincronización de la parte social del completado (principio III)

**Decisión.**

1. **Bajada (`pull`)**: `TaskCompletionRow` gana `comment`, `publishedAt`, `postId` y `hasPhoto`
   (booleano: la clave de la foto **nunca** sale del servidor, ni al dueño).
2. **Subida (`push`)**: `TaskCompletionInput` gana dos campos opcionales, `comment` y `publish`
   (intención de publicar). **El servidor solo los aplica en el alta o al revivir** el completado (lo
   que el usuario hizo al completar). Sobre un completado vivo, completar otra vez sigue siendo
   `unchanged` y esos campos se ignoran.
3. `publish: true` publica **solo si, cuando el servidor aplica el alta, la tarea tiene un grupo vivo y
   visible para los amigos** (regla `publicar` de `privacidad.json`). Si no, el completado se guarda sin
   publicar y la fila que vuelve lo dice (`publishedAt: null`); la app avisa una vez.
4. **Después de completar, todo cambio social del completado va por rutas directas con red**: publicar,
   retirar, cambiar el comentario y poner, cambiar o quitar la foto (`/me/completions/{id}/…`,
   `contracts/api.md` §2). Cada ruta toma el cerrojo de sincronización del usuario, escribe con el
   disparador de sincronización (nueva `version` y `server_seq`) y avisa a los demás dispositivos por
   FCM, como `PATCH /groups/{id}/privacy` en la 008.
5. **Desmarcar** (borrado del `push`) lo quita todo por el disparador de R1.

**Por qué publicar es una excepción a "gana el último".** Publicar es una decisión de privacidad, como la
visibilidad de un grupo en la 008. Con "gana el último", un dispositivo que lleva días sin red y sube su
copia del completado (o un cambio del comentario) **volvería a publicar algo que el usuario retiró**
desde otro dispositivo. Con la regla de arriba es imposible: retirar exige que el completado exista en el
servidor, y a partir de ese momento ningún `push` sobre esa fila viva toca `published_at`, `post_id` ni
`comment` (guardia, T003). Solo otra acción explícita del usuario (publicar con red, o desmarcar y
volver a completar con la casilla) publica de nuevo.

**Sin conexión al completar** (caso límite de la spec): el completado, su comentario y la intención de
publicar se guardan en drift y en la cola como siempre, y se aplican al subir. La foto se guarda
comprimida en la base local (`pending_photos`, R9) y se sube aparte con la ruta de la foto cuando el
completado ya está en el servidor. Hasta entonces la publicación se ve sin foto; si en **7 días** no se
ha podido subir, se descarta y se avisa (la publicación sigue, sin foto).

**Casos raros aceptados** (anotados en `decisiones.md`):

- Dos dispositivos completan la misma ocurrencia: el segundo alta es `unchanged` y su comentario y su
  intención de publicar se pierden (la app lo nota porque la fila que vuelve no los lleva y avisa). Se
  puede publicar o comentar después desde el historial.
- Un dispositivo sin red completa con la casilla; otro desmarca ese completado antes de que el primero
  suba: al subir, el alta **revive** el completado (regla de la 003) y lo publica, porque fue una acción
  explícita del usuario con la casilla marcada y el grupo sigue visible.

**Alternativas descartadas.**

- Todo por la cola con "gana el último" (`published_at` como un campo más): riesgo descrito.
- Publicar siempre por ruta directa con red, también al completar: contradice el caso límite de la spec
  (la intención de publicar se guarda sin conexión).
- Fusionar por campo o comparar marcas de tiempo del cliente: la constitución prohíbe fusionar campos y
  el reloj del cliente no es de fiar.

**Versiones.** Base local drift **v7** (columnas nuevas en `task_completions` y tabla `pending_photos`,
migración atómica de siempre) y `kSyncSchemaVersion` **6**: cada dispositivo reinicia el cursor y vuelve a
bajar todo, para que un móvil que actualiza la app tarde tenga el estado de publicación real de sus
completados. Despliegue: la API antes que la app (una app vieja ignora los campos nuevos y nunca manda
`publish`).

## R3. Subida de la foto: a través de la API, validada antes de guardarla

**Decisión.** `PUT /me/completions/{id}/photo` con el WebP en el cuerpo (`image/webp`, hasta 300 000
bytes). La API, **antes de guardar nada**:

1. Corta el cuerpo en 300 000 bytes (tope propio de la ruta; el global de 64 KB no se le aplica; Caddy ya
   admite 2 MiB). Más grande → `413`.
2. Valida la estructura WebP **byte a byte**, sin fiarse de la cabecera `Content-Type` ni de la
   extensión (`apps/api/src/photos/webp.ts`, puro):
   - `RIFF`, tamaño del RIFF = tamaño del fichero − 8, `WEBP`;
   - trozos bien formados (tamaño dentro del fichero, relleno par) hasta el final exacto;
   - formato simple `VP8 ` (con o sin pérdida `VP8L`) o extendido `VP8X` **sin animación** (`ANIM`/`ANMF`
     → rechazada);
   - en `VP8 `: fotograma clave y código de inicio `9D 01 2A`; en `VP8L`: firma `0x2F`; dimensiones de
     1 a 4096 px en cada lado, coherentes con las del `VP8X` si lo hay.
3. **Sanea** el fichero: elimina los trozos `EXIF`, `XMP ` e `ICCP` y cualquier trozo desconocido,
   reescribe las marcas del `VP8X` y el tamaño del RIFF. **Ninguna ubicación GPS ni metadato de cámara**
   llega a guardarse aunque el cliente lo mande.
4. Comprueba la cuota diaria (R5) y sube a R2 los bytes saneados con `Content-Type: image/webp` y
   `Cache-Control: private, no-store`, con `Content-MD5` para que R2 compruebe la integridad.
5. Enlaza la clave al completado en una transacción (R5).

Rechazos: `422 invalid_photo` (no es WebP, está vacía, cortada, animada o con dimensiones fuera de
rango), `413` (demasiado grande), `429 photo_quota`, `503 photos_unavailable` (fotos desactivadas o R2
caído).

**Por qué por la API y no con URL prefirmada de subida.**

- **SC-006** pide que ninguna foto inválida "llegue a guardarse". Con subida directa, el fichero ya
  estaría en R2 antes de validarlo y habría que borrarlo después.
- **R2 no admite `POST` con política (`content-length-range`)**: una URL prefirmada de `PUT` no limita
  el tamaño de forma fiable, y quien tenga la URL podría subir hasta 5 GB durante su validez. Con 10 GB
  gratis, eso es un riesgo de **coste** (principio IV).
- Saneado de metadatos: con subida directa habría que descargar, reescribir y volver a subir.
- Coste en el VPS: como mucho 20 × 300 KB por usuario y día; despreciable.

**"Contenido" sin decodificar.** No se decodifica la imagen entera: haría falta `sharp` (libvips nativo,
~30 MB en la imagen de Docker) o un decodificador WASM, para una app de uso personal. La validación
estructural rechaza lo que no es WebP, lo vacío, lo cortado y lo animado; un flujo de bits manipulado con
cabeceras correctas solo puede fallar al pintarse en el cliente (el decodificador de Flutter es el de
Skia/libwebp). Residuo anotado para la auditoría.

**Alternativas descartadas.** URL prefirmada de `PUT` + confirmación con `HEAD` (riesgo de coste y SC-006);
reencodificar en el servidor (dependencia nativa); aceptar JPEG y convertir en el servidor (ídem).

## R4. Almacenamiento: interfaz propia, R2 por S3 firmado a mano

**Decisión.**

- Interfaz `PhotoStorage` (`apps/api/src/photos/storage.ts`): `put(key, bytes)`, `delete(key)` (idempotente)
  y `presignGet(key, ttlSeconds) → { url, expiresAt }`. Principio V: cambiar de proveedor no toca el resto.
- **Implementación S3** (`s3-storage.ts`) con **Signature Version 4 escrita en el proyecto**
  (`sigv4.ts`, `node:crypto` + `fetch`), región `auto` y estilo de ruta
  (`https://<R2_ACCOUNT_ID>.r2.cloudflarestorage.com/<R2_BUCKET>/<clave>`). Se prueba con los **vectores
  oficiales de AWS** (ejemplos de URL prefirmada y de `PUT` firmado de la documentación de SigV4), sin red.
- **Implementación en memoria** (`memory-storage.ts`) para los tests: guarda los objetos, firma URLs falsas
  con caducidad y simula cómo sirve R2 (`200` con la foto, `403` si la URL caducó, `404` si el objeto ya no
  existe). Los tests **nunca** usan R2 real.
- **Configuración** (`config.ts`): `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` y `R2_BUCKET`,
  **las cuatro o ninguna** (como `FCM_*`). Sin ninguna, las fotos quedan **desactivadas**: la API arranca,
  registra `photos_disabled`, la subida responde `503 photos_unavailable`, las publicaciones salen sin foto
  y `GET /me` dice `photosEnabled: false` (la app esconde el botón de foto). Con alguna pero no todas, la
  API no arranca (mensaje con los nombres, nunca los valores).
- **URL de lectura**: 300 s de validez **(supuesto)**. Firmarla es un cálculo local (HMAC): no llama a R2.
- **Si R2 falla**: subir da `503` (la app reintenta, R9); borrar falla y lo reintenta la recolección (R5);
  leer falla en el dispositivo y la app muestra "No se pudo cargar la foto" con reintentar. Nada de esto
  rompe el timeline ni la sincronización.
- Script manual `pnpm --filter api r2:check` (fuera de la CI, con el `.env` de Manuel): sube un WebP de
  prueba, firma una URL, la lee, borra el objeto y comprueba que la URL ya no sirve.

**Por qué SigV4 a mano.** Mismo criterio que FCM en la 006 (sin SDK de Google): son tres operaciones y
el algoritmo es HMAC encadenado con vectores de prueba oficiales. `@aws-sdk/client-s3` añade varios MB y
decenas de paquetes transitivos para tres llamadas.

**Alternativas descartadas.** `@aws-sdk/client-s3` + `s3-request-presigner` (peso y cadena de suministro);
`aws4fetch` (MIT, pequeña y razonable: **plan B** si la firma propia da problemas, con el visto bueno de
Manuel); MinIO en `docker-compose.yml` para desarrollo (otro servicio; con el almacenamiento en memoria en
los tests y `r2:check` contra R2 basta).

## R5. Ciclo de vida de las fotos: registro, enlace, recolección y cuotas

**Decisión.**

- **Tabla `photo_objects`**: una fila por objeto subido (`key`, `owner_id` con `ON DELETE SET NULL`,
  `byte_size`, `created_at`, `linked_at`, `upload_failed`). `task_completions.photo_key` es FK a
  `photo_objects(key)` (`ON DELETE RESTRICT`): **no se puede borrar el registro de una foto enlazada**.
- **Clave**: `p/<22 caracteres base64url de 16 bytes aleatorios>.webp`. Sin id de usuario, de completado
  ni fecha: no se adivina y no dice de quién es.
- **Subida** (R3): 1) dentro del cerrojo del usuario, cuota y alta del registro (`created_at = now()`);
  2) `PUT` a R2; 3) transacción con el cerrojo de sincronización: el completado sigue vivo y es suyo →
  `photo_key = clave`, `linked_at = now()`. Si R2 falla, `upload_failed = true`. La clave anterior (al
  sustituir) queda sin referencia.
- **Recolección por construcción** (`apps/api/src/photos/gc.ts`): un objeto se borra de R2 y del registro
  cuando **ningún completado lo referencia** y además fue enlazado alguna vez, falló la subida o tiene más
  de 1 hora (subida a medias). Da igual por qué quedó sin referencia (retirar, desmarcar, sustituir, borrar
  la tarea, purga de 90 días, borrar la cuenta en cascada): **no hay que acordarse de borrar la foto en
  cada camino**. Orden: primero R2, luego el registro; si R2 falla, se reintenta en la siguiente pasada.
- **Cuándo corre**: una pasada inmediata (sin esperar) tras confirmar cualquier cambio que pueda dejar
  fotos sin referencia (`push`, retirar, sustituir o quitar la foto) — así "deja de servirse al instante"
  —, y un barrido cada 10 minutos dentro del proceso de la API (como la purga diaria de `maintenance.ts`:
  sin cron ni servicio aparte), por lotes de 100.
- **Cuotas**: **20 fotos por usuario en 24 horas** (FR-009, supuesto de la spec), ventana deslizante,
  contadas en la tabla **`photo_uploads`** (migración `0009`, corrección del 2026-12-17) dentro del cerrojo
  `2009` del usuario, en la misma transacción que da de alta el registro en `photo_objects`: dos subidas a
  la vez no la pasan y persiste aunque la API se reinicie. Cuentan todas las subidas que llegan a
  intentarse contra el almacenamiento, también las fallidas. Además, 10 subidas por minuto en memoria
  (frena reintentos en bucle).
  - *Corrección (bloque 2)*: la primera versión contaba filas de `photo_objects` sin las fallidas. La
    recolección borra la fila de una foto quitada o sustituida, así que subir y quitar en bucle nunca
    llegaba a 20 (solo lo frenaba el límite de 10/min: ~14 400 `PUT` al día, cada uno una operación de
    clase A de R2), y un `PUT` fallido tampoco contaba. Alternativas valoradas: (a) marca de borrado en
    `photo_objects` que conserve la fila 24 h: mezcla "objeto que puede estar en R2" con "subida que
    cuenta", obliga a cambiar la consulta de la recolección, sus tests y el de SC-007 (filas que siguen ahí
    tras borrar la cuenta) y deja una fila con clave que habría que impedir enlazar; (b) contador por
    usuario y día: es una ventana fija (40 seguidas alrededor de medianoche) y no da `Retry-After` exacto;
    tope diario en memoria: se reinicia con cada despliegue (lo que ya se descartó). **Elegida**: registro
    de subidas aparte, sin clave, purgado a las 24 h: la recolección y SC-007 no cambian, y la cuota es un
    simple `count` bajo el mismo cerrojo.

**Residuo aceptado: una URL ya emitida.** Una URL prefirmada es un portador: quien la tenga puede leer la
foto hasta que caduque (300 s). Tras retirar o desmarcar, la pasada inmediata borra el objeto y la URL deja
de servir (R2 da 404); si R2 no responde en ese momento, como mucho sirve hasta que caduca. Una URL
caducada da el mismo `403` exista o no el objeto (R2 comprueba la firma antes que el objeto), y la clave
no dice nada de la publicación.

**Alternativas descartadas.** Borrar la foto en cada ruta a mano (se olvida un camino: la cascada de
`users`); listar el bucket para buscar huérfanas (`ListObjectsV2` con XML, lento y caro en operaciones de
clase A); disparador que encole borrados (más piezas que un barrido con FK); cuota en memoria (se reinicia
con cada despliegue y protege el coste).

## R6. Acceso a una publicación: `resolveAccess` con destino publicación

**Decisión.** Se reutiliza la puerta de la 008:

- `AccessTarget` gana `{ postId }`. `resolveAccess` lo resuelve **en la misma y única sentencia**: une la
  publicación por `post_id` (`LEFT JOIN`, también con un id mal formado), toma a su autor como destino y
  añade los hechos de la publicación: `postLive` (publicada y completado vivo), `taskAlive`, `groupVisible`
  (grupo vivo y visible) y `hiddenByViewer`.
- `decideAccess('post', hechos)` (pura), con el orden de la 008: 1) quien llama con lo social apagado →
  `social_disabled`; 2) no existe, autor con lo social apagado o que me bloqueó → `not_found`; 3) soy el
  autor → `ok` si la publicación está viva (mi propia publicación, aunque su grupo ya no sea visible), si no
  `not_found`; 4) lo bloqueé yo, no somos amigos aceptados, la tarea o el grupo no cumplen, o la oculté →
  `not_found`; si no, `ok`.
- Las rutas `/posts/{postId}/…` (ver, me gusta, comentarios, ocultar) pasan por esa decisión; cualquier
  respuesta distinta de `ok` es el **404 uniforme** (`socialNotFound`, con su suelo de tiempo). Lo mismo
  para `/me/completions/{id}/…` con un completado de otra cuenta, borrado o inexistente.
- `privacidad.json` → `acceso` gana casos con `"ruta": "post"` (`contracts/casos-compartidos.md`).
- Sesión viva (`requireLiveSession`) en todas las rutas nuevas, también en `/me/completions` (deciden
  qué se publica).

**Por qué.** Una sola consulta y una sola decisión para "no existe" y "sin permiso" (SC-002, como la 008).
Reutilizar la misma función hace que la matriz de IDOR y los guardias existentes (registro de rutas,
404 a mano, número de sentencias) cubran las rutas nuevas sin inventar otro mecanismo.

**Alternativa descartada.** Una función de acceso separada para publicaciones: duplicaría las reglas de
amistad, bloqueo y lo social, y la próxima corrección de una se olvidaría en la otra.

## R7. Timeline

**Decisión.** `GET /timeline?cursor=&limit=` (`apps/api/src/posts/timeline.ts`).

- **Filtro en SQL** (§5.5 punto 3, FR-010), todo en la misma consulta: publicación viva
  (`published_at IS NOT NULL AND deleted_at IS NULL`), tarea viva, grupo vivo y `is_visible_to_friends`
  (sin grupo → no visible), autor amigo `accepted` con `social_enabled`, sin bloqueo en ningún sentido, no
  oculta por quien mira. Quien mira, con lo social encendido (si no, `403 social_disabled`). **No incluye
  mis propias publicaciones** (la spec dice "de mis amigos"; las mías se ven desde el historial)
  **(supuesto, duda 7)**.
- **Orden y cursor**: `published_at DESC, post_id DESC`. Cursor opaco (base64url de
  `{publishedAt en ms, postId}`), paginación por clave (`(published_at, post_id) < cursor`): lo que se
  publica mientras se pagina queda por encima y no desplaza nada; no hay repeticiones ni huecos (FR-011).
  Página de 20 (`limit` 1..50).
- **Tipo de salida en lista blanca** (`TimelinePost`, `.strict()` en todos los niveles, mapeo campo a
  campo, sin `...` sobre filas), validado con `respondStrict`: `postId`, `author {userId, username,
  displayName}`, `taskTitle`, `groupName`, `colorHex`, `completedAt`, `completedOn`, `publishedAt`,
  `comment`, `photo {url, expiresAt} | null`, `likeCount`, `likedByMe`, `commentCount`, `isMine`. Nunca:
  id del completado, de la tarea ni del grupo, notas, zona, correo, copa, `photo_key` suelta.
- **URL de la foto**: se firma en la misma respuesta, solo para las publicaciones que han pasado el filtro
  (la consulta no devuelve las demás). Si caduca mientras se mira, la app pide `GET /posts/{postId}` y
  recibe una nueva (otra vez tras el filtro).
- **Conteos coherentes con el filtro** (R8): `likeCount` y `commentCount` solo cuentan lo que quien mira
  podría ver.
- **Hora**: `completedAt` (instante; la app lo pinta en la zona de quien mira) y `completedOn` (el día de
  copas del autor, `cup_date`), como pide el caso límite de la spec. Con muchas publicaciones, instante y día
  permiten acotar la zona horaria del autor: se acepta por ser lo que pide la spec **(supuesto, duda 2)**.
- **Lectura coherente**: acceso y datos en una transacción `REPEATABLE READ READ ONLY`. Cualquier cambio
  confirmado antes (grupo oculto, amistad eliminada, bloqueo, lo social apagado, retirada) rige en la
  siguiente consulta (FR-012), sin caché en el servidor.
- **Rendimiento (SC-005)**: con 200 amigos y 1000 publicaciones la consulta recorre el índice de
  publicadas de cada amigo; los conteos son subconsultas por publicación de la página (20). Guardias: test
  de `EXPLAIN` (usa `idx_task_completions_published`, sin `Seq Scan` sobre `task_completions`) y banco
  `pnpm --filter api bench:timeline` (fuera de la CI): presupuesto del servidor **300 ms** la primera
  página y las siguientes. Plan B si no llega: índice con `INCLUDE` o desnormalizar el autor (decisión del
  Director).
- **Nada en el dispositivo** (FR-013): la app no guarda el timeline ni las fotos en disco (R9).

**Alternativas descartadas.** Paginar por `offset` (repite u omite con publicaciones nuevas); ordenar por
`completed_at` (publicar más tarde un completado antiguo lo enterraría y la spec pide "más reciente");
enviar la URL de la foto solo bajo demanda con una ruta aparte (una petición más por foto para la primera
página); cachear el timeline en el servidor (FR-012).

## R8. Me gusta, comentarios y ocultar

**Decisión.**

- **Me gusta**: `PUT` y `DELETE /posts/{postId}/like`, idempotentes (`INSERT … ON CONFLICT DO NOTHING` y
  `DELETE`), devuelven `{ liked, likeCount }`. Dos `PUT` cuentan uno (US3-1).
- **Comentarios**: `POST /posts/{postId}/comments` con `{ clientId, body }` (**revisado el 2026-12-18**,
  T026; antes `{ commentId, body }` con el id del cliente como clave primaria global, que convertía el `409
  id_conflict` en un oráculo de existencia de publicaciones sin acceso: QA bloque 3, hallazgo 1). `clientId`
  es un UUIDv7 del cliente con ámbito `(post_id, user_id, client_id)`: reenviar el mismo en la misma
  publicación devuelve el mismo comentario (`200`) sin duplicar; en otra publicación, o de otra persona,
  nunca choca (no hay 409). El `commentId` público lo genera el servidor. Texto plano: se recorta, de 1 a 500
  caracteres (contados como puntos de código, igual que `char_length`), sin caracteres de control salvo el
  salto de línea, con algún carácter visible y sin controles bidireccionales (T028, `textos.json`). Orden
  cronológico (`created_at, id`), paginado de 50 en 50. Sin editar (M08).
  - Alternativas descartadas en la revisión: clave única por usuario `(user_id, id)` (mi propio id de un
    comentario en una publicación perdida seguiría chocando: el mismo oráculo); clave `(post_id, id)` (un id
    de otra persona en la misma publicación delataría un comentario que no veo por un bloqueo); conservar el
    id del cliente como id público con unicidad `(post_id, user_id, id)` (ids públicos repetidos: el dueño
    borraría dos comentarios con un `DELETE` y el cursor `(created_at, id)` dejaría de ser una clave); cabecera
    `Idempotency-Key` (lo mismo que `clientId` con más infraestructura); responder al conflicto con un 201
    falso (un comentario que no existe).
- **Carreras con la retirada** (T027): una escritura de me gusta, comentario u ocultar que coincide con la
  retirada viola la FK de la publicación; esa violación (solo de `post_likes_post_fkey`,
  `post_comments_post_fkey` y `hidden_posts_post_fkey`) se responde con el 404 uniforme. Sin `FOR KEY SHARE`:
  la FK ya hace esa comprobación y no se añaden esperas a la retirada.
- **Borrar un comentario**: `DELETE /posts/{postId}/comments/{commentId}`: si quien llama puede ver la
  publicación, `204` siempre (borra solo si es el autor del comentario o el dueño de la publicación); si no,
  404 uniforme. `canDelete` en cada comentario le dice a la app cuándo ofrecerlo.
- **Quién ve un comentario o un me gusta** (`privacidad.json` → `comentarios`): quien puede ver la
  publicación, si el autor del comentario tiene lo social encendido y **no hay bloqueo en ningún sentido**
  ni con quien mira ni con el dueño de la publicación. Los de quien deja de ser amigo del autor se conservan
  y los ve quien siga teniendo acceso (M08). Los conteos usan la misma regla.
- Los comentarios muestran `username` y `displayName` del autor, nunca su id.
- **Ocultar**: `POST /posts/{postId}/hide` (`204`, idempotente; exige acceso). Una publicación oculta deja de
  salir en el timeline y en `GET /posts/{postId}` para quien la ocultó (404 uniforme), no para los demás.
  Sin deshacer **(supuesto, duda 9)**. Bloquear al autor usa `POST /blocks` de la 008 (con `author.userId`).
- **Me gusta y comentarios del dueño** en su propia publicación: permitidos.
- **Límites**: comentarios 10 por minuto y 200 al día por usuario; me gusta 60 por minuto (R10). El 429 llega
  antes de consultar nada y la app conserva lo escrito.

**Alternativas descartadas.** Contar todos los me gusta aunque sean de alguien bloqueado (el conteo
delataría actividad que no se ve); enseñar quién dio me gusta (no lo pide la spec); comentarios solo de mis
amigos (M08 dice que se conservan y los ve quien tenga acceso) **(duda 3)**.

## R9. App

**Decisión** (estilo y componentes de la spec 005; rutas y textos en `contracts/api.md` §5 y §6).

- **Completar desde la ficha** (`task_detail.dart`): sobre el botón Completar, "Añadir comentario o foto"
  (plegado) y la casilla **"Publicar en el timeline"**, desmarcada, solo si la tarea tiene un grupo vivo y
  visible para los amigos (`canOfferPublish`, regla `publicar` de `privacidad.json`). Al marcarla, el texto
  explica qué verán los amigos ("Tu nombre, «<título>», el grupo «<grupo>», la hora, el comentario y la
  foto") y, si lo social está apagado, que nadie lo verá hasta encenderlo. Sin tocar nada, Completar es el de
  siempre (principio I). Completar desde la lista, el widget o la notificación **nunca** publica (guardia:
  claves exactas del payload).
- **Completado hecho en la ficha e historial**: hora, comentario, foto, icono de publicado y acciones
  (Publicar / Retirar, Cambiar comentario, Poner, cambiar o quitar foto, Ver publicación). Todas con red
  (R2); sin red, "Necesitas conexión" y nada cambia. Retirar y quitar la foto piden confirmación ("Se
  borrarán sus me gusta, comentarios y la foto").
- **Historial** `/perfil/historial` ("Historial de completados", entrada desde el Perfil): completados del
  más reciente al más antiguo desde drift (sin red), por días, de 50 en 50, con iconos de copa, publicado,
  foto y comentario; al tocar uno, la hoja del completado.
- **Indicador de publicado** (FR-004): icono en la fila de la lista, en la ficha y en el historial (también
  "publicación pendiente" mientras la intención no ha subido).
- **Desmarcar un completado publicado o con foto** pide confirmación con lo que se perderá.
- **Pestaña Social**: el timeline es un **tercer segmento**, el primero y el elegido por defecto:
  "Timeline · Ranking · Amigos" (sigue la estructura de la 008). Tarjeta: avatar de inicial, nombre, tarea,
  grupo (`GroupChip`), hora, comentario, foto, me gusta y comentarios, y menú con "Ocultar publicación" y
  "Bloquear a <nombre>" (con confirmación). Carga más al llegar al final. Estados: vacío ("Cuando tus
  amigos publiquen lo que completan, aparecerá aquí" + cómo publicar y "Añadir amigos"), sin conexión
  (`AppNotice` "Sin conexión" y **ningún dato antiguo**), lo social apagado (la explicación de la 008).
- **Detalle de una publicación** `/social/publicaciones/:postId`: la tarjeta, los comentarios con
  "Borrar" cuando se puede, y el campo para escribir (contador 0/500, se conserva el texto si falla). En
  amplio, timeline a la izquierda y detalle a la derecha (como el detalle de un amigo); en medio, una
  columna de 720 dp como máximo.
- **Texto plano**: comentarios y títulos con `Text`, nunca HTML, Markdown ni enlaces automáticos.
- **Sin caché en el dispositivo** (FR-013): el timeline, las publicaciones y los comentarios viven solo en
  memoria, en fuentes `…SourceProvider` `autoDispose` **con el usuario en la clave** (lección del hallazgo 1
  del cierre de la 008); las fotos se cargan con `Image.network` (caché solo en memoria) y la caché de
  imágenes (`PaintingBinding.instance.imageCache`) se vacía al cerrar o perder la sesión y al cambiar de
  cuenta. Las peticiones a la URL de la foto **no llevan el token** de la API (guardia).
- **Selección y compresión de la foto** (Android y Windows):
  - `image_picker` (flutter.dev, BSD-3, gratis; dependencia nueva): galería en los dos y cámara en Android
    (`maxWidth/maxHeight` 1600 en Android, que además convierte HEIC a JPEG). En Windows usa el selector de
    ficheros.
  - Decodificación y reducción con el códec del motor de Flutter (`ui.ImageDescriptor` +
    `instantiateCodec` con el lado largo a 1600 px): nativo, rápido, aplica la orientación EXIF y devuelve
    **píxeles sin metadatos**.
  - Codificación a WebP con pérdida con el paquete **`image` 4.13.1** (MIT, Dart puro, **ya está en
    `pubspec.lock`** como dependencia de `flutter_launcher_icons`; pasa a dependencia directa, sin descargar
    nada nuevo), sin canal alfa, en un aislado (`Isolate.run`). Calidad 80 → 40 y, si no basta, lado largo
    1280 y 1024, hasta quedar **por debajo de 280 000 bytes** (margen sobre los 300 000 del servidor).
  - Formato que no se puede decodificar (HEIC en Windows, por ejemplo) → "No se puede usar esta imagen".
- **Fotos pendientes** (`pending_photos` en drift: bytes ya comprimidos, completado, intentos, fecha): se
  suben tras cada ciclo de sincronización con éxito en primer plano cuando el completado ya está en el
  servidor. Errores definitivos (`422`, `413`, completado que ya no existe) → se descarta y se avisa;
  `429`/`503`/sin red → se reintenta; con más de **7 días** → se descarta y se avisa ("No se pudo subir la
  foto de «…»; la publicación sigue sin foto"). Se borran con el completado al desmarcar y con todo lo local
  al cambiar de dueño (`_borrarTodo`); solo las sube una sesión del mismo dueño.

**Alternativas descartadas.**

- `flutter_image_compress`: no tiene implementación para Windows.
- `libwebp` compilado con *hooks* nativos (`native_toolchain_c`): más rápido, pero añade un binario y una
  cadena de compilación en Windows y Android para una foto al día.
- `file_selector` sin `image_picker`: sin cámara en Android.
- Guardar el timeline como la copia social de la 008: FR-013 lo prohíbe.
- Pestaña nueva en la barra: rompe las cinco pestañas de la 005; el timeline es lo social que se ve.

## R10. Límites de frecuencia y cuotas (por `user_id`)

| Clave | Límite | Rutas |
| :--- | :--- | :--- |
| `timelineRead` | 120/min | timeline, detalle, comentarios |
| `postLike` | 60/min | me gusta y quitarlo |
| `postComment` + `postCommentDay` | 10/min y 200/día | escribir comentarios |
| `socialWrite` (008) | 30/min | borrar comentario, ocultar |
| `completionSocial` | 30/min | publicar, retirar, comentario del completado, quitar foto, URL de mi foto |
| `photoUpload` | 10/min (memoria) + **20 en 24 h** (base, `photo_uploads`, R5) | subir foto |

El 429 lleva `Retry-After` y llega antes de consultar nada. Los límites en memoria se reinician con la API
(como los de la 008); la cuota de fotos no.

## R11. Casos compartidos (principio VIII)

- `privacidad.json` → `acceso`: casos nuevos con `"ruta": "post"` (lo lee la API).
- `privacidad.json` → `comentarios` (nuevo): quién ve un comentario o un me gusta (lo lee la API).
- `privacidad.json` → `publicar` (nuevo): si se ofrece/permite publicar según el grupo de la tarea (lo
  leen la API, regla del `push` y de la ruta de publicar, y la app, `canOfferPublish`).
- `fotos.json` + `casos/fotos/*.webp` (nuevo): ficheros de prueba con el veredicto esperado (`valida` o
  `invalid_photo`, y qué trozos quedan tras sanear). Lo lee la API. Incluye `app-comprimida.webp`, generado
  por el compresor de la app; un test de la app comprueba que su compresor produce un fichero con la misma
  estructura (formato simple `VP8 `, sin metadatos, < 280 000 bytes), así los dos lados no se separan.

Detalle en `contracts/casos-compartidos.md`.

## R12. Tests primero y guardias (principios VII y IX)

Tests escritos antes del código en: esquema y disparadores, sincronización de la parte social, firma SigV4,
validación WebP, ciclo de vida de las fotos, acceso a publicaciones, timeline con oráculo, me gusta y
comentarios, y limpieza de la app al cambiar de cuenta. Guardias nuevos (se anotan en
`reglas-de-errores.md` en la tarea que los crea):

| Guardia | Dónde |
| :--- | :--- |
| Un `push` sobre un completado vivo no cambia `published_at`, `post_id`, `comment` ni la foto (dispositivo atrasado no republica) | `apps/api/test/posts/push-publication.test.ts` |
| El cliente no fija `photo_key`, `post_id` ni `published_at` (no están en la entrada) | ídem |
| Desmarcar, retirar o volver a publicar borra me gusta, comentarios y ocultaciones (disparador) | `apps/api/test/db/timeline-schema.test.ts` |
| Ninguna foto sin referencia sobrevive a la recolección, venga de donde venga (SC-007) | `apps/api/test/photos/gc.test.ts` |
| Ninguna foto inválida llega al almacenamiento (SC-006) | `apps/api/test/photos/upload.test.ts` |
| Respuesta estricta en timeline, publicación y comentarios | `apps/api/test/posts/strict-response.test.ts` |
| Oráculo sobre el cuerpo en bruto: nada de publicaciones fuera del filtro, ni ids reales, ni claves de foto fuera de su URL | `apps/api/test/posts/timeline-privacy.test.ts` |
| Rutas nuevas en el registro, sin 404 a mano, con sesión viva y su clase de límite | `apps/api/test/social/social-routes.ts`, `route-guards.test.ts` |
| Matriz de 404 uniforme e IDOR por `postId`, `commentId` y `completionId` | `apps/api/test/social/uniform-404.test.ts` |
| El timeline usa su índice | `apps/api/test/posts/timeline-plan.test.ts` |
| Ningún log lleva una URL firmada ni credenciales de R2 | `apps/api/test/photos/logs.test.ts` |
| Completar desde la lista, el widget o la notificación no manda `publish` ni `comment` | `apps/app/test/features/tasks/tasks_repository_test.dart`, `widget_actions_test.dart` |
| Nada del timeline de otra cuenta, cargando, con error o tras cerrar sesión; caché de imágenes vacía | `apps/app/test/features/timeline/` |
| Las fotos pendientes no las sube otra cuenta y se borran con el dueño | `apps/app/test/features/completions/pending_photos_test.dart` |
| La petición de la foto no lleva `Authorization` | `apps/app/test/features/timeline/post_photo_test.dart` |
| `cableado:` de los providers nuevos que lean sesión, zona o reloj | `apps/app/test/core/cableado_test.dart` y tests marcados |
| Pantallas nuevas a 360 dp con la letra al 130 %, también en Linux | `accesibilidad_test.dart` + `scripts/goldens.sh --check` |

## R13. Auditoría de privacidad de la Fase 4 y `/security-audit`

La revisión de cierre de QA es la **auditoría de privacidad de la Fase 4**, con Opus y adversarial
(`quickstart.md`, escenario H): enumeración de publicaciones y fotos; URLs caducadas, copiadas y de
publicaciones retiradas; IDOR por `postId`, `commentId` y `completionId`; tras bloquear, ocultar el grupo,
apagar lo social y eliminar la amistad; carreras de retirar mientras otro mira o pagina; fotos de
publicaciones fuera del filtro; tipo y tamaño manipulados, metadatos EXIF con GPS, WebP animado y fichero
cortado; datos residuales en la app; logs.

**`/security-audit`**: se recomienda una pasada **en modo guía** sobre la subida de fotos (validación,
saneado, tope de cuerpo, cuota), la firma SigV4 y las rutas de publicaciones **antes de desplegar la 009**
(T024, de Manuel), o incluir la 009 en la auditoría completa prevista antes del primer despliegue si se
fusiona antes.

## R14. Despliegue

- Orden: **la API antes que la app**, con la migración `0008` (`pnpm db:migrate`, nunca `push`).
- `.env` del VPS: `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` (secretos; las
  cuatro o ninguna). El bucket sigue sin acceso público y sin CORS (la app no es un navegador).
- Antes de desplegar: `pnpm --filter api r2:check` con las credenciales reales y la revisión de los límites
  de la capa gratuita de R2 (principio IV: 10 GB, operaciones de clase A y B; 20 fotos × 300 KB por usuario y
  día quedan muy lejos).
