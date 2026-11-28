# Data model · 002-grupos-y-sincronizacion

Fuente: `docs/especificacion.md` §5.1, §5.2 (`task_groups`, `devices`) y §5.4; decisiones en
`research.md`. El SQL de este documento es la **referencia** de las migraciones: Desarrollo no
lo interpreta, lo reproduce (como en la 001). Cualquier desviación se consulta al Director.

## Servidor (PostgreSQL 16)

### Migración 0001 (generada por `pnpm db:generate` desde `src/db/schema.ts`)

`sync_seq` con `pgSequence`; las tablas con nombres de restricciones explícitos. Las columnas
de widget (`is_visible_in_widget`, Fase 2) y privacidad (`is_visible_to_friends`,
`private_schedule_mode`, Fase 4) **no** se crean (FR-003).

```sql
CREATE SEQUENCE sync_seq AS bigint START WITH 1;

CREATE TABLE task_groups (
  id          uuid PRIMARY KEY,                      -- UUIDv7 del cliente, sin DEFAULT
  user_id     uuid NOT NULL,
  name        varchar(80) NOT NULL,
  color_hex   char(7) NOT NULL DEFAULT '#3B82F6',
  icon        varchar(50),
  sort_order  integer NOT NULL DEFAULT 0,
  created_at  timestamptz NOT NULL DEFAULT now(),    -- lo impone sync_touch()
  updated_at  timestamptz NOT NULL DEFAULT now(),    -- lo impone sync_touch()
  deleted_at  timestamptz,                           -- lo pone el servidor (op delete)
  version     integer NOT NULL DEFAULT 1,            -- lo impone sync_touch()
  server_seq  bigint NOT NULL DEFAULT nextval('sync_seq'), -- lo impone sync_touch()
  CONSTRAINT task_groups_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT task_groups_name_chk
    CHECK (char_length(name) BETWEEN 1 AND 80 AND name = btrim(name)),
  CONSTRAINT task_groups_color_hex_chk CHECK (color_hex ~ '^#[0-9A-F]{6}$'),
  CONSTRAINT task_groups_icon_chk CHECK (icon IS NULL OR icon ~ '^[a-z0-9_]{1,50}$'),
  CONSTRAINT task_groups_sort_order_chk CHECK (sort_order >= 0),
  CONSTRAINT task_groups_version_chk CHECK (version >= 1)
);
CREATE INDEX idx_task_groups_sync  ON task_groups (user_id, server_seq);
CREATE INDEX idx_task_groups_purge ON task_groups (deleted_at) WHERE deleted_at IS NOT NULL;

-- Idempotencia del push (research R6). Se purga a los 90 días.
CREATE TABLE sync_changes (
  change_id    uuid PRIMARY KEY,
  user_id      uuid NOT NULL,
  entity       varchar(40) NOT NULL,
  row_id       uuid NOT NULL,
  received_at  timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sync_changes_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES users(id) ON DELETE CASCADE
);
CREATE INDEX idx_sync_changes_user     ON sync_changes (user_id);
CREATE INDEX idx_sync_changes_received ON sync_changes (received_at);

-- Marca de purga por usuario (research R8).
CREATE TABLE sync_purge_marks (
  user_id     uuid PRIMARY KEY,
  purged_seq  bigint NOT NULL,
  purged_at   timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sync_purge_marks_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT sync_purge_marks_seq_chk CHECK (purged_seq > 0)
);
```

### Migración 0002 (personalizada: `drizzle-kit generate --custom --name sync_triggers`)

Drizzle no genera funciones ni disparadores; van en una migración SQL escrita a mano y
versionada como las demás.

