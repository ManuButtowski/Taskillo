# Data model: Timeline, me gusta, comentarios y fotos (spec 009)

Decisiones en [research.md](research.md) (R0 a R14). Nombres de restricciones, índices y disparadores
explícitos, como en las specs anteriores, para poder comprobarlos en los tests.

## Servidor: migración `0008_timeline`

Generada con `pnpm db:generate --name timeline` y ajustada a mano (disparador y funciones, como la 0004,
la 0006 y la 0007). Nunca `drizzle-kit push`. Todo en una transacción. Orden:

### 1. `photo_objects` (R5)

Registro de cada objeto subido al almacenamiento. Va primero porque `task_completions.photo_key` lo
referencia. No es sincronizable.

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `key` | `TEXT PRIMARY KEY` | `photo_objects_key_chk`: `key ~ '^p/[A-Za-z0-9_-]{22}\.webp$'` |
| `owner_id` | `UUID` | FK `photo_objects_owner_fkey` → `users(id) ON DELETE SET NULL` (el registro sobrevive a la cuenta para poder borrar el objeto) |
| `byte_size` | `INTEGER NOT NULL` | `photo_objects_size_chk`: `BETWEEN 1 AND 300000` (bytes ya saneados) |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |
| `linked_at` | `TIMESTAMPTZ` | Cuándo se enlazó a un completado (solo la petición que la sube) |
| `upload_failed` | `BOOLEAN NOT NULL DEFAULT FALSE` | El `PUT` al almacenamiento falló o no se sabe si llegó |

- `idx_photo_objects_owner_created (owner_id, created_at)`: cuota de 24 h.
- `idx_photo_objects_created (created_at)`: barrido de la recolección.

**Recolección** (`apps/api/src/photos/gc.ts`): un objeto es basura si

```sql
NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.photo_key = o.key)
AND (o.linked_at IS NOT NULL OR o.upload_failed OR o.created_at < now() - interval '1 hour')
```

Se borra primero del almacenamiento (`delete` idempotente) y después el registro (`DELETE ... WHERE key =
$1 AND NOT EXISTS (...)`; la FK `RESTRICT` impide borrar uno enlazado). Lotes de 100,
`FOR UPDATE SKIP LOCKED`. Índice de apoyo: `idx_task_completions_photo (photo_key) WHERE photo_key IS NOT
NULL`.

**Cuota**: ~~`count(*) FROM photo_objects ...`~~ **sustituida por la migración `0009_photo_uploads`** (ver
"Servidor: migración `0009_photo_uploads`" más abajo): `photo_objects` pierde filas cuando la recolección
borra una foto quitada o sustituida, así que no sirve para contar subidas. `idx_photo_objects_owner_created`
se elimina en la 0009 (solo servía a la cuota).

**Enlace**: solo dentro de la petición que subió la clave y si `created_at > now() - interval '10 minutes'`
(defensa: la recolección nunca toca una clave fresca sin enlazar).

### 2. `task_completions` (R1, R2)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `comment` | `TEXT` | `task_completions_comment_chk`: `comment IS NULL OR (char_length(comment) BETWEEN 1 AND 200 AND comment = btrim(comment))` |
| `published_at` | `TIMESTAMPTZ` | Momento de la publicación, truncado a ms. `NULL` = no publicado |
| `post_id` | `UUID` | Id aleatorio de la publicación (`gen_random_uuid()`, PostgreSQL 13+ sin extensiones), nuevo en cada publicación. `task_completions_post_id_key UNIQUE` |
| `photo_key` | `TEXT` | FK `task_completions_photo_fkey` → `photo_objects(key) ON DELETE RESTRICT` |

- `task_completions_post_chk`: `(published_at IS NULL) = (post_id IS NULL)`.
- `task_completions_tombstone_social_chk`: `deleted_at IS NULL OR (published_at IS NULL AND post_id IS NULL
  AND comment IS NULL AND photo_key IS NULL)`.
- `idx_task_completions_published (user_id, published_at DESC, post_id DESC) WHERE published_at IS NOT
  NULL`: timeline (R7).
- `idx_task_completions_photo (photo_key) WHERE photo_key IS NOT NULL`: recolección.
- `ADD COLUMN` sin valor por defecto no dispara `sync_touch()`: ninguna fila existente cambia de `version`
  ni de `server_seq` (test). La app vuelve a bajarlo todo por `kSyncSchemaVersion` (R2).

