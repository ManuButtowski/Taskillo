# Contrato de la API · 002-grupos-y-sincronizacion

Rutas nuevas bajo `/api/v1`, ambas con `Authorization: Bearer <access>`. Se describen con
Zod en `apps/api/src/routes/sync.ts` y `src/sync/schemas.ts` y se publican en
`packages/contrato/openapi.json` (`pnpm contrato`). Este documento manda sobre la
semántica; el `openapi.json` sobre la forma exacta. Los errores usan el formato común de la
001 (`{"error": {"code", "message"}}`). Diseño en `research.md` R4–R8 y R14.

No hay rutas REST de grupos: los grupos se crean, editan y borran con `push` y se leen con
`pull` (research R1).

## Esquemas

```text
SyncEntity   = "taskGroup"                      # la 003 añade valores
SyncOp       = "upsert" | "delete"
PushStatus   = "applied" | "conflict" | "unchanged" | "duplicate" | "gone" | "rejected"

TaskGroupInput {                                # lo que envía el cliente (fila completa)
  name:      string                             # regla: 1..80 tras recortar espacios
  colorHex:  string                             # regla: ^#[0-9A-Fa-f]{6}$ (se guarda en mayúsculas)
  icon:      string | null                      # regla: ^[a-z0-9_]{1,50}$
  sortOrder: integer                            # regla: >= 0
}

TaskGroupRow {                                  # lo que devuelve el servidor
  id: uuid, name, colorHex, icon, sortOrder,
  createdAt: date-time, updatedAt: date-time, deletedAt: date-time | null,
  version: integer >= 1, serverSeq: integer >= 1
}

PushChange {
  changeId:    uuid                             # UUIDv7 del cliente, único por cambio
  entity:      SyncEntity
  op:          SyncOp
  id:          uuid                             # id de la fila
  baseVersion: integer >= 1 | null              # null = el servidor nunca devolvió esta fila
  taskGroup?:  TaskGroupInput                   # obligatorio si entity=taskGroup y op=upsert;
}                                               # prohibido en cualquier otro caso

PushRequest  { changes: PushChange[1..200] }    # changeId no repetido dentro de la petición

PushResult {
  changeId: uuid
  status:   PushStatus
  taskGroup?: TaskGroupRow | null               # fila final (null = no existe en el servidor)
  error?:   { code: string, message: string }   # solo con status=rejected
}

PushResponse { results: PushResult[] }          # mismo orden y longitud que changes

PullResponse {
  cursor:     integer >= 0                      # serverSeq de la última fila, o since si no hay
  hasMore:    boolean
  taskGroups: TaskGroupRow[]                    # incluye las borradas (deletedAt no nulo)
}                                               # la 003 añade arrays
```

`serverSeq` y `cursor` son `bigint` en la BD y `integer` en JSON (seguro hasta 2^53).

### Dos niveles de validación del `push` (decisión del 2026-11-27)

- **Sobre (la ruta, `422` de todo el lote):** la forma de `PushRequest` y `PushChange`, y de
  `TaskGroupInput` solo **la forma**: cada campo presente y con su tipo JSON (`string`,
  `string | null`, `integer`). Es lo que se publica en el OpenAPI con el nombre
  `TaskGroupInput`, para que `swagger_parser` genere un modelo Dart tipado (principio VIII).
  Las claves desconocidas dentro de `taskGroup` se descartan.
- **Reglas de la fila (el servicio, `rejected`/`validation_error` solo en ese cambio):**
  longitud del nombre tras recortar, patrón del color, patrón del icono y `sortOrder >= 0`.
  Las aplica `push.ts` con el `inputSchema` del registro (`TaskGroupInput` estricto de
  `schemas.ts`), que además normaliza (recorta el nombre y pone el color en mayúsculas).
- Las reglas pueden figurar en el OpenAPI como metadatos de documentación (`pattern`,
  `minLength`, `maxLength`, `minimum`) añadidos con `.openapi({...})`, que **no** validan en
  la ruta; o en la `description` del campo.
- Un tipo JSON equivocado (por ejemplo `name: 5`) o un campo ausente es un fallo de
  programación del cliente (los modelos generados lo impiden) y da `422` del lote.

### Query de `pull`

```text
PullQuery {
  since: integer, 0..2^53-1, por defecto 0      # z.coerce; vacío cuenta como 0
  limit: integer, 1..1000, por defecto 500
}
```

`DEFAULT_PULL_LIMIT` y `MAX_PULL_LIMIT` se definen en `schemas.ts` (junto a
`MAX_PUSH_CHANGES`) y `pull.ts` los importa de allí.

## `POST /sync/push`