```sql
CREATE FUNCTION sync_lock_user(p_user_id uuid) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  -- Cerrojo de transacción por usuario (research R2). 2002 = espacio "sync".
  PERFORM pg_advisory_xact_lock(2002, hashtext(p_user_id::text));
END $$;

CREATE FUNCTION sync_touch() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM sync_lock_user(NEW.user_id);
  IF TG_OP = 'INSERT' THEN
    NEW.version    := 1;
    NEW.created_at := now();
  ELSE
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
      RAISE EXCEPTION 'sync_touch: id y user_id no se pueden cambiar'
        USING ERRCODE = 'check_violation';
    END IF;
    NEW.version    := OLD.version + 1;
    NEW.created_at := OLD.created_at;
  END IF;
  NEW.updated_at := now();
  NEW.server_seq := nextval('sync_seq');
  RETURN NEW;
END $$;

CREATE TRIGGER trg_task_groups_sync
  BEFORE INSERT OR UPDATE ON task_groups
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
```

Reglas:

- **Ninguna** consulta de la API escribe `version`, `server_seq`, `created_at` ni
  `updated_at` de una tabla sincronizable.
- Toda transacción que escribe filas sincronizables llama a `sync_lock_user($userId)`
  **antes** de leer o escribir ninguna fila (helper `lockUserSync(tx, userId)`).
- Nunca `DELETE` de una fila sincronizable salvo en la purga (R8).
- `TRUNCATE` de los tests no dispara `sync_touch()` ni reinicia `sync_seq` (no hace falta).

### Cambios en tablas existentes

Ninguno. `devices.last_sync_seq` ya existe (migración 0000) y se actualiza tras cada `pull`
(research R7).

### Entidad: Grupo (`task_groups`)

| Campo | Tipo (API) | Reglas |
| :--- | :--- | :--- |
| `id` | uuid | UUIDv7 generado en el cliente (FR-005); inmutable |
| `name` | string | 1–80 caracteres tras recortar espacios (la API recorta; la BD exige recortado) |
| `colorHex` | string | `#RRGGBB`; la API acepta `[0-9A-Fa-f]` y guarda mayúsculas |
| `icon` | string \| null | `^[a-z0-9_]{1,50}$`; clave del catálogo de la app |
| `sortOrder` | integer | ≥ 0; empates se ordenan por `id` |
| `createdAt`, `updatedAt` | date-time | del servidor |
| `deletedAt` | date-time \| null | del servidor; no nulo = borrado (definitivo) |
| `version` | integer | ≥ 1, del servidor |
| `serverSeq` | integer | del servidor; cursor |

Transiciones: *(no existe)* → `upsert` con `baseVersion = null` → **viva** → `upsert` →
**viva** (versión +1) → `delete` → **borrada** → (90 días) → **purgada**. De **borrada** no
se vuelve a **viva** (`gone`, research R5).

### Borrado de un grupo (comportamiento fijado aquí; pantalla de la elección en la 003)

1. Borrar un grupo es un cambio `delete` de `taskGroup`: borrado lógico, definitivo.
2. Si el grupo tiene tareas (desde la 003), la app pregunta "¿Borrar también sus tareas o
   dejarlas sin grupo?". Lo elegido se escribe **en el cliente**, en la **misma transacción
   local** que el borrado del grupo y **antes** que él en la cola:
   - "Borrar sus tareas" → un `delete` de `task` por cada tarea del grupo.
   - "Dejarlas sin grupo" → un `upsert` de `task` con `groupId = null` por cada una.
   El protocolo no necesita ninguna operación especial (FR-012).
3. **Servidor (003):** un `upsert` de `task` cuyo `groupId` no existe, está borrado o es de
   otro usuario se guarda con `group_id = NULL` (estado `applied`, la fila devuelta lo
   muestra). Cubre la tarea creada sin conexión en un grupo que otro dispositivo borró: pasa
   a "sin grupo", nunca se pierde.
4. **Purga (003):** la FK de `tasks` será compuesta, `(group_id, user_id) REFERENCES
   task_groups(id, user_id) ON DELETE SET NULL (group_id)` (PostgreSQL 15+), como red de
   seguridad al purgar un grupo; la 003 añade el `UNIQUE (id, user_id)` de `task_groups`
   que necesita.
