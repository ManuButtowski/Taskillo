# Data model · 007 Gamificación personal

Referencias: research R1 a R9. Nombres de columna en inglés; textos en español.

## Servidor (PostgreSQL, migración `0006_*`)

### `TaskCompletion` (tabla `task_completions`, columnas nuevas)

| Campo | Tipo | Regla |
| :--- | :--- | :--- |
| `pointsAwarded` (`points_awarded`) | `SMALLINT NOT NULL DEFAULT 0` | `CHECK (points_awarded IN (0, 1))` (`task_completions_points_chk`). Solo lo escribe `cups_recompute_day`. Borrado ⇒ 0. Nunca viene del cliente. |
| `cupDate` (`cup_date`) | `DATE NOT NULL` | `(completed_at AT TIME ZONE users.timezone)::date` con la zona del perfil al aplicar el alta o el revivir (R2). No cambia mientras la fila está viva. |

Índice nuevo: `idx_task_completions_cup_day ON task_completions (user_id, cup_date) WHERE
deleted_at IS NULL` (recálculo por día).

Invariante (SC-001): para todo `(user_id, cup_date)`,
`Σ points_awarded = min(nº de completados vivos, tope)`, y los que valen 1 son los primeros por
`(completed_at, id)`.

### `StreakGoal` (tabla nueva `streak_goals`, no sincronizable)

| Campo | Tipo | Regla |
| :--- | :--- | :--- |
| `userId` (`user_id`) | `UUID NOT NULL` | FK `users(id) ON DELETE CASCADE` (`streak_goals_user_id_fkey`). |
| `effectiveFrom` (`effective_from`) | `DATE NOT NULL` | Día (zona del perfil) desde el que rige: hoy + 1 al guardarla. |
| `goal` | `SMALLINT NOT NULL` | `CHECK (goal BETWEEN 1 AND 1000)` (`streak_goals_goal_chk`); la API exige además `goal ≤ tope`. |
| `createdAt` (`created_at`) | `TIMESTAMPTZ NOT NULL DEFAULT now()` | |

Clave primaria `(user_id, effective_from)` (`streak_goals_pkey`). Meta de un día `d`: la fila con
mayor `effective_from ≤ d`; sin filas, **1**. No lleva columnas de sincronización: viaja por
`GET /me/gamification` (R4).

### Funciones (migración personalizada, PostgreSQL estándar)

- `cups_recompute_day(p_user uuid, p_day date, p_cap int) RETURNS void`: reparte según R1 y hace
  `UPDATE` solo de las filas cuyo `points_awarded` cambia (cada una pasa por `sync_touch()`).
- `cups_recompute_all(p_cap int) RETURNS void`: llama a la anterior para cada `(user_id, cup_date)`
  distinto. Idempotente.

### Migración de datos (R7), en este orden y en la misma migración

1. `ADD COLUMN cup_date date`; `UPDATE … SET cup_date = (completed_at AT TIME ZONE u.timezone)::date
   FROM users u WHERE u.id = task_completions.user_id`; `ALTER COLUMN cup_date SET NOT NULL`.
2. `ADD COLUMN points_awarded smallint NOT NULL DEFAULT 0` y su `CHECK`; índice.
3. `CREATE TABLE streak_goals`.
4. Funciones y `SELECT cups_recompute_all(20)`.

`schema.ts` describe el estado final (`cupDate` `notNull`); el SQL generado por `pnpm db:generate`
se ajusta a mano para los pasos 1 y 4 (se documenta en la cabecera del fichero, como 0004).

### Purga (R8)

`tasks` solo se purga si no le queda **ningún** completado:
`… AND NOT EXISTS (SELECT 1 FROM task_completions c WHERE c.task_id = tasks.id)` (predicado
`purgeGuard` del registro de entidades). El resto de la purga no cambia.

### Configuración

`DAILY_CUP_CAP`: entero 1..1000, por defecto 20 (`apps/api/src/config.ts`, `.env.example`).

## App (drift, `schemaVersion` 5; `kSyncSchemaVersion` 4)

### `LocalTaskCompletion` (tabla `task_completions`, columnas nuevas)

| Campo | Tipo | Regla |
| :--- | :--- | :--- |
| `pointsAwarded` | `INTEGER NULL` | Valor del servidor (0 o 1). `NULL` = **provisional** (aún sin confirmar). |
| `cupDate` | `TEXT NULL` (`YYYY-MM-DD`) | Del servidor; en un completado local, el provisional calculado con la zona del perfil en caché. `NULL` solo en filas anteriores a la migración hasta que llega el `pull`. |

Índice nuevo `idx_task_completions_cup_date (cup_date)`. Migración `from < 5`: `addColumn` de las
dos y `createIndex`. Como `kSyncSchemaVersion` sube, `ensureOwner` borra las filas sin cambios
pendientes y el `pull` las vuelve a bajar con los valores del servidor.

### `GamificationSettings` (copia local en `SharedPreferences`, clave `gamificacion`)

`{ dailyCupCap: int, streakGoals: [{ effectiveFrom: 'YYYY-MM-DD', goal: int }] }`, el cuerpo de
`GET /me/gamification`. Sin copia: tope 20 y sin historial (meta 1). Se borra al cerrar sesión,
con el perfil.

## Tipos de dominio (Dart puro, `apps/app/lib/domain/cups/`)

- `CupRow { id, completedAtMs, deleted }` → `allocateCups(rows, cap) → Map<id, 0|1>` (R1).
- `localCupDate(instantUtc, zonaIana) → LocalDate` (R2).
- `goalFor(day, List<StreakGoalPeriod>) → int` y
  `computeStreak(Map<LocalDate, int> totals, goals, LocalDate today) → (current, longest)` (R3).

## Estado de una copa en la interfaz

| Estado | Condición | Se ve |
| :--- | :--- | :--- |
| Confirmada | `pointsAwarded = 1` | Trofeo relleno |
| Sin copa (tope) | `pointsAwarded = 0` en una fila viva | Nada en la fila; "Sin copa: tope diario alcanzado" en la ficha |
| Provisional | `pointsAwarded = NULL` | Trofeo de contorno, "pendiente de confirmar"; vale lo que diga `allocateCups` para su día |
