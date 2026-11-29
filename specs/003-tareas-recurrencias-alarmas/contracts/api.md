# Contrato de la API · 003-tareas-recurrencias-alarmas

Cambios **aditivos** sobre el contrato de la 002
(`specs/002-grupos-y-sincronizacion/contracts/api.md`), que sigue mandando en todo lo que no
se diga aquí. El protocolo de `push`/`pull` no cambia (FR-013): mismas rutas, estados,
límites y códigos de error; solo se añaden entidades. Este documento manda sobre la
semántica; `packages/contrato/openapi.json` (`pnpm contrato`) sobre la forma exacta. Cambio
de contrato decidido por el Director (principio VIII).

## Esquemas nuevos o ampliados

```text
SyncEntity = "taskGroup" | "task" | "taskException" | "taskCompletion"

RecurrenceType = "DAILY" | "WEEKLY" | "MONTHLY"
ExceptionKind  = "SKIP" | "MOVE"

TaskInput {
  groupId:             uuid | null
  title:               string               # regla: 1..200 tras recortar
  notes:               string | null        # regla: <= 2000; "" -> null
  scheduledDate:       date | null          # YYYY-MM-DD
  startTime:           string | null        # regla: ^([01]\d|2[0-3]):[0-5]\d$
  durationMinutes:     integer | null       # regla: 1..1440, exige startTime
  alarmOffsetMinutes:  integer | null       # regla: 0..1440, exige startTime
  alarmTime:           string | null        # regla: HH:MM, exige startTime = null
  recurrenceType:      RecurrenceType | null
  recurrenceDays:      integer[] | null     # WEEKLY 1..7 (1 = lunes); MONTHLY [1..31] (uno)
  recurrenceStartDate: date | null
  recurrenceEndDate:   date | null
}
TaskRow = TaskInput + { id, createdAt, updatedAt, deletedAt, version, serverSeq }

TaskExceptionInput {
  taskId:             uuid
  occurrenceDate:     date
  kind:               ExceptionKind
  newDate:            date | null
  newStartTime:       string | null         # HH:MM
  newDurationMinutes: integer | null        # 1..1440
}
TaskExceptionRow = TaskExceptionInput + { id, createdAt, updatedAt, deletedAt, version, serverSeq }

TaskCompletionInput {
  taskId:         uuid
  occurrenceDate: date
  completedAt:    date-time                 # el servidor guarda min(completedAt, now())
}
TaskCompletionRow = TaskCompletionInput + { id, createdAt, updatedAt, deletedAt, version, serverSeq }

PushChange  += task?: TaskInput, taskException?: TaskExceptionInput, taskCompletion?: TaskCompletionInput
               # exactamente el campo de su entidad con op=upsert; ninguno con op=delete
PushResult  += task?: TaskRow | null, taskException?: TaskExceptionRow | null,
               taskCompletion?: TaskCompletionRow | null
PullResponse += tasks: TaskRow[], taskExceptions: TaskExceptionRow[], taskCompletions: TaskCompletionRow[]
```

**Dos niveles de validación** (igual que la 002): la ruta valida el sobre y la **forma** de
cada `*Input` (campos presentes y tipos JSON; publicado en el OpenAPI con su nombre para que
`swagger_parser` genere modelos Dart); las reglas de la fila (longitudes, patrones, rangos,
combinaciones, id derivado, referencias) las aplica `push.ts` con el esquema estricto del
registro y dan `rejected` solo en ese cambio. Los `enum` (`RecurrenceType`, `ExceptionKind`)
sí forman parte de la forma.

## Reglas por entidad en `POST /sync/push`

| Situación | Resultado |
| :--- | :--- |
| `task` con `groupId` que no es un grupo vivo del usuario | se guarda con `groupId = null`; estado normal (`applied`/`conflict`/`unchanged`) y la fila devuelta lo muestra |
| `delete` de `taskGroup` aplicado | además, las tareas vivas del grupo pasan a `groupId = null` (llegan en el `pull`) |
| `delete` de `task` aplicado | además, sus excepciones vivas se borran (llegan en el `pull`); sus completados no cambian |
| `taskException`/`taskCompletion` con `id` distinto del derivado (research R1) | `rejected` / `validation_error` |
| `taskException`/`taskCompletion` cuya tarea no existe, es de otra cuenta o está borrada | `rejected` / **`task_gone`** (mismo código en los tres casos: no revela nada) |
| `taskException` sobre una tarea no recurrente | `rejected` / `validation_error` |
| `upsert` de `taskException`/`taskCompletion` sobre una fila borrada | se revive (`conflict`, se aplica): política `revive` |
| `upsert` de `taskCompletion` idéntico en `taskId` y `occurrenceDate` a uno vivo | `unchanged` (no cambia `completedAt`) |
| `upsert` de `task` sobre una tarea borrada | `gone` (política `tombstone`, como los grupos) |

Ejemplo de `push` (completar la ocurrencia del lunes 7 y mover el jueves 10):

```json
{"changes":[
  {"changeId":"0193...b1","entity":"taskCompletion","op":"upsert","id":"<completionId(T,2026-12-07)>",
   "baseVersion":null,"taskCompletion":{"taskId":"0193...20","occurrenceDate":"2026-12-07","completedAt":"2026-12-07T17:10:00.000Z"}},
  {"changeId":"0193...b2","entity":"taskException","op":"upsert","id":"<exceptionId(T,2026-12-10)>",
   "baseVersion":null,"taskException":{"taskId":"0193...20","occurrenceDate":"2026-12-10","kind":"MOVE",
   "newDate":null,"newStartTime":"20:00","newDurationMinutes":null}}
]}
```

## Código de error nuevo

| Código | HTTP | Significado |
| :--- | :--- | :--- |
| `task_gone` | — (dentro de `PushResult`, `rejected`) | la tarea de la excepción o del completado no existe para este usuario o está borrada |

## `PATCH /me` (ampliado; research R10)

```text
UpdateMeRequest {
  displayName?: string     # 1..100 tras recortar (como hoy)
  timezone?:    string     # identificador IANA; se guarda canónico (misma validación que el registro)
}                          # al menos uno de los dos; si no, 422
```

| Respuesta | Cuándo |
| :--- | :--- |
| `200 UserResponse` | como hoy, con la zona nueva |
| `422 validation_error` | cuerpo vacío, nombre no válido o zona que no es un identificador IANA válido |

`displayName` pasa de obligatorio a opcional: la app actual siempre lo envía al cambiar el
nombre, así que el cambio es compatible.

## Compatibilidad

Una app de la 002 ignora los arrays y campos nuevos; al actualizarse a la 003,
`kSyncSchemaVersion` sube a 2 y resincroniza desde 0 conservando lo pendiente. Los límites de
la 002 (≤ 200 cambios, ≤ 1 MiB, 60 `push` y 120 `pull` por minuto) no cambian; el cliente
sigue enviando lotes de 100 y `notes` ≤ 2000 mantiene un lote por debajo de 1 MiB.
