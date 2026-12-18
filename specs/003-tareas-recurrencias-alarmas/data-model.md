# Data model · 003-tareas-recurrencias-alarmas

Fuente: `docs/especificacion.md` §5.2 (`tasks`, `task_exceptions`, `task_completions`) y §5.3;
decisiones en `research.md`. Como en la 001 y la 002, el SQL de este documento es la
**referencia** de las migraciones: Desarrollo no lo interpreta, lo reproduce. Cualquier
desviación se consulta al Director.

Columnas que **no** se crean (FR-014, principio VI): `points_awarded` (Fase 3), `comment`,
`photo_key` y `published_at` (Fase 4), y el índice `idx_completions_published`. Tampoco el
índice `idx_completions_user_date` (lo pedirán rachas y rankings de la Fase 3).

## Servidor (PostgreSQL 16)

### Migración 0003 (generada por `pnpm db:generate` desde `src/db/schema.ts`)

```sql
-- Necesario para las FK compuestas (el hijo es siempre del mismo usuario que el padre).
ALTER TABLE task_groups ADD CONSTRAINT task_groups_id_user_id_key UNIQUE (id, user_id);

CREATE TABLE tasks (
  id                    uuid PRIMARY KEY,           -- UUIDv7 del cliente
  user_id               uuid NOT NULL,
  group_id              uuid,                       -- FK compuesta en la migración 0004
  title                 varchar(200) NOT NULL,
  notes                 text,
  start_time            time,                       -- hora de reloj, zona = users.timezone
  duration_minutes      integer,
  alarm_offset_minutes  integer,
  alarm_time            time,
  scheduled_date        date,                       -- puntual; NULL sin recurrencia = "Sin fecha"
  recurrence_type       varchar(7),
  recurrence_days       smallint[],
  recurrence_start_date date,
  recurrence_end_date   date,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  version     integer NOT NULL DEFAULT 1,
  server_seq  bigint NOT NULL DEFAULT nextval('sync_seq'),
  CONSTRAINT tasks_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT tasks_id_user_id_key UNIQUE (id, user_id),
  CONSTRAINT tasks_title_chk CHECK (char_length(title) BETWEEN 1 AND 200 AND title = btrim(title)),
  CONSTRAINT tasks_notes_chk CHECK (notes IS NULL OR char_length(notes) BETWEEN 1 AND 2000),
  CONSTRAINT tasks_start_time_chk CHECK (start_time IS NULL OR extract(second FROM start_time) = 0),
  CONSTRAINT tasks_alarm_time_chk CHECK (alarm_time IS NULL OR extract(second FROM alarm_time) = 0),
  CONSTRAINT tasks_duration_chk CHECK (duration_minutes IS NULL
    OR (duration_minutes BETWEEN 1 AND 1440 AND start_time IS NOT NULL)),
  CONSTRAINT tasks_alarm_offset_chk CHECK (alarm_offset_minutes IS NULL
    OR (alarm_offset_minutes BETWEEN 0 AND 1440 AND start_time IS NOT NULL)),
  CONSTRAINT tasks_alarm_one_chk CHECK (alarm_time IS NULL
    OR (alarm_offset_minutes IS NULL AND start_time IS NULL)),
  CONSTRAINT tasks_when_chk CHECK (
    (start_time IS NULL AND alarm_time IS NULL AND alarm_offset_minutes IS NULL)
    OR scheduled_date IS NOT NULL OR recurrence_type IS NOT NULL),
  CONSTRAINT tasks_recurrence_chk CHECK (
    (recurrence_type IS NULL AND recurrence_days IS NULL
       AND recurrence_start_date IS NULL AND recurrence_end_date IS NULL)
    OR (recurrence_type IS NOT NULL AND scheduled_date IS NULL
       AND recurrence_start_date IS NOT NULL
       AND (recurrence_end_date IS NULL OR recurrence_end_date >= recurrence_start_date))),
  CONSTRAINT tasks_recurrence_type_chk CHECK (recurrence_type IN ('DAILY','WEEKLY','MONTHLY')),
  CONSTRAINT tasks_recurrence_days_chk CHECK (COALESCE(
    (recurrence_type IS NULL)
    OR (recurrence_type = 'DAILY' AND recurrence_days IS NULL)
    OR (recurrence_type IN ('WEEKLY','MONTHLY')
        AND recurrence_days IS NOT NULL
        AND array_ndims(recurrence_days) = 1
        AND array_lower(recurrence_days, 1) = 1
        AND array_position(recurrence_days, NULL) IS NULL
        AND ((recurrence_type = 'WEEKLY' AND cardinality(recurrence_days) BETWEEN 1 AND 7
              AND recurrence_days <@ ARRAY[1,2,3,4,5,6,7]::smallint[])
          OR (recurrence_type = 'MONTHLY' AND cardinality(recurrence_days) = 1
              AND recurrence_days[1] BETWEEN 1 AND 31))),
    false)),
  CONSTRAINT tasks_version_chk CHECK (version >= 1)
);
CREATE INDEX idx_tasks_sync  ON tasks (user_id, server_seq);
CREATE INDEX idx_tasks_purge ON tasks (deleted_at) WHERE deleted_at IS NOT NULL;
CREATE INDEX idx_tasks_group ON tasks (group_id) WHERE group_id IS NOT NULL AND deleted_at IS NULL;

CREATE TABLE task_exceptions (
  id                    uuid PRIMARY KEY,           -- UUIDv5 derivado (research R1)
  task_id               uuid NOT NULL,
  user_id               uuid NOT NULL,
  occurrence_date       date NOT NULL,              -- fecha original de la ocurrencia
  kind                  varchar(4) NOT NULL,
  new_date              date,
  new_start_time        time,
  new_duration_minutes  integer,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,
  version     integer NOT NULL DEFAULT 1,
  server_seq  bigint NOT NULL DEFAULT nextval('sync_seq'),
  CONSTRAINT task_exceptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT task_exceptions_task_fkey FOREIGN KEY (task_id, user_id)
    REFERENCES tasks(id, user_id) ON DELETE CASCADE,
  CONSTRAINT task_exceptions_task_date_key UNIQUE (task_id, occurrence_date),
  CONSTRAINT task_exceptions_kind_chk CHECK (
    (kind = 'SKIP' AND new_date IS NULL AND new_start_time IS NULL AND new_duration_minutes IS NULL)
    OR (kind = 'MOVE' AND (new_date IS NOT NULL OR new_start_time IS NOT NULL
                           OR new_duration_minutes IS NOT NULL))),
  CONSTRAINT task_exceptions_time_chk CHECK (new_start_time IS NULL OR extract(second FROM new_start_time) = 0),
  CONSTRAINT task_exceptions_duration_chk CHECK (new_duration_minutes IS NULL
    OR new_duration_minutes BETWEEN 1 AND 1440),
  CONSTRAINT task_exceptions_version_chk CHECK (version >= 1)
);
CREATE INDEX idx_task_exceptions_sync  ON task_exceptions (user_id, server_seq);
CREATE INDEX idx_task_exceptions_purge ON task_exceptions (deleted_at) WHERE deleted_at IS NOT NULL;

CREATE TABLE task_completions (
  id               uuid PRIMARY KEY,                -- UUIDv5 derivado (research R1)
  task_id          uuid NOT NULL,
  user_id          uuid NOT NULL,
  occurrence_date  date NOT NULL,                   -- fecha original de la ocurrencia
  completed_at     timestamptz NOT NULL,            -- del cliente, nunca posterior a now() (R2)
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz,                          -- desmarcar = borrado lógico
  version     integer NOT NULL DEFAULT 1,
  server_seq  bigint NOT NULL DEFAULT nextval('sync_seq'),
  CONSTRAINT task_completions_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT task_completions_task_fkey FOREIGN KEY (task_id, user_id)
    REFERENCES tasks(id, user_id) ON DELETE CASCADE,
  CONSTRAINT task_completions_task_date_key UNIQUE (task_id, occurrence_date),
  CONSTRAINT task_completions_version_chk CHECK (version >= 1)
);
CREATE INDEX idx_task_completions_sync  ON task_completions (user_id, server_seq);
CREATE INDEX idx_task_completions_purge ON task_completions (deleted_at) WHERE deleted_at IS NOT NULL;
```