**Disparador `trg_task_completions_social`** (`BEFORE UPDATE ON task_completions FOR EACH ROW`, función
`task_completions_social_guard()`; se ejecuta antes que `trg_task_completions_sync` por orden alfabético):

```sql
IF NEW.deleted_at IS NOT NULL THEN            -- desmarcar: nada social en un borrado (FR-005)
  NEW.published_at := NULL; NEW.post_id := NULL; NEW.comment := NULL; NEW.photo_key := NULL;
END IF;
IF OLD.post_id IS NOT NULL AND NEW.post_id IS DISTINCT FROM OLD.post_id THEN   -- retirar o republicar
  DELETE FROM post_likes    WHERE post_id = OLD.post_id;
  DELETE FROM post_comments WHERE post_id = OLD.post_id;
  DELETE FROM hidden_posts  WHERE post_id = OLD.post_id;
END IF;
RETURN NEW;
```

Las filas hijas se borran antes de que cambie la clave referenciada: las FK de abajo (sin acción en
`UPDATE`) se cumplen al final de la sentencia.

**Escrituras** (quién escribe cada columna):

| Columna | Push: alta o revivir | Push: fila viva | Rutas `/me/completions/{id}/…` | Desmarcar |
| :--- | :--- | :--- | :--- | :--- |
| `comment` | el de la entrada (o `NULL`) | no se toca | `PUT …/comment` | `NULL` (disparador) |
| `published_at`, `post_id` | si `publish` y el grupo es visible: `date_trunc('milliseconds', now())` y `gen_random_uuid()` | no se toca | `PUT`/`DELETE …/publication` | `NULL` (disparador) |
| `photo_key` | nunca | nunca | `PUT`/`DELETE …/photo` | `NULL` (disparador) |

**Borrar una tarea** (`onDeleted` de la tarea, mismo SAVEPOINT): `UPDATE task_completions SET
published_at = NULL, post_id = NULL, photo_key = NULL WHERE task_id = $1 AND user_id = $2 AND (published_at
IS NOT NULL OR photo_key IS NOT NULL)`. El comentario y la copa se conservan.

### 3. `post_likes` (R8)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `post_id` | `UUID NOT NULL` | FK `post_likes_post_fkey` → `task_completions(post_id) ON DELETE CASCADE` |
| `user_id` | `UUID NOT NULL` | FK `post_likes_user_fkey` → `users(id) ON DELETE CASCADE` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

- `post_likes_pkey PRIMARY KEY (post_id, user_id)` (uno por persona; también sirve para contar).
- `idx_post_likes_user (user_id)`: cascada al borrar la cuenta.

### 4. `post_comments` (R8)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `id` | `UUID PRIMARY KEY` | UUIDv7 del cliente (idempotencia). **Cambia en la 0010**: lo genera el servidor; la idempotencia pasa a `client_id` (ver "migración `0010_comment_client_id`") |
| `post_id` | `UUID NOT NULL` | FK `post_comments_post_fkey` → `task_completions(post_id) ON DELETE CASCADE` |
| `user_id` | `UUID NOT NULL` | FK `post_comments_user_fkey` → `users(id) ON DELETE CASCADE` |
| `body` | `TEXT NOT NULL` | `post_comments_body_chk`: `char_length(body) BETWEEN 1 AND 500 AND body = btrim(body)` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | truncado a ms (cursor) |

- `idx_post_comments_post (post_id, created_at, id)`: lista y cursor.
- `idx_post_comments_user (user_id)`: cascada.
- Borrar = `DELETE` (no se sincroniza: sin `deleted_at`).

### 5. `hidden_posts` (R8)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `user_id` | `UUID NOT NULL` | FK `hidden_posts_user_fkey` → `users(id) ON DELETE CASCADE` |
| `post_id` | `UUID NOT NULL` | FK `hidden_posts_post_fkey` → `task_completions(post_id) ON DELETE CASCADE` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

- `hidden_posts_pkey PRIMARY KEY (user_id, post_id)`.

### Borrar la cuenta (por construcción, R0)

`DELETE FROM users WHERE id = $1` → cascada a completados, me gusta, comentarios, ocultaciones; sus
`photo_objects` quedan con `owner_id = NULL` y sin referencia → la recolección los borra del
almacenamiento. Test SQL (T007).

### `schema.ts`

