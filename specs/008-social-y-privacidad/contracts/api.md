# Contrato de la API: Social y privacidad (spec 008)

Fuente del OpenAPI: los esquemas Zod de `apps/api/src/` (`pnpm contrato` →
`packages/contrato/openapi.json` → `dart run swagger_parser`). Todo bajo `/api/v1`, con Bearer.
Decisiones en [research.md](../research.md).

## 0. Reglas comunes de las rutas sociales

- **Autorización.** `requireAuth` + `requireLiveSession` (R11): la familia de sesión del token debe
  seguir viva; si no, `401 unauthorized` como un token caducado.
- **`403 social_disabled`** ("Activa lo social para usar esta función.") si quien llama tiene lo
  social apagado, en todas las rutas de este documento salvo: `GET /friends`, `DELETE
  /friends/{userId}`, `POST .../decline`, bloqueos, `GET`/`DELETE /invites` y las de §1 y §2.
- **404 uniforme** (R2): cuerpo exacto `{"error":{"code":"not_found","message":"No encontrado."}}`,
  siempre por `socialNotFound(c)`, con suelo de tiempo. Nunca otro texto ni otro código para "no
  existe" o "sin permiso".
- **Respuesta estricta**: toda respuesta 200 con datos de otra persona se valida con su esquema
  `.strict()` antes de enviarse (`respondStrict`); un campo de más es un 500.
- **Fechas** `YYYY-MM-DD` entre 2000-01-01 y 2100-12-31 (como el resto del contrato); `422
  validation_error` si no.
- **429 rate_limited** con `Retry-After` según R10, antes de consultar nada.
- Tag OpenAPI: `Social` (§3 a §6), `Perfil` (§1), `Grupos` (§2).

## 1. Perfil: ajustes de privacidad (FR-007, FR-008)

`User` gana dos campos (solo los ve el propio usuario):

```json
{ "id": "…", "email": "…", "username": "ana", "displayName": "Ana", "timezone": "Europe/Madrid",
  "socialEnabled": false, "shareSchedule": false }
```

`PATCH /me` (`UpdateMeRequest`) acepta además `socialEnabled?: boolean` y `shareSchedule?:
boolean`. Debe venir al menos un campo de los cuatro. `shareSchedule` se guarda aunque lo social
esté apagado (son ajustes independientes); solo actúa con los dos encendidos. Rige en la siguiente
consulta de cualquier amigo.

## 2. Grupos: privacidad (R5)

`TaskGroupRow` (pull y resultados de push) gana:

| Campo | Tipo |
| :--- | :--- |
| `isVisibleToFriends` | `boolean` |
| `privateScheduleMode` | `"BUSY" \| "HIDDEN"` |

`TaskGroupInput` (push) **no** cambia: si un cliente manda esos campos, se ignoran.

### `PATCH /groups/{groupId}/privacy`

```json
{ "isVisibleToFriends": true }
{ "privateScheduleMode": "HIDDEN" }
```

`GroupPrivacyRequest`: al menos uno de los dos. Respuestas:

- `200 { "taskGroup": TaskGroupRow }`: aplicado con el cerrojo de sincronización del usuario y
  `sync_touch()`; avisa a los demás dispositivos (`syncNotifier`). Si no cambia nada, 200 con la
  fila sin tocar.
- `404 not_found`: el grupo no existe, está borrado o es de otra cuenta (mismo cuerpo).
- `422 validation_error`, `401`, `429`.

No exige lo social encendido (se puede preparar la privacidad antes de activarlo).

## 3. Buscar y amigos (US1, FR-001 a FR-006)

### `POST /social/lookup`

`{ "username": "ana" }` (texto; se recorta y pasa a minúsculas; formato `^[a-z0-9_]{3,30}$`).

- `200 { "user": SocialUser }`:

  ```json
  { "username": "ana", "displayName": "Ana", "relation": "none" }
  ```

  `relation`: `none | friend | outgoing | incoming | blocked_by_you`.
- `404` uniforme: no existe, lo social apagado, o me ha bloqueado.
- `422 self` ("Ese nombre es el tuyo."), `422 validation_error`, `403 social_disabled`, `429`
  (`socialLookup`).

### `GET /friends`

```json
{
  "friends":  [ { "userId": "…", "username": "ana", "displayName": "Ana", "sharesSchedule": true } ],
  "incoming": [ { "userId": "…", "username": "bea", "displayName": "Bea", "sentAt": "ISO" } ],
  "outgoing": [ { "userId": "…", "username": "carla", "sentAt": "ISO" } ]
}
```

