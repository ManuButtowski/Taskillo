# Data model: Social y privacidad (spec 008)

Decisiones en [research.md](research.md) (R0 a R15). Nombres de restricciones e índices explícitos,
como en las specs anteriores, para poder comprobarlos en los tests.

## Servidor: migración `0007_social`

Generada con `pnpm db:generate --name social` y ajustada a mano (como la 0004 y la 0006). Nunca
`drizzle-kit push`. Orden:

### 1. `users` (R1, R5)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `social_enabled` | `BOOLEAN NOT NULL DEFAULT FALSE` | FR-007. Apagado: invisible para todos |
| `share_schedule` | `BOOLEAN NOT NULL DEFAULT FALSE` | FR-008. Solo actúa con `social_enabled` |

Sin índices nuevos: la búsqueda usa `users_username_key` (CITEXT único).

### 2. `task_groups` (R5)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `is_visible_to_friends` | `BOOLEAN NOT NULL DEFAULT FALSE` | Solo lo cambia `PATCH /groups/{id}/privacy` |
| `private_schedule_mode` | `VARCHAR(6) NOT NULL DEFAULT 'BUSY'` | `task_groups_private_mode_chk`: `IN ('BUSY','HIDDEN')` |

`ADD COLUMN ... DEFAULT` no dispara `sync_touch()`: las filas existentes no cambian de `server_seq`
(la app vuelve a bajar todo por `kSyncSchemaVersion`, R15).

### 3. `task_completions.received_on` (R4, FR-019)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `received_on` | `DATE NOT NULL` | Día (zona del perfil al aplicar) en que el servidor aplicó el alta o el revivir. Lo escribe solo `normalize`; nunca viene del cliente ni sale en el `pull` |

Pasos: añadir nula → `ALTER TABLE task_completions DISABLE TRIGGER trg_task_completions_sync` →
`UPDATE ... SET received_on = GREATEST((created_at AT TIME ZONE u.timezone)::date, cup_date) FROM
users u ...` → `ENABLE TRIGGER` → `SET NOT NULL`. El relleno no cambia `version` ni `server_seq`
(test). Si el nombre del disparador fuera otro, usar el que fija la 0004.

Regla de ranking: una copa cuenta para amigos si `deleted_at IS NULL AND points_awarded = 1 AND
received_on - cup_date <= RANKING_LATE_DAYS`.