`recurrence_type` admite `DAILY`, `WEEKLY` y `MONTHLY` (`tasks_recurrence_type_chk`; con
`NULL` el `IN` da `NULL` y deja pasar la fila, que es lo buscado: sin recurrencia).

`tasks_recurrence_days_chk` va envuelto en `COALESCE(..., false)` porque un `CHECK` que da
`NULL` **acepta** la fila: sin él pasaban `WEEKLY`/`MONTHLY` con `recurrence_days` `NULL` y
`MONTHLY` con `'{NULL}'`. Las condiciones de forma cierran además los arrays que
`cardinality` y `<@` no ven: multidimensionales (`'{{1,2},{3,4}}'` pasaba como semanal),
con límite inferior distinto de 1 (`'[2:3]={1,2}'`, `'[0:0]={5}'`) y con elementos `NULL`.
La base **no** exige días distintos ni ordenados en `WEEKLY` (`'{1,1}'` es válido aquí): eso
lo garantiza la normalización de la API (research R12) y no hace falta para la integridad.

En Drizzle: `date(..., { mode: 'string' })`,
`time(...)`, `smallint().array()`. Si `drizzle-kit` no sabe expresar alguna restricción
(p. ej. `extract`, `cardinality`), va con `check(name, sql\`...\`)`; el texto final de la
migración debe ser equivalente al de aquí.