Columnas nuevas de `taskCompletions`; tablas `photoObjects`, `postLikes`, `postComments`, `hiddenPosts`;
constantes `COMPLETION_COMMENT_MAX = 200`, `POST_COMMENT_MAX = 500`, `PHOTO_MAX_BYTES = 300_000`. Retirar
"Sin las columnas de FR-014 de la Fase 4" del comentario de la 003.

### Configuración (`config.ts`, `.env.example`, `docker-compose.yml`, `deploy/README.md`)

| Variable | Valor | Uso |
| :--- | :--- | :--- |
| `R2_ACCOUNT_ID` | 32 caracteres hexadecimales | Punto de acceso `https://<id>.r2.cloudflarestorage.com` |
| `R2_ACCESS_KEY_ID` | texto | Credencial S3 del token de R2 (solo lectura y escritura en el bucket) |
| `R2_SECRET_ACCESS_KEY` | texto (secreto) | Ídem; nunca en logs ni mensajes |
| `R2_BUCKET` | nombre de bucket S3 (`taskillo-assets` en producción) | |

Las cuatro o ninguna. Sin ninguna: fotos desactivadas (`photos_disabled` en el log al arrancar).

## Servidor: migración `0009_photo_uploads` (corrección del bloque 2, T025)

Decidida el 2026-12-17 tras el bloque 2 (`decisiones.md`; research R5 "Cuota"). La 0008 ya está aplicada y
commiteada: **no se edita**; la corrección es una migración nueva, generada con
`pnpm db:generate --name photo_uploads` y revisada a mano. Todo en una transacción.

### `photo_uploads`: registro de subidas para la cuota