5. **Cliente:** una tarea con `groupId` nulo o que no corresponde a ningún grupo local se
   muestra con `colorSinGrupo` (US1-4).
6. **En la 002** no hay tareas: el borrado solo pide confirmación. El método
   `GroupsRepository.delete(id)` se amplía en la 003 con la elección.

### Mantenimiento diario (research R8)

```sql
-- 1. Por cada tabla sincronizable, en lotes de 1000 y en una transacción por lote:
WITH purged AS (
  DELETE FROM task_groups
  WHERE id IN (SELECT id FROM task_groups
               WHERE deleted_at < now() - interval '90 days' LIMIT 1000)
  RETURNING user_id, server_seq
)
INSERT INTO sync_purge_marks (user_id, purged_seq)
SELECT user_id, max(server_seq) FROM purged GROUP BY user_id
ON CONFLICT (user_id) DO UPDATE
  SET purged_seq = GREATEST(sync_purge_marks.purged_seq, EXCLUDED.purged_seq),
      purged_at  = now();

-- 2. Idempotencia caducada
DELETE FROM sync_changes WHERE received_at < now() - interval '90 days';

-- 3. Dispositivos huérfanos (deuda 6 de la 001); sus sesiones caen en cascada
DELETE FROM devices d
WHERE d.created_at < now() - interval '1 day'
  AND NOT EXISTS (
    SELECT 1 FROM sessions s
    WHERE s.device_id = d.id AND s.rotated_at IS NULL
      AND s.revoked_at IS NULL AND s.expires_at > now());
```

### Comprobación de resincronización en el `pull`

`410 resync_required` si `since > 0` y (`since < sync_purge_marks.purged_seq` del usuario, o
`since > (SELECT last_value FROM sync_seq)`). Se comprueba dentro de la misma transacción
`REPEATABLE READ` que lee las filas.

## Cliente (SQLite con `drift`)

Fichero `taskillo.sqlite` en el directorio de soporte de la app (`drift_flutter`). Esquema
versión 1 (`schemaVersion` de `drift`). Sin claves foráneas locales (las filas llegan en
cualquier orden).

### `task_groups` (espejo de las filas vivas del servidor más las creadas en local)

| Columna | Tipo | Notas |
| :--- | :--- | :--- |
| `id` | TEXT PK | UUIDv7 |
| `name` | TEXT NOT NULL | |
| `color_hex` | TEXT NOT NULL | mayúsculas |
| `icon` | TEXT NULL | |
| `sort_order` | INTEGER NOT NULL | |
| `version` | INTEGER NULL | última versión conocida del servidor; `NULL` = nunca la devolvió el servidor |
| `server_seq` | INTEGER NULL | idem |
| `updated_at` | INTEGER NULL | del servidor (ms desde epoch, UTC) |

Índice `(sort_order, id)`. Las filas borradas no se guardan: un borrado local o una fila
borrada que llega del servidor eliminan la fila.

### `sync_outbox` (cola de cambios; solo en el cliente)

| Columna | Tipo | Notas |
| :--- | :--- | :--- |
| `seq` | INTEGER PK AUTOINCREMENT | orden de subida |
| `change_id` | TEXT NOT NULL UNIQUE | UUIDv7; se envía como `changeId` |
| `entity` | TEXT NOT NULL | `taskGroup` (la 003 añade más) |
| `row_id` | TEXT NOT NULL | id de la fila |
| `op` | TEXT NOT NULL | `upsert` \| `delete` |
| `base_version` | INTEGER NULL | `version` local en el momento del primer cambio pendiente |
| `payload` | TEXT NULL | JSON del `*Input` de la entidad (`toJson()` del modelo generado); `NULL` en `delete` |
| `created_at` | INTEGER NOT NULL | ms desde epoch |
| `attempts` | INTEGER NOT NULL DEFAULT 0 | > 0 = ya se envió alguna vez: **inmutable** |
| `last_error` | TEXT NULL | código del último `rejected` o error, para diagnóstico |

