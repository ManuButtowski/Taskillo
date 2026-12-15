# Contrato · 007 Gamificación personal

Cambios del OpenAPI (`packages/contrato/openapi.json`, generado con `pnpm contrato` desde los
esquemas Zod). Todos exigen Bearer y filtran por el `user_id` del token. Lo decide el Director
(principio VIII); Desarrollo no añade campos ni rutas fuera de esto.

## 1. `TaskCompletionRow` (push y pull)

Dos campos nuevos, **obligatorios**:

```jsonc
{
  "id": "…", "taskId": "…", "occurrenceDate": "2026-12-15",
  "completedAt": "2026-12-15T22:59:00.000Z",
  "pointsAwarded": 1,          // entero 0 o 1; lo decide el servidor (R1)
  "cupDate": "2026-12-15",     // día de copas en la zona del perfil al completar (R2)
  "createdAt": "…", "updatedAt": "…", "deletedAt": null, "version": 3, "serverSeq": 812
}
```

- Zod: `pointsAwarded: z.number().int().min(0).max(1)`, `cupDate: z.string()` con el patrón de
  fecha (`DATE_PATTERN`).
- `TaskCompletionInput` (`completedAt`, `occurrenceDate`, `taskId`) **no cambia**. Un
  `pointsAwarded` o `cupDate` en la entrada se descarta (Zod no conserva campos desconocidos): el
  servidor nunca lo usa.
- El `PushResult` de un completado lleva la fila **después** de recalcular el día.
- Otros completados del mismo día cuya copa cambie llegan por el `pull` (nuevo `serverSeq`), no
  en el `PushResult`.

## 2. `GET /me/gamification`

Tag `Gamificación`. `200`:

```json
{
  "dailyCupCap": 20,
  "streakGoals": [
    { "effectiveFrom": "2026-12-16", "goal": 3 }
  ]
}
```

- `streakGoals` en orden ascendente de `effectiveFrom`; vacío = meta 1 desde siempre.
- `401` sin Bearer o con cuenta borrada.
- Esquemas: `Gamification`, `StreakGoalPeriod`.

## 3. `PUT /me/gamification/streak-goal`

Cuerpo `UpdateStreakGoalRequest`: `{ "goal": 3 }`.

- Guarda la meta con `effectiveFrom = hoy + 1` (hoy en `users.timezone`, reloj del servidor) con
  `INSERT … ON CONFLICT (user_id, effective_from) DO UPDATE`.
- `200` con el mismo cuerpo que el `GET` (historial completo tras el cambio).
- `422 validation_error` si `goal` no es entero entre 1 y `dailyCupCap`, o hay campos de más.
- `401` sin Bearer.
- No cambia la meta de hoy ni de días pasados.

## 4. Sin cambios

- `POST /sync/push`, `GET /sync/pull`: misma forma salvo §1. Sin entidades nuevas.
- Aviso FCM de la 006: igual (sin contenido).
- Instantánea del widget (`specs/006-widget-y-notificacion/contracts/widget-snapshot.md`): igual.

## 5. App

- `dart run swagger_parser` tras `pnpm contrato`; nunca se editan a mano los modelos.
- `kSyncSchemaVersion` 3 → 4 (`apps/app/lib/data/local/local_session.dart`).
- Orden de despliegue: API antes que la app.