### Migración 0004 (personalizada: `drizzle-kit generate --custom --name tasks_sync`)

```sql
-- FK de tasks a task_groups: SET NULL solo de group_id (PostgreSQL 15+), Drizzle no la
-- expresa. Red de seguridad al purgar un grupo (data-model de la 002, "Borrado de un grupo").
ALTER TABLE tasks ADD CONSTRAINT tasks_group_fkey
  FOREIGN KEY (group_id, user_id) REFERENCES task_groups(id, user_id)
  ON DELETE SET NULL (group_id);

CREATE TRIGGER trg_tasks_sync
  BEFORE INSERT OR UPDATE ON tasks
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
CREATE TRIGGER trg_task_exceptions_sync
  BEFORE INSERT OR UPDATE ON task_exceptions
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
CREATE TRIGGER trg_task_completions_sync
  BEFORE INSERT OR UPDATE ON task_completions
  FOR EACH ROW EXECUTE FUNCTION sync_touch();
```

`tasks_group_fkey` **no** se declara en `schema.ts` (Drizzle no lo genera ni lo borra: sus
instantáneas comparan con `schema.ts`, no con la BD). Se deja un comentario en `schema.ts`
que apunta a esta migración. El test del esquema comprueba que existe con
`confdeltype = 'n'` y solo `group_id` en `confdelsetcols`.

Reglas de la 002 que siguen igual: ninguna consulta escribe `version`, `server_seq`,
`created_at` ni `updated_at`; toda transacción que escribe llama antes a `lockUserSync`;
nunca `DELETE` salvo en la purga. La purga recorre el registro y no cambia: al purgar una
tarea, sus excepciones y completados se borran por la FK (`ON DELETE CASCADE`) sin marca
propia; los clientes al día los tienen ocultos (su tarea no existe) y uno que resincroniza
no los recibe. Aceptado; la Fase 3 lo revisará si necesita el historial de tareas borradas.

### Ids deterministas (research R1)

```text
NS_TASKILLO = 09e8260a-af3c-48dd-b80b-f6519273c822
exceptionId(taskId, d)  = uuidv5(NS_TASKILLO, "exception:"  + lower(taskId) + ":" + d)   # d = YYYY-MM-DD
completionId(taskId, d) = uuidv5(NS_TASKILLO, "completion:" + lower(taskId) + ":" + d)
```

API: `apps/api/src/sync/ids.ts` (paquete `uuid`, ya instalado). App:
`apps/app/lib/domain/ids.dart` (paquete `uuid`, ya instalado). Los vectores de prueba están
en `packages/contrato/casos/ocurrencias.json` (`uuidV5`) y los comprueban los dos lados.

### Entidad: Tarea (`task`)

| Campo (API) | Tipo | Reglas |
| :--- | :--- | :--- |
| `id` | uuid | UUIDv7 del cliente; inmutable |
| `groupId` | uuid \| null | si no es un grupo vivo del usuario, el servidor guarda `null` (R2) |
| `title` | string | 1–200 tras recortar |
| `notes` | string \| null | 1–2000; vacío → `null` |
| `scheduledDate` | date \| null | `YYYY-MM-DD`; `null` si hay recurrencia |
| `startTime` | string \| null | `HH:MM`; exige fecha o recurrencia |
| `durationMinutes` | integer \| null | 1–1440; exige `startTime` |
| `alarmOffsetMinutes` | integer \| null | 0–1440; exige `startTime` |
| `alarmTime` | string \| null | `HH:MM`; exige no tener `startTime`; nunca con `alarmOffsetMinutes` |
| `recurrenceType` | `DAILY` \| `WEEKLY` \| `MONTHLY` \| null | |
| `recurrenceDays` | integer[] \| null | `DAILY`: `null`; `WEEKLY`: 1..7 (1 = lunes), se ordena y se quitan repetidos; `MONTHLY`: un valor 1..31 |
| `recurrenceStartDate` | date \| null | obligatoria con recurrencia |
| `recurrenceEndDate` | date \| null | ≥ inicio |
| `createdAt`, `updatedAt`, `deletedAt`, `version`, `serverSeq` | | del servidor, como en la 002 |