- `friends`: amistades `accepted` con el otro con lo social encendido; `sharesSchedule` = el otro
  tiene `social_enabled AND share_schedule`. Ordenados por `username`.
- `incoming`: `pending` de otros hacia mí, con el emisor con lo social encendido.
- `outgoing`: mis solicitudes `pending` **o** `declined` (indistinguibles), solo con `username`.
- Con lo social apagado responde igual (mi propia información); la app muestra la lista sin acceso.

### `POST /friends/requests`

`{ "username": "ana" }`. Respuestas:

- `200 { "result": "sent", "outgoing": OutgoingRequest }`: nueva o ya enviada (incluida una
  rechazada: el emisor no lo sabe).
- `200 { "result": "accepted", "friend": Friend }`: había una solicitud suya hacia mí (cruzadas,
  FR-004).
- `404` uniforme; `409 already_friends`; `409 blocked_by_you` ("Has bloqueado a esta persona.
  Desbloquéala para enviarle una solicitud."); `422 self`; `403`; `429` (`socialLookup`).

### `POST /friends/requests/{userId}/accept`

- `200 { "friend": Friend }`; `404` uniforme si no hay solicitud suya pendiente hacia mí o el emisor
  ya no es visible (apagado, bloqueos).

### `POST /friends/requests/{userId}/decline`

`204` siempre (idempotente). La solicitud pasa a `declined`; el emisor no ve ningún cambio.

### `DELETE /friends/{userId}`

`204` siempre. Borra la amistad aceptada o mi solicitud enviada (pendiente o rechazada). Sin aviso.

## 4. Bloqueos (FR-005)

- `GET /blocks` → `{ "blocked": [ { "userId": "…", "username": "dani" } ] }`.
- `POST /blocks` con `{ "userId": "…" }` → `204` siempre. Solo actúa si hay una relación (amistad o
  solicitud en cualquier sentido); aplica la fila "Bloquear" de R1.
- `DELETE /blocks/{userId}` → `204` siempre.

Para el bloqueado, el bloqueador no existe: búsqueda, solicitud, invitación, cuadrante, desglose y
ranking se comportan como con un usuario inexistente.

## 5. Invitaciones (FR-002)

- `POST /invites` → `201 { "invite": { "id": "…", "url": "https://…/invitacion#<token>", "token":
  "<43 caracteres>", "expiresAt": "ISO" } }`. `409 too_many_invites` con 5 activas; `403`; `429`.
  El token solo sale aquí.
- `GET /invites` → `{ "invites": [ { "id": "…", "createdAt": "ISO", "expiresAt": "ISO" } ] }`
  (solo activas, sin token).
- `DELETE /invites/{inviteId}` → `204` siempre (solo actúa sobre las propias).
- `POST /invites/preview` con `{ "token": "…" }` → `200 { "inviter": { "username", "displayName" },
  "relation": "none | friend | outgoing | incoming | blocked_by_you" }`; `404` uniforme (no existe,
  caducada, revocada, usada, invitador apagado, bloqueo de él hacia mí); `422 self`; `403`; `429`
  (`socialLookup`).
- `POST /invites/accept` con `{ "token": "…" }` → `200 { "friend": Friend }` (marca la invitación
  como usada y deja la amistad `accepted`; si ya eran amigos, 200 sin gastarla); mismos errores que
  `preview` más `409 blocked_by_you`.

Sin Bearer (fuera de `/api/v1`):

- `GET /invitacion` → página HTML estática (sin datos del invitador; cabeceras de
  `reset-pages.ts`: sin `Referer`, sin caché).
- `GET /.well-known/assetlinks.json` → con `ANDROID_APP_LINK_SHA256`, la declaración de App Links
  del paquete `dev.devkomp.taskillo`; sin ella, 404.

## 6. Cuadrante, ranking y desglose (US3, US4)

### `GET /friends/{userId}/schedule?date=YYYY-MM-DD`

Exige amistad `accepted`, sin bloqueos, y el amigo con `social_enabled` y `share_schedule`; si no,
404 uniforme. `date` obligatoria (día del amigo, hora de reloj suya).

```json
{
  "date": "2026-12-16",
  "items": [
    { "id": "9b1…", "masked": false, "title": "Pádel", "date": "2026-12-16", "startTime": "18:00",
      "durationMinutes": 90, "groupName": "Deporte", "colorHex": "#22C55E" },
    { "id": "4c7…", "masked": true, "title": "OCUPADO", "date": "2026-12-16", "startTime": "10:00",
      "durationMinutes": null, "colorHex": "#9CA3AF" }
  ]
}
```

- `FriendScheduleItem` = `FriendScheduleVisible | FriendScheduleBusy` (discriminado por `masked`),
  ambos `.strict()`. `id` aleatorio por petición (UUIDv4), distinto en cada respuesta.
- Solo ocurrencias con hora que tocan el día (una que empieza el día anterior y cruza la medianoche
  sale con su `date` de inicio). Orden de R3.
- `HIDDEN` no aparece. Sin grupo o grupo borrado → ocupado.

### `GET /friends/ranking?period=week|month|year&date=YYYY-MM-DD`

`date` opcional (por defecto hoy en la zona de quien consulta).

```json
{
  "period": "week", "from": "2026-12-14", "to": "2026-12-20", "lateDays": 7,
  "entries": [
    { "userId": "…", "username": "ana", "displayName": "Ana", "isMe": false, "position": 1,
      "cups": 31, "currentStreak": 12 },
    { "userId": "…", "username": "yo", "displayName": "Yo", "isMe": true, "position": 2,
      "cups": 18, "currentStreak": 3 }
  ]
}
```

- Miembros: yo y mis amigos `accepted` con lo social encendido. Sin amigos: solo mi entrada (la app
  muestra el estado vacío).
- `cups`: copas del periodo que cuentan para amigos (R4, FR-019); todas las de cualquier grupo.
- Orden `cups DESC, username ASC`; `position` de competición (1, 1, 3).
- `currentStreak`: racha actual con el "hoy" de cada miembro (R4).
- `lateDays`: el valor de `RANKING_LATE_DAYS`, para el texto de la app.

### `GET /friends/{userId}/cups?period=…&date=…`

Exige amistad `accepted`, sin bloqueos, amigo con lo social encendido (no hace falta compartir el
cuadrante); si no, o si `userId` soy yo, 404 uniforme.

```json
{ "period": "month", "from": "2026-12-01", "to": "2026-12-31", "total": 64,
  "groups": [ { "name": "Deporte", "colorHex": "#22C55E", "cups": 40 } ], "others": 24 }
```

- `groups`: solo grupos vivos y visibles, por grupo efectivo actual de la tarea, con copas > 0,
  ordenados por `cups DESC, name ASC`. `others`: todo lo demás (no visibles, sin grupo, borrados).
- `total` = suma de `groups` + `others` = `cups` del ranking para ese periodo.

## 7. Pantallas de la app (resumen; detalle en research R9)

| Ruta | Llama a |
| :--- | :--- |
| `/social` | `GET /friends`, `GET /friends/ranking` |
| `/social/anadir` | `POST /social/lookup`, `POST /friends/requests`, `POST/GET/DELETE /invites`, `POST /invites/preview` y `accept` |
| `/social/solicitudes` | `GET /friends`, `accept`, `decline`, `DELETE /friends/{id}`, `POST /blocks` |
| `/social/amigos/:userId` | `GET /friends/{id}/cups`, `DELETE /friends/{id}`, `POST /blocks` |
| `/social/amigos/:userId/cuadrante` | `GET /friends/{id}/schedule` |
| `/perfil/privacidad` | `PATCH /me` y grupos locales |
| `/perfil/privacidad/bloqueados` | `GET /blocks`, `DELETE /blocks/{id}` |
| Editor de grupo | `PATCH /groups/{id}/privacy` |
| `/invitacion` | `POST /invites/preview` y `accept` |

## 8. Textos de error para la app

| Código | Texto |
| :--- | :--- |
| `not_found` (búsqueda) | "No hay nadie con ese nombre de usuario." |
| `not_found` (invitación) | "La invitación no es válida o ha caducado." |
| `not_found` (cuadrante o desglose) | "No puedes ver esta información." |
| `already_friends` | "Ya sois amigos." |
| `blocked_by_you` | "Has bloqueado a esta persona. Desbloquéala para continuar." |
| `self` | "Ese eres tú." |
| `too_many_invites` | "Ya tienes 5 invitaciones activas. Revoca alguna para crear otra." |
| `social_disabled` | "Activa lo social en Privacidad para usar esta función." |
| `rate_limited` | "Demasiados intentos. Prueba dentro de un momento." |
| red | "Necesitas conexión para esto." |