### 4. `friendships` (R1)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `id` | `UUID PRIMARY KEY` | UUIDv7 de la API |
| `requester_id` | `UUID NOT NULL` | FK `friendships_requester_fkey` → `users(id) ON DELETE CASCADE` |
| `addressee_id` | `UUID NOT NULL` | FK `friendships_addressee_fkey` → `users(id) ON DELETE CASCADE` |
| `status` | `VARCHAR(10) NOT NULL` | `friendships_status_chk`: `IN ('pending','accepted','declined')` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | Fecha de la solicitud ("sentAt") |
| `updated_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | Última transición |
| `accepted_at` | `TIMESTAMPTZ` | `friendships_accepted_chk`: `(status = 'accepted') = (accepted_at IS NOT NULL)` |

- `friendships_not_self_chk`: `requester_id <> addressee_id`.
- `uq_friendships_pair`: índice único sobre `(LEAST(requester_id, addressee_id),
  GREATEST(requester_id, addressee_id))` (una relación por pareja).
- `idx_friendships_requester (requester_id, status)` e `idx_friendships_addressee (addressee_id,
  status)`: listas, miembros del ranking y comprobaciones de acceso.
- No es sincronizable (sin `server_seq` ni borrado lógico): eliminar es `DELETE`.

Transiciones: tabla de R1. Toda escritura toma antes `pg_advisory_xact_lock(2008,
hashtext(<menor id> || <mayor id>))`.

### 5. `user_blocks` (R1)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `blocker_id` | `UUID NOT NULL` | FK `user_blocks_blocker_fkey` → `users ON DELETE CASCADE` |
| `blocked_id` | `UUID NOT NULL` | FK `user_blocks_blocked_fkey` → `users ON DELETE CASCADE` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

- `user_blocks_pkey PRIMARY KEY (blocker_id, blocked_id)`; `user_blocks_not_self_chk`.
- `idx_user_blocks_blocked (blocked_id)`: "¿me ha bloqueado?".
- Solo se puede bloquear a quien tiene una fila de `friendships` con V (amigo o solicitud en
  cualquier sentido); con otro id, `POST /blocks` responde 204 sin hacer nada (no sirve para
  sondear ni para leer el nombre de cualquiera, R2).

### 6. `friend_invites` (R7)

| Columna | Tipo | Regla |
| :--- | :--- | :--- |
| `id` | `UUID PRIMARY KEY` | UUIDv7 de la API |
| `inviter_id` | `UUID NOT NULL` | FK `friend_invites_inviter_fkey` → `users ON DELETE CASCADE` |
| `token_hash` | `TEXT NOT NULL` | `friend_invites_token_hash_key` único; `friend_invites_token_hash_chk`: `~ '^[0-9a-f]{64}$'` |
| `expires_at` | `TIMESTAMPTZ NOT NULL` | `created_at + 7 días`; `friend_invites_expires_chk`: `expires_at > created_at` |
| `revoked_at` | `TIMESTAMPTZ` | |
| `used_at` | `TIMESTAMPTZ` | Uso único |
| `used_by` | `UUID` | FK `friend_invites_used_by_fkey` → `users ON DELETE SET NULL`; `friend_invites_used_chk`: `used_by IS NULL OR used_at IS NOT NULL` |
| `created_at` | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

- Activa = `revoked_at IS NULL AND used_at IS NULL AND expires_at > now()`. Máximo 5 activas por
  usuario (comprobado dentro de una transacción con el cerrojo del usuario).
- `idx_friend_invites_inviter (inviter_id) WHERE revoked_at IS NULL AND used_at IS NULL`.
- Purga diaria (`maintenance.ts`): borra las caducadas, revocadas o usadas hace más de 30 días.

### Índices que no cambian

El ranking usa `idx_task_completions_cup_day (user_id, cup_date) WHERE deleted_at IS NULL` de la
0006. Si el banco de T016 no llega al presupuesto, el Director decide una versión con `INCLUDE
(points_awarded, received_on)` (R4).

### `schema.ts`

`socialEnabled`, `shareSchedule` en `users`; `isVisibleToFriends`, `privateScheduleMode` en
`taskGroups` (y retirar "sin columnas de privacidad" del comentario); `receivedOn` en
`taskCompletions`; tablas `friendships`, `userBlocks`, `friendInvites`. Constantes
`PRIVATE_SCHEDULE_MODES = ['BUSY','HIDDEN']` y `FRIENDSHIP_STATUSES`.

### Configuración (`config.ts` y `.env.example`)

| Variable | Valor | Uso |
| :--- | :--- | :--- |
| `RANKING_LATE_DAYS` | entero 0..60, por defecto 7 | FR-019 |
| `ANDROID_APP_LINK_SHA256` | opcional; huellas SHA-256 del certificado de la app separadas por comas | `/.well-known/assetlinks.json`; sin ella, 404 |

## Servidor: tipos de salida (no son filas)

Tipos propios de `apps/api/src/social/schemas.ts`, nunca derivados de las filas de la base ni de
los DTO del propietario. Forma exacta en `contracts/api.md`.

| Tipo | Campos | Nunca lleva |
| :--- | :--- | :--- |
| `SocialUser` | `username`, `displayName`, `relation` | id, correo, zona, ajustes |
| `Friend` | `userId`, `username`, `displayName`, `sharesSchedule` | correo, zona, `share_schedule` crudo |
| `IncomingRequest` | `userId`, `username`, `displayName`, `sentAt` | estado interno |
| `OutgoingRequest` | `userId`, `username`, `sentAt` | si está `pending` o `declined`, nombre visible |
| `FriendScheduleItem` | ver R3 | `taskId`, `groupId`, `notes`, `done`, zona, ids reales |
| `RankingEntry` | `userId`, `username`, `displayName`, `isMe`, `position`, `cups`, `currentStreak` | racha máxima, desglose |
| `FriendCups` | `period`, `from`, `to`, `total`, `groups[] {name, colorHex, cups}`, `others` | id de grupo, grupos no visibles |

### Clasificación de una tarea (R3, `privacidad.json` → `clasificacion`)

| Grupo de la tarea | Resultado |
| :--- | :--- |
| Vivo y `is_visible_to_friends` | `visible` |
| Vivo, no visible, `BUSY` | `busy` |
| Vivo, no visible, `HIDDEN` | `hidden` (no se envía) |
| Sin grupo, o grupo borrado | `busy` |

### Acceso (R2, `privacidad.json` → `acceso`)

Entrada de `decideAccess(route, facts)`:
`{ viewerSocial, targetExists, isSelf, targetSocial, targetShare, friendship: none | pending_out |
pending_in | declined_out | declined_in | accepted, blockedByTarget, blockedByViewer }`.
Salida: `ok | not_found | social_disabled | self | blocked_by_you`. Rutas: `lookup`, `request`,
`invite`, `schedule`, `cups`, `accept`. Orden de comprobaciones en R2.

## App

### Base local drift v6 (R15)

`TaskGroups`: `isVisibleToFriends` (`BOOLEAN NOT NULL DEFAULT FALSE`) y `privateScheduleMode`
(`TEXT NOT NULL DEFAULT 'BUSY'`). Migración `from < 6` dentro de la transacción que relee
`user_version` (guardia de `reglas-de-errores.md`, spec 006). `kSyncSchemaVersion = 5`: al cambiar,
`ensureOwner` reinicia el cursor y el siguiente `pull` baja todo desde 0 (las filas se
sobrescriben; la cola no se toca).

`TaskGroupAdapter` (`apps/app/lib/sync/sync_entities.dart`) guarda los dos campos del `pull`; el
payload del `push` del grupo **no** los lleva (guardia). Un cambio de privacidad confirmado por
`PATCH /groups/{id}/privacy` escribe en local la `TaskGroupRow` devuelta, como un resultado de
`push`.

### Perfil

`User` (generado) gana `socialEnabled` y `shareSchedule`; la copia del perfil
(`ProfileCache`) los guarda. Cambiarlos: `PATCH /me` y escribir la respuesta en la copia.

### Copia social (R6)

`SharedPreferences`, clave `social_cache`:

```json
{
  "version": 1,
  "ownerUserId": "uuid",
  "friends": { "savedAt": "ISO", "data": { "friends": [], "incoming": [], "outgoing": [] } },
  "rankings": {
    "week": { "savedAt": "ISO", "from": "YYYY-MM-DD", "to": "YYYY-MM-DD", "data": {} }
  }
}
```

- Solo el periodo **actual** de cada tipo; nunca cuadrantes ni desgloses.
- Caduca a los 7 días (se descarta al leer).
- Se borra al cerrar sesión, al perder la sesión (app y segundo plano), al apagar lo social y si
  `ownerUserId` no coincide con la sesión.

### Token de invitación pendiente

En memoria (no en disco): se guarda al abrir `/invitacion` sin sesión y se consume una vez tras
iniciar sesión. `parseInviteToken(String)` (Dart puro) acepta el enlace completo o el token suelto
(`^[A-Za-z0-9_-]{43}$`) y devuelve `null` con cualquier otra cosa.