Aplica los cambios **en orden**, en una transacción con el cerrojo del usuario y un
`SAVEPOINT` por cambio. La tabla de resultados por situación está en `research.md` R5.

| Respuesta | Cuándo |
| :--- | :--- |
| `200 PushResponse` | siempre que el sobre sea válido, aunque haya cambios `rejected` |
| `401 unauthorized` | sin token o caducado |
| `413 payload_too_large` | cuerpo > 1 MiB |
| `415 unsupported_media_type`, `400 invalid_json` | como en la 001 |
| `422 validation_error` | sobre inválido: 0 o más de 200 cambios, `changeId` repetido, campo de entidad que falta o sobra, uuid mal formado, campo de `taskGroup` ausente o de tipo JSON equivocado |
| `429 rate_limited` | más de 60 peticiones por minuto del mismo usuario (`Retry-After`) |

Los datos inválidos **de una fila** (nombre vacío o de más de 80, color o icono mal formado,
`sortOrder` negativo) no dan `422`: dan
`rejected` con `error.code = "validation_error"` en ese resultado, para que el resto del lote
se aplique. Otros códigos de `rejected`: `id_conflict` (el id pertenece a otra cuenta; no se
revela nada de ella).

Ejemplo:

```json
{"changes":[
  {"changeId":"0193...a1","entity":"taskGroup","op":"upsert","id":"0193...10",
   "baseVersion":null,"taskGroup":{"name":"Gimnasio","colorHex":"#22c55e","icon":"fitness_center","sortOrder":0}},
  {"changeId":"0193...a2","entity":"taskGroup","op":"delete","id":"0193...07","baseVersion":3}
]}
```

```json
{"results":[
  {"changeId":"0193...a1","status":"applied","taskGroup":{"id":"0193...10","name":"Gimnasio","colorHex":"#22C55E","icon":"fitness_center","sortOrder":0,"createdAt":"2026-12-01T10:00:00.000Z","updatedAt":"2026-12-01T10:00:00.000Z","deletedAt":null,"version":1,"serverSeq":120}},
  {"changeId":"0193...a2","status":"applied","taskGroup":{"id":"0193...07","...":"...","deletedAt":"2026-12-01T10:00:00.000Z","version":4,"serverSeq":121}}
]}
```

## `GET /sync/pull?since=<int>&limit=<int>`

- `since`: entero ≥ 0 (por defecto 0). `limit`: 1..1000 (por defecto 500).
- Devuelve las filas del usuario con `serverSeq > since`, de todas las entidades, en orden de
  `serverSeq`, cortadas a `limit`; `hasMore` indica si quedan más. Solo filas del usuario del
  token.
- Actualiza `devices.last_sync_seq` y `last_seen_at` del dispositivo de la sesión (no afecta
  a la respuesta). `last_sync_seq` es el cursor de la **última** página servida a ese
  dispositivo, no un máximo: puede bajar (resincronización desde 0, base restaurada). Se
  escribe si sube o si han pasado 5 minutos desde la última escritura. Es informativo: hoy no
  lo usa ninguna lógica (la purga usa `sync_purge_marks`); quien lo use en el futuro debe
  contar con que baja.
- `ResyncRequiredError` (lanzado por `pullChanges`) se traduce a `410 resync_required` **en
  el manejador de la ruta** (`routes/sync.ts`, `try/catch` con `instanceof`), no en el
  `onError` global; la respuesta `410` se declara en la ruta OpenAPI con el esquema de error
  común.

| Respuesta | Cuándo |
| :--- | :--- |
| `200 PullResponse` | normal |
| `401 unauthorized` | sin token o caducado |
| `410 resync_required` | `since > 0` y el servidor purgó borrados posteriores a `since`, o `since` es mayor que cualquier `serverSeq` emitido (base restaurada). El cliente debe descargar desde `since=0` |
| `422 validation_error` | `since` o `limit` no válidos |
| `429 rate_limited` | más de 120 peticiones por minuto del mismo usuario |

## Códigos de error nuevos

| Código | HTTP | Significado |
| :--- | :--- | :--- |
| `resync_required` | 410 | el cursor ya no sirve; resincronización completa |
| `payload_too_large` | 413 | cuerpo de `push` mayor de 1 MiB |
| `id_conflict` | — (dentro de `PushResult`) | el id de la fila pertenece a otra cuenta |

## Compatibilidad hacia delante (para la 003)

Añadir una entidad añade un valor a `SyncEntity`, un campo opcional a `PushChange` y
`PushResult` y un array a `PullResponse`. Una app antigua ignora los arrays que no conoce
(`additionalProperties` de `swagger_parser`); al actualizarse, `kSyncSchemaVersion` sube y
resincroniza desde 0 (data-model, "Ciclo de vida de la base local").
