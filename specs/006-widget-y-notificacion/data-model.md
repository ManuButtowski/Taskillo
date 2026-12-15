# Data model: Widget y notificación persistente (Android)

**Spec**: [spec.md](spec.md) · **Research**: [research.md](research.md)

Cambia el esquema de PostgreSQL (migración 0005), el de drift (versión 4) y
`kSyncSchemaVersion` (3). Nada más se guarda en el servidor.

## PostgreSQL · migración 0005

Se genera con `pnpm db:generate` tras cambiar `apps/api/src/db/schema.ts` (nunca
`drizzle-kit push`). SQL de referencia:

```sql
-- Dispositivo: destino de avisos del móvil (FR-008, FR-010)
ALTER TABLE devices ADD COLUMN fcm_token TEXT;
ALTER TABLE devices ADD CONSTRAINT devices_fcm_token_key UNIQUE (fcm_token);
ALTER TABLE devices ADD CONSTRAINT devices_fcm_token_chk CHECK (
  fcm_token IS NULL
  -- la longitud va aparte: PostgreSQL rechaza repeticiones como {1,4096}
  OR (platform = 'android' AND fcm_token ~ '^[A-Za-z0-9_:-]+$' AND char_length(fcm_token) <= 4096)
);

-- Grupo: visible en widget y notificación (FR-007)
ALTER TABLE task_groups ADD COLUMN is_visible_in_widget BOOLEAN NOT NULL DEFAULT TRUE;
```

### Device.fcmToken (`devices.fcm_token`)

- `TEXT`, nulo por defecto. Solo dispositivos `android` (`CHECK`). Único entre **todas** las filas
  (un token es de una instalación).
- Formato: `^[A-Za-z0-9_:-]{1,4096}$` es el patrón de **Zod**. El `CHECK` real (`0005_widget_push.sql`) separa el patrón (`~ '^[A-Za-z0-9_:-]+$'`) y la longitud (`char_length(fcm_token) <= 4096`), porque PostgreSQL rechaza repeticiones como `{1,4096}`.
- Lo escribe solo `PUT /me/push-token` (dispositivo de la familia del token de acceso con sesión
  viva) y lo borra `DELETE /me/push-token`, el envío cuando FCM responde que el token ya no vale, o
  el `PUT` de otro dispositivo con el mismo token (se le pone `NULL`).
- Desaparece con la fila al cerrar sesión (`deleteDeviceByFamily`) o al quitar el dispositivo
  (`deleteDevice`), en cascada al borrar la cuenta.
- `devices` **no** es sincronizable: no tiene `server_seq` ni disparador, y el token **nunca** sale
  en ninguna respuesta (ni en `GET /me/sessions`).

### TaskGroup.isVisibleInWidget (`task_groups.is_visible_in_widget`)

- `BOOLEAN NOT NULL DEFAULT TRUE`. Sincronizable (la fila ya tiene el disparador `sync_touch()`).
- Entrada (`TaskGroupInput.isVisibleInWidget`): opcional y admite `null`; ausente o `null` =
  conservar el valor guardado (en un alta, `TRUE`). Ver research R14.
- Salida (`TaskGroupRow.isVisibleInWidget`): siempre presente.
- No cambia nada de lo que se ve en la app (FR-007): solo lo leen la instantánea del widget y la
  notificación.

### Consulta de destinos de aviso (`selectPushTargets`)

```sql
SELECT DISTINCT d.id, d.fcm_token
FROM devices d
JOIN sessions s ON s.device_id = d.id AND s.user_id = d.user_id
WHERE d.user_id = $userId               -- siempre el del token (principio II)
  AND d.fcm_token IS NOT NULL
  AND s.rotated_at IS NULL AND s.revoked_at IS NULL AND s.expires_at > now()
  AND s.family_id <> $emitterFamilyId;  -- no se avisa al que hizo el cambio
```

## SQLite local (drift) · versión 4 del esquema

`apps/app/lib/data/local/database.dart`, `schemaVersion` 3 → 4. Migración `from < 4`:
`addColumn(taskGroups, taskGroups.isVisibleInWidget)` y `createTable(crossIsolateLeases)`. Tras
cambiarlo: `dart run build_runner build` (la CI comprueba que el `.g.dart` está al día).

### LocalTaskGroup.isVisibleInWidget (`task_groups.is_visible_in_widget`)

- `BoolColumn`, `withDefault(const Constant(true))`.
- Lo rellena el pull (`TaskGroupRow.isVisibleInWidget`) y el formulario de grupo; el adaptador de
  sincronización de grupos lo envía siempre en el `TaskGroupInput`.

### CrossIsolateLease (`cross_isolate_leases`, solo local)

| Columna | Tipo | Notas |
| :--- | :--- | :--- |
| `name` | `TEXT` PK | `refresh`, `sync` o `today` |
| `holder` | `TEXT` nulo | id aleatorio de quien la tiene (UUID v4 por adquisición) |
| `expires_at` | `INTEGER` nulo | ms desde época; caducada = libre |

- No se sincroniza ni se vacía al cerrar sesión (no tiene datos del usuario).
- Reglas de adquisición, espera, renovación y orden: research R4.

### kSyncSchemaVersion

`apps/app/lib/data/local/local_session.dart`: 2 → 3. Las filas sin cambios pendientes se borran y
se vuelven a descargar desde el cursor 0 (mecanismo existente de `LocalSession.ensureOwner`).

## Preferencias compartidas con Kotlin

No son tablas, pero forman parte del modelo; formato completo en
[contracts/widget-snapshot.md](contracts/widget-snapshot.md).

| Dónde | Clave | Escribe | Lee |
| :--- | :--- | :--- | :--- |
| `HomeWidgetPreferences` (`home_widget`) | `today_snapshot` (JSON) | Dart (`TodayPublisher`) | Kotlin |
| `HomeWidgetPreferences` | `notification_enabled` (bool) | Dart (Perfil) | Kotlin |
| `taskillo_today_state` (Kotlin) | ocultas `taskId|occurrenceDate` → ms | Kotlin | Kotlin |
| `SharedPreferences` de Flutter | `push_token_registrado` (`token` + `deviceId`) | Dart (`PushRegistration`) | Dart |

## Estados

**Instantánea** (`state`): `signedIn` ↔ `signedOut`. Pasa a `signedOut` al cerrar sesión, al
perderla (también en segundo plano) o si `sync_state.owner_user_id` no coincide con el perfil.
Con `signedOut` no viaja ninguna tarea.

**Elemento oculto en Kotlin**: tocado → oculto → olvidado (cuando la instantánea ya no lo trae, a
la hora o con `signedOut`). Ver research R6.

**Ajuste de notificación**: desactivado (inicial) → activado (con permiso concedido) → desactivado.
Si el permiso se deniega, vuelve a desactivado.
