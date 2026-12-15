# Contrato de la API · cambios de la spec 006

Cambios del contrato OpenAPI (`packages/contrato/openapi.json`, generado con `pnpm contrato` desde
los esquemas Zod). Decisión del Director (principio VIII). Después: `dart run swagger_parser` en
`apps/app` y se suben los modelos regenerados.

## 1. Grupo: `isVisibleInWidget`

### `TaskGroupInput` (sobre del push y validación del servicio)

```ts
// TaskGroupInputBody (lo que se publica en OpenAPI)
isVisibleInWidget: z.boolean().nullable().optional()
  .openapi({ description: 'Visible en el widget y la notificación de Android. Si falta o es null, se conserva el valor guardado (TRUE en un alta).' })

// TaskGroupInput (validación del servicio): el mismo campo, sin transformar.
```

Reglas (research R14):
- Ausente o `null` → `toValues` **no** incluye `isVisibleInWidget`: en un alta se aplica el
  `DEFAULT TRUE`; en una edición se conserva el valor de la base.
- `sameContent`: si el campo viene (no nulo), se compara; si no viene, no cuenta.
- Un valor que no sea booleano en un cambio → `rejected` de ese cambio (como hoy), no `422` del lote.

### `TaskGroupRow` (push y pull)

```ts
isVisibleInWidget: z.boolean()   // siempre presente
```

## 2. `PUT /me/push-token`

Registra el token FCM del dispositivo de la sesión actual. Tag `Sesiones`. `bearerAuth`.

```ts
const PushTokenRequest = z.object({
  token: z.string().regex(/^[A-Za-z0-9_:-]{1,4096}$/),
}).openapi('PushTokenRequest');
```

| Respuesta | Cuándo |
| :--- | :--- |
| `204` | Guardado (o ya era ese). Idempotente |
| `401 unauthorized` | Token de acceso inválido o caducado, **o la familia no tiene sesión viva** (revocada, rotada sin sucesora, caducada) |
| `409 unsupported_platform` | El dispositivo de la sesión no es `android` |
| `422 validation_error` | Falta `token`, formato no válido o campos de más |
| `429 rate_limited` | Más de 10 peticiones por minuto del mismo usuario (`LIMITS.pushToken`) |

En una transacción:
1. Localiza el dispositivo: `devices d JOIN sessions s` con `s.family_id = familyId del token`,
   `s.user_id = userId del token`, sesión viva. Si no hay → `401`.
2. Si `d.platform <> 'android'` → `409`.
3. `UPDATE devices SET fcm_token = NULL WHERE fcm_token = $token AND id <> $deviceId` (puede
   tocar una fila de otra cuenta: solo anula el token, no lee nada de ella).
4. `UPDATE devices SET fcm_token = $token WHERE id = $deviceId AND user_id = $userId`.

El cuerpo de ninguna respuesta lleva el token. Los logs tampoco.

## 3. `DELETE /me/push-token`

Quita el token del dispositivo de la sesión actual. `204` siempre que la sesión sea válida
(idempotente, también si no había token o el dispositivo no es Android). `401` como arriba,
`429` con el mismo límite.

(La app no lo necesita para cerrar sesión, porque `POST /auth/logout` ya borra el dispositivo; existe
para que un móvil pueda dejar de recibir avisos sin cerrar sesión y para las pruebas.)

## 4. Sin cambios de forma, con efecto nuevo

- `POST /sync/push`: misma petición y respuesta. Si algún resultado es `applied` o `conflict`, tras
  responder se avisa a los otros móviles del usuario (research R11). Un fallo del aviso **nunca**
  cambia la respuesta (FR-011).
- `GET /me/sessions`: sin cambios; **no** expone `fcm_token`.

## 5. Mensaje FCM (no es OpenAPI, pero es contrato)

```json
{
  "message": {
    "token": "<fcm_token del dispositivo destino>",
    "data": { "type": "sync" },
    "android": { "priority": "HIGH", "ttl": "86400s", "collapse_key": "sync" }
  }
}
```

Ni títulos, ni notas, ni ids, ni grupos, ni `userId`: solo "hay cambios" (FR-009). Un test
compara el cuerpo enviado con este objeto exacto.

## Variables de entorno nuevas (`.env.example`)

```bash
# --- Avisos a Android (FCM HTTP v1). Vacías = sin avisos; la sincronización funciona igual ---
# De la cuenta de servicio de Firebase (consola > Configuración del proyecto > Cuentas de servicio)
FCM_PROJECT_ID=
FCM_CLIENT_EMAIL=
# Clave privada PEM en una línea, con los saltos como \n y entre comillas dobles
FCM_PRIVATE_KEY=
```

`config.ts`: las tres o ninguna (`refine`); vacías cuentan como ausentes (regla existente).
En producción son secretos del `.env` del VPS (ver `deploy/README.md`).