Índice `(entity, row_id)`.

**Reglas de compactación** (dentro de la transacción de la escritura; `P` = última entrada
de la misma fila con `attempts = 0`):

| Escritura local | Hay `P` | Resultado |
| :--- | :--- | :--- |
| `upsert` | `P.op = upsert` | `P.payload` = fila nueva (conserva `base_version` y `change_id`) |
| `upsert` | no | nueva entrada `upsert`, `base_version` = `version` local |
| `delete` | sí, la fila no tiene `version` local y no hay entradas enviadas de la fila | se borra `P`; no se envía nada |
| `delete` | sí, en otro caso | `P` pasa a `op = delete`, `payload = NULL` |
| `delete` | no | nueva entrada `delete`, `base_version` = `version` local |

### `sync_state` (una sola fila, `id = 1`)

| Columna | Tipo | Notas |
| :--- | :--- | :--- |
| `id` | INTEGER PK | siempre 1 |
| `owner_user_id` | TEXT NULL | usuario dueño de los datos locales |
| `cursor` | INTEGER NOT NULL DEFAULT 0 | último `server_seq` guardado |
| `schema_version` | INTEGER NOT NULL | `kSyncSchemaVersion` de la app (1 en la 002) |
| `last_sync_at` | INTEGER NULL | fin del último ciclo correcto (ms) |
| `generation` | TEXT NULL | UUID v4 nuevo cada vez que `ensureOwner` vacía la base (otro dueño, cambio de versión o tras `wipeAll`); el motor lo compara, junto al dueño, en cada transacción que escribe, para que un ciclo en vuelo no escriba en una sesión nueva del mismo usuario. Añadida en el esquema drift 2 (hallazgo medio 2 del QA del bloque 4) |

### Ciclo de vida de la base local

| Momento | Acción |
| :--- | :--- |
| Inicio de sesión / registro / sesión restaurada | si `owner_user_id` ≠ usuario → borrar todo y fijar el dueño; si `schema_version` ≠ `kSyncSchemaVersion` → borrar las filas sin cambios pendientes, cursor 0 y fijar la versión |
| Cerrar sesión / cerrar en todos | ciclo de sincronización (máx. 5 s); si queda cola → confirmación; borrar las tres tablas |
| Sesión caducada | parar el motor; **no** se borra nada |
| `410 resync_required` | borrar las filas sin cambios pendientes, cursor 0, descargar desde 0 |

### Aplicar filas del servidor (pull y respuestas del push)

En una transacción local por página (o por lote de respuestas):

1. Respuesta del `push`: borrar la entrada de la cola por `seq`.
2. Si la fila tiene **otras** entradas en la cola → no se toca la fila local.
3. Si no: fila `null` o con `deletedAt` → borrar la fila local; si no → insertar o
   sustituir con los valores del servidor (`version`, `server_seq`, `updated_at` incluidos).
4. `pull`: al final, `cursor = page.cursor` en la misma transacción.
5. `rejected`: además de lo anterior, se guarda el código en el log de diagnóstico.

## Cómo añadir una tabla sincronizable (para la 003)

1. Tabla con las columnas de sincronización, `user_id`, índice `(user_id, server_seq)` e
   índice parcial de purga; disparador `trg_<tabla>_sync` en una migración personalizada (el
   test del esquema falla si falta).
2. Entrada en el registro de la API (`src/sync/entities.ts`): esquemas `*Input`/`*Row`,
   clave del `pull`, campo del `push`, comparación de campos, política (`tombstone` o
   `revive`) y validación con la BD si tiene referencias.
3. Contrato: campo opcional nuevo en `PushChange`/`PushResult`, array nuevo en
   `PullResponse`, valor nuevo en `SyncEntity` (cambio aditivo; decide el Director).
4. Cliente: tabla `drift`, adaptador en el registro del motor y `kSyncSchemaVersion + 1`.
5. Mantenimiento: la purga recorre el registro, no hay que tocarla.