Una fila por cada subida que **llega a intentarse contra el almacenamiento** (validada y reservada), se
complete, falle (`upload_failed`) o se quede sin enlazar. Independiente de `photo_objects`: la recolección
no la toca salvo para purgar lo de más de 24 h. No es sincronizable. **No guarda la clave de la foto** (nada
la une al objeto, que puede no existir ya).

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `id` | `BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | |
| `user_id` | `UUID NOT NULL` | FK `photo_uploads_user_fkey` → `users(id) ON DELETE CASCADE` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

- `idx_photo_uploads_user_created (user_id, created_at)`: cuota de 24 h.
- `DROP INDEX idx_photo_objects_owner_created` (ya no lo usa nadie).
- **Relleno** en la misma migración: `INSERT INTO photo_uploads (user_id, created_at) SELECT owner_id,
  created_at FROM photo_objects WHERE owner_id IS NOT NULL AND created_at > now() - interval '24 hours'`
  (incluidas las `upload_failed`), para que una base con subidas recientes no regale cuota al migrar.

**Cuota** (`apps/api/src/photos/upload.ts`), en **una** transacción bajo
`pg_advisory_xact_lock(2009, hashtext(user_id))`:

1. `SELECT count(*), min(created_at) FROM photo_uploads WHERE user_id = $1 AND created_at > now() -
   interval '24 hours'`; si `count >= 20` → `quota` con `Retry-After = ceil(min(created_at) + 24 h - now())`
   (mínimo 1).
2. Si no, `INSERT INTO photo_uploads (user_id)` **y** `INSERT INTO photo_objects (...)` en la misma
   transacción.

Cuentan **todas** las reservas: las que acaban bien, las `upload_failed` (el `PUT` se intentó y R2 pudo
cobrarlo o guardarlo) y las que no llegan a enlazarse porque el completado desapareció. **No** cuentan las
rechazadas antes de reservar (no es WebP válido, demasiado grande, completado ajeno, fotos desactivadas):
no tocan el almacenamiento.

**Purga**: cada pasada de la recolección (`collectPhotos`) termina con `DELETE FROM photo_uploads WHERE
created_at < now() - interval '24 hours'` (sin cerrojo: una fila de más de 24 h ya no cuenta). Borrar la
cuenta borra sus filas en cascada.

## Servidor: migración `0010_comment_client_id` (corrección del bloque 3, T026)

Decidida el 2026-12-18 tras el bloque 3 (`decisiones.md`; QA bloque 3, hallazgo 1). Con `post_comments.id`
elegido por el cliente y único en toda la tabla, el `409 id_conflict` decía si un id seguía existiendo en
**cualquier** publicación, también en una a la que quien llama ya no tiene acceso. La 0008 y la 0009 ya están
aplicadas: **no se editan**. Migración nueva, generada con `pnpm db:generate --name comment_client_id` y
revisada a mano, en una transacción:

```sql
ALTER TABLE post_comments ADD COLUMN client_id uuid;
UPDATE post_comments SET client_id = id;                     -- los existentes conservan su idempotencia
ALTER TABLE post_comments ALTER COLUMN client_id SET NOT NULL;
ALTER TABLE post_comments ALTER COLUMN id SET DEFAULT gen_random_uuid();
ALTER TABLE post_comments ADD CONSTRAINT post_comments_client_key UNIQUE (post_id, user_id, client_id);
```

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `id` | `UUID PRIMARY KEY DEFAULT gen_random_uuid()` | Id público (`commentId`), lo genera el servidor; el cliente nunca lo elige |
| `client_id` | `UUID NOT NULL` | Clave de idempotencia del cliente (UUIDv7); nunca sale en una respuesta |

- `post_comments_client_key UNIQUE (post_id, user_id, client_id)`: el único conflicto posible es con un
  comentario **propio** en la **misma** publicación, que quien llama ya ve (sus comentarios siempre le son
  visibles). Un id usado en otra publicación o por otra persona nunca choca, así que no hay 409.
- `gen_random_uuid()` es del núcleo de PostgreSQL 13+ (principio V). Los comentarios no se sincronizan: el
  id del servidor no contradice el principio III (la idempotencia del cliente se conserva con `client_id`).
- Alta: `INSERT … ON CONFLICT ON CONSTRAINT post_comments_client_key DO NOTHING` y lectura por `(post_id,
  user_id, client_id)` → 201 si se insertó, 200 con el existente si no.
- Borrar sigue siendo por `id` **y** `post_id` (`DELETE …/comments/{commentId}`).

## Servidor: tipos de salida (no son filas)

Tipos propios de `apps/api/src/posts/schemas.ts`, `.strict()` en todos los niveles, construidos campo a
campo. Forma exacta en `contracts/api.md`.

| Tipo | Campos | Nunca lleva |
| :--- | :--- | :--- |
| `TimelinePost` | `postId`, `author {userId, username, displayName}`, `taskTitle`, `groupName`, `colorHex`, `completedAt`, `completedOn`, `publishedAt`, `comment`, `photo`, `likeCount`, `likedByMe`, `commentCount`, `isMine` | id de completado, tarea o grupo; notas; zona; correo; copa; `photo_key` suelta |
| `PhotoUrl` | `url`, `expiresAt` | la clave fuera de la URL |
| `PostComment` | `commentId`, `author {username, displayName, isMe}`, `body`, `createdAt`, `canDelete` | id del autor |
| `LikeState` | `liked`, `likeCount` | quién dio me gusta |

`TaskCompletionRow` (propia, `pull` y rutas `/me/completions`) gana `comment`, `publishedAt`, `postId` y
`hasPhoto`. `TaskCompletionInput` gana `comment` (opcional, `string | null`, 1..200 tras recortar; vacío =
`null`) y `publish` (opcional, `boolean`).

### Acceso a una publicación (R6, `privacidad.json` → `acceso` con `ruta: "post"`)

`AccessTarget` gana `{ postId }`. `AccessFacts` gana, solo con ese destino, `post: { exists, live,
taskAlive, groupVisible, hiddenByViewer }` (`exists` = hay un completado con ese `post_id`; `live` =
publicado y no borrado). El destino (`target`) es el autor. Orden de `decideAccess('post', …)`:

1. `!viewerSocial` → `social_disabled`.
2. `!post.exists || !targetSocial || blockedByTarget` → `not_found`.
3. `isSelf` → `post.live ? ok : not_found`.
4. `blockedByViewer || friendship !== 'accepted' || !post.live || !post.taskAlive || !post.groupVisible ||
   post.hiddenByViewer` → `not_found`.
5. `ok`.

### Visibilidad de un comentario o un me gusta (R8, `privacidad.json` → `comentarios`)

Visible para quien mira V (que ya pasó el acceso a la publicación de A), hecho por C, si:
`C = V` o (`C.social_enabled` y sin bloqueo entre C y V en ningún sentido y sin bloqueo entre C y A en
ningún sentido). Los conteos aplican la misma regla.

### Regla de publicar (R2, `privacidad.json` → `publicar`)

Se ofrece la casilla (app) y se aplica `publish`/`PUT …/publication` (API) si la tarea está viva y tiene
un grupo vivo con `is_visible_to_friends`. Sin grupo o con grupo borrado o no visible → no. No depende de
lo social del autor (se puede publicar con lo social apagado; nadie lo ve hasta encenderlo).

## App

### Base local drift v7 (R2, R9)

`TaskCompletions` gana:

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `comment` | `TEXT NULL` | del servidor o el escrito al completar |
| `publishedAt` | `INTEGER NULL` | ms UTC; del servidor |
| `postId` | `TEXT NULL` | del servidor ("Ver publicación") |
| `hasPhoto` | `BOOLEAN NOT NULL DEFAULT FALSE` | del servidor |
| `publishPending` | `BOOLEAN NOT NULL DEFAULT FALSE` | solo local: intención de publicar aún sin respuesta del servidor; se borra al llegar la fila del servidor |

Tabla nueva `PendingPhotos` (solo local, no se sincroniza):

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `completionId` | `TEXT PRIMARY KEY` | una foto pendiente por completado (la última sustituye) |
| `bytes` | `BLOB NOT NULL` | WebP ya comprimido (< 280 000 bytes) |
| `createdAt` | `INTEGER NOT NULL` | ms; a los 7 días se descarta |
| `attempts` | `INTEGER NOT NULL DEFAULT 0` | |
| `nextAttemptAt` | `INTEGER NULL` | espera tras `429`/`503` |
| `failure` | `TEXT NULL` | `expired`, `invalid`, `gone`: pendiente de avisar; se borra al avisar |

Migración `from < 7` dentro de la transacción que relee `user_version` (guardia de la 006). `_borrarTodo`
(cambio de dueño) vacía también `PendingPhotos`. `kSyncSchemaVersion = 6`: `ensureOwner` reinicia el cursor
y el siguiente `pull` baja todo desde 0.

`TaskCompletionAdapter` guarda los campos nuevos del `pull` y del resultado del `push` y pone
`publishPending = false`. El payload del `push`:

- completar desde la ficha: `taskId`, `occurrenceDate`, `completedAt` y, si los hay, `comment` y
  `publish: true`;
- completar desde la lista, el widget, la notificación o cualquier otro sitio: **solo** `taskId`,
  `occurrenceDate`, `completedAt` (guardia de claves exactas);
- al partir una recurrente ("Esta y las siguientes"), el alta de cada completado que pasa a la tarea nueva:
  `taskId`, `occurrenceDate`, `completedAt` y, si lo había, `comment`; **nunca** `publish`. Su foto pendiente
  se reasigna al id nuevo (T033).

**Cola (corrección del bloque 4, T030; sustituye la regla de compactación de la 003):** un `delete` pendiente
**nunca** se fusiona con un `upsert` posterior de la misma fila, en ninguna entidad: el `upsert` entra como
entrada nueva detrás del `delete` y los dos viajan en orden. Motivo: desde la 009 el borrado de un completado
tiene efectos en el servidor (retira la publicación, borra me gusta, comentarios y foto) que el revivir no
deshace, y el servidor solo aplica `comment`/`publish` al revivir. El resto de la tabla de la 002 no cambia
(un `upsert` nunca enviado seguido de un `delete` sigue sin subir nada).

**Avisos en memoria (T031):** `completionNoticesProvider` solo admite avisos con el dueño (`addAll(owner, …)`)
de la sesión actual; el vigilante de sincronización depende del usuario de la sesión.

**Subida de fotos pendientes (T032):** respeta el `Retry-After` del `429`/`503` hasta 24 h
(`kPhotoRetryAfterMaximo`); la sincronización sigue topada en 5 min.

### Estado en memoria (sin disco)

- Timeline: `timelineSourceProvider(userId)` (`autoDispose`), páginas acumuladas y cursor; el provider
  público solo mira la fuente de la sesión actual.
- Publicación y comentarios: `postSourceProvider((userId, postId))` y
  `postCommentsSourceProvider((userId, postId))`.
- Borrador de comentario por publicación (memoria), se pierde al cambiar de sesión.
- Publicación elegida en amplio (`selectedPostProvider`), vuelve a `null` al cambiar de sesión.
- Al cerrar o perder la sesión y al cambiar de cuenta: `imageCache.clear()` y `clearLiveImages()`.