Política **`tombstone`**. `sameContent` compara todos los campos de entrada (tras normalizar).
`onDeleted`: borra lógicamente sus excepciones vivas (R2).

### Entidad: Excepción (`taskException`)

| Campo (API) | Tipo | Reglas |
| :--- | :--- | :--- |
| `id` | uuid | `exceptionId(taskId, occurrenceDate)` o `rejected` |
| `taskId` | uuid | tarea viva, del usuario y recurrente (si no: `task_gone` / `validation_error`) |
| `occurrenceDate` | date | fecha original |
| `kind` | `SKIP` \| `MOVE` | |
| `newDate`, `newStartTime`, `newDurationMinutes` | date / `HH:MM` / 1–1440, todos \| null | `SKIP`: todos `null`; `MOVE`: al menos uno; duración efectiva exige hora efectiva |

Política **`revive`**. `sameContent`: `kind` y los tres `new*`.

### Entidad: Completado (`taskCompletion`)

| Campo (API) | Tipo | Reglas |
| :--- | :--- | :--- |
| `id` | uuid | `completionId(taskId, occurrenceDate)` o `rejected` |
| `taskId` | uuid | tarea viva y del usuario (si no: `task_gone`) |
| `occurrenceDate` | date | fecha original de la ocurrencia (R5 para las no recurrentes) |
| `completedAt` | date-time | del cliente; el servidor guarda `min(completedAt, now())` |

Política **`revive`**. `sameContent`: `taskId` y `occurrenceDate` (**no** `completedAt`: completar
dos veces la misma ocurrencia es `unchanged` y conserva la primera hora; SC-005).

Transiciones de excepción y completado: *(no existe)* → `upsert` → **viva** → `delete` →
**borrada** → `upsert` (mismo id) → **viva** (`conflict`, se aplica) … → (90 días borrada)
→ **purgada**.

### Ganchos del registro (`src/sync/entities.ts`, research R2)

```ts
interface SyncEntityDef<Row, Input, Db> {
  // ... lo de la 002 ...
  normalize?(tx, userId: string, id: string, input: Input): Promise<Input>;
  validate?(tx, userId: string, id: string, input: Input): Promise<{ code; message } | null>; // + id
  onDeleted?(tx, userId: string, id: string): Promise<void>;
}
```

Orden en `applyUpsert`: parse → `normalize` → `validate` → (fila actual) → `sameContent` →
escribir. En `applyDelete`: tras el `UPDATE ... deleted_at = now()` aplicado, `onDeleted`.
Código nuevo de `rejected`: **`task_gone`**.

## Motor de ocurrencias (research R3)

Entrada: tareas, excepciones y completados **vivos** del usuario (quien llama filtra los
borrados), un rango `[from, to]` de fechas (inclusive) y un modo (`belongs` | `touches`).

```text
para cada tarea T:
  si T no es recurrente:
    si T.scheduledDate es null: no da ocurrencias (va a "Sin fecha", función aparte undated())
    si no: ocurrencia única (occurrenceDate = date = T.scheduledDate);
           done = existe algún completado de T (research R5)
  si T es recurrente:
    desde = (modo touches ? from − 1 : from)
    candidatas = { d en [max(desde, T.start), min(to, T.end ?? to)] : esOcurrencia(T, d) }
               ∪ { e.occurrenceDate : e excepción MOVE de T y esOcurrencia(T, e.occurrenceDate) }
    para cada d en candidatas:
      e = excepción de (T, d)
      si e.kind = SKIP: se descarta
      fecha  = e?.newDate ?? d
      inicio = e?.newStartTime ?? T.startTime
      dur    = inicio == null ? null : (e?.newDurationMinutes ?? T.durationMinutes)
      done   = existe completado de (T, d)
      ocurrencia(taskId, occurrenceDate = d, date = fecha, startTime = inicio,
                 durationMinutes = dur, moved = e != null, done, groupId = T.groupId)
quedarse con:
  belongs: from <= date <= to
  touches: from <= date <= to, o (date = from − 1 y la ocurrencia acaba después de from 00:00)
fin = date + inicio + dur en aritmética de reloj; exclusivo (00:00 + 1440 → día siguiente 00:00)
orden: date; startTime (null al final); taskId; occurrenceDate

esOcurrencia(T, d):
  d en [T.start, T.end ?? ∞] y
  DAILY: siempre · WEEKLY: isoWeekday(d) ∈ T.days ·
  MONTHLY: día(d) = min(T.days[0], últimoDía(mes(d)))
```

Salida (`Occurrence`): `taskId`, `occurrenceDate`, `date`, `startTime`, `durationMinutes`,
`endDate` y `endTime` (o `null` sin duración), `moved`, `done`, `groupId`. Tipos: en TS
fechas `YYYY-MM-DD` y horas `HH:MM` como cadenas con aritmética sobre `Date.UTC`; en Dart
`LocalDate` (año, mes, día) y minutos del día.

### Casos compartidos `packages/contrato/casos/ocurrencias.json`

```json
{
  "version": 1,
  "uuidV5": [
    { "kind": "completion", "taskId": "…", "occurrenceDate": "2026-12-07", "id": "…" }
  ],
  "casos": [
    {
      "nombre": "semanal lunes y jueves 18:00, dos meses",
      "modo": "belongs",
      "rango": { "desde": "2026-12-01", "hasta": "2027-01-31" },
      "tareas": [ { "id": "…", "groupId": null, "scheduledDate": null, "startTime": "18:00",
                    "durationMinutes": 60, "recurrenceType": "WEEKLY", "recurrenceDays": [1, 4],
                    "recurrenceStartDate": "2026-12-01", "recurrenceEndDate": null } ],
      "excepciones": [],
      "completados": [],
      "esperado": [ { "taskId": "…", "occurrenceDate": "2026-12-03", "date": "2026-12-03",
                      "startTime": "18:00", "durationMinutes": 60, "endDate": "2026-12-03",
                      "endTime": "19:00", "moved": false, "done": false } ]
    }
  ]
}
```

Categorías obligatorias (cada una con al menos un caso; la lista completa la escribe T006):

1. Diaria, con y sin fin; inicio en mitad del rango; fin antes del rango (vacío).
2. Semanal: lunes y jueves (SC-003, dos meses), atajo L–V, S–D; inicio en un día que no
   cumple la regla (primera ocurrencia = siguiente día válido).
3. Mensual día 15; día 31 en abril (30), febrero de 2027 (28) y de 2028 (29); días 29 y 30
   en febrero; inicio el día 31 de enero.
4. Cambio de hora en `Europe/Madrid` (28-3-2027 y 31-10-2027): semanal a las 9:00 sigue a
   las 09:00; 01:30 + 120 min acaba a las 03:30 de reloj.
5. Cruce de medianoche: 23:00 + 120 min acaba el día siguiente a las 01:00; en `belongs`
   solo sale el día de inicio; en `touches` con rango del día siguiente también sale;
   00:00 + 1440 no toca el día siguiente; sin duración no cruza.
6. Excepciones: `SKIP` de un lunes (SC-003); `MOVE` de un jueves a las 20:00 (SC-003); `MOVE`
   a otro día dentro y fuera del rango (y desde fuera hacia dentro); `MOVE` a un día con otra
   ocurrencia (salen dos); `MOVE` solo de duración; excepción sobre una fecha que no es
   ocurrencia (se ignora).
7. Completados: hecha la de hoy y pendiente la de mañana; ocurrencia movida y completada
   (el completado usa la fecha original); puntual con completado de otra fecha (hecha);
   "Sin fecha" no sale en el rango.
8. Orden: varias tareas el mismo día con y sin hora.

## Cliente (SQLite con `drift`)

Esquema `drift` 2 → **3** (migración que crea las tablas; test de migración como el de la
002). `kSyncSchemaVersion` 1 → **2**. Sin claves foráneas locales.

### `tasks`, `task_exceptions`, `task_completions` (espejo de filas vivas + locales)

Mismas columnas que la entidad de la API en `snake_case`, con los tipos locales:

| Tipo de la API | Columna local |
| :--- | :--- |
| uuid | TEXT |
| date | TEXT `YYYY-MM-DD` |
| `HH:MM` | INTEGER minutos del día (0–1439) |
| integer[] (`recurrence_days`) | TEXT JSON (`[1,4]`) |
| date-time (`completed_at`) | INTEGER ms UTC |

Más `version`, `server_seq` y `updated_at` nulos hasta que el servidor devuelve la fila, como
`task_groups`. Índices: `tasks (scheduled_date)`, `tasks (recurrence_type)`,
`tasks (group_id)`, `task_exceptions (task_id)`, `task_completions (task_id,
occurrence_date)`. Las filas borradas no se guardan.

### `scheduled_alarms` (solo local, no se sincroniza; research R9)

| Columna | Tipo | Notas |
| :--- | :--- | :--- |
| `notification_id` | INTEGER PK AUTOINCREMENT | id de la notificación del sistema |
| `task_id` | TEXT NOT NULL | |
| `occurrence_date` | TEXT NOT NULL | clave con `task_id` (`UNIQUE`) |
| `fire_at` | INTEGER NOT NULL | ms UTC |
| `title` | TEXT NOT NULL | texto mostrado |
| `body` | TEXT NOT NULL | |
| `fired_at` | INTEGER NULL | escritorio: ya mostrada |

Se vacía (y se cancelan las notificaciones) en `wipeAll()` y cuando `ensureOwner` cambia de
dueño. **No** se vacía por `410` ni por cambio de `kSyncSchemaVersion`: el servicio de
alarmas reconcilia en la siguiente pasada.

### Cola (`sync_outbox`): una regla nueva de compactación

Con entidades `revive` aparece un caso que los grupos no tenían: volver a escribir una fila
que tiene un `delete` pendiente sin enviar.

| Escritura local | Hay `P` | Resultado |
| :--- | :--- | :--- |
| `upsert` | `P.op = delete` | `P` pasa a `op = upsert` con la fila nueva (conserva `base_version` y `change_id`) |

El resto de la tabla de la 002 no cambia (completar y desmarcar sin enviar no sube nada).

> **Sustituida en la 009 (T030, 2026-12-18):** el `delete` pendiente ya no se fusiona; el `upsert` entra
> como entrada nueva detrás de él. Ver `specs/009-timeline-y-fotos/data-model.md` ("Cola") y
> `.claude/informes/009-timeline-y-fotos/decisiones.md`.

### Registro del motor (`lib/sync/sync_entities.dart`)

Adaptadores `TaskAdapter`, `TaskExceptionAdapter` y `TaskCompletionAdapter`, como
`TaskGroupAdapter`. `deleteAllNotPending` en las cuatro tablas en el `410`. El tratamiento
de `rejected` publica además en `SyncRejections` (research R8).

### Escrituras del repositorio (`features/tasks/tasks_repository.dart`)

Todas en **una** transacción local fila(s) + cola, y avisando al motor (`onLocalChange`):

| Acción | Cambios |
| :--- | :--- |
| Crear / editar tarea (o "esta y las siguientes" desde su inicio) | `upsert task` |
| Borrar tarea | `delete taskException` de cada excepción local + `delete task` |
| Completar | `upsert taskCompletion` (id derivado; R5 para no recurrentes) |
| Desmarcar | `delete taskCompletion` (no recurrente: todos los vivos) |
| Saltar / mover "solo esta" | `upsert taskException` (id derivado); volver al original → `delete` |
| Esta y las siguientes desde D | `upsert task` (original con fin D − 1) + `upsert task` (nueva) + `delete taskException` (≥ D, salvo `carryFutureExceptions`) + por cada completado ≥ D: `upsert taskCompletion` (nueva) y `delete taskCompletion` (original) |
| Borrar grupo | por cada tarea viva del grupo: `upsert task` con `groupId = null`, o borrar tarea (fila anterior); después `delete taskGroup` |

## Ciclo de vida de la base local (cambios)

| Momento | Acción nueva |
| :--- | :--- |
| `wipeAll()` (cerrar sesión, otro dueño) | también `tasks`, `task_exceptions`, `task_completions`, `scheduled_alarms` y cancelar todas las notificaciones |
| Cambio de `kSyncSchemaVersion` (1 → 2) | como en la 002: borrar filas sin pendientes de todas las tablas sincronizables, cursor 0 |
