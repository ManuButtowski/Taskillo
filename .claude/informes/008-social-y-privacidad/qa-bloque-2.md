# QA 008-social-y-privacidad · bloque 2 (T006 a T010) · 2026-12-16

**Resultado:** PASS (con 2 hallazgos medios y 3 leves; recomendable cerrar los medios antes del bloque 3, que añade rutas a mano a la matriz)

Rama `008-social-y-privacidad`, commits `18d8b08` a `508e620`. Modelo: Sonnet (no es auditoría de privacidad de la Fase 4).

## Tests ejecutados
- `pnpm typecheck`: sin errores.
- `pnpm test` (API, PostgreSQL 16 real): 62 ficheros, 1538 tests aprobados, 0 fallidos.
- `pnpm build`: sin errores. `pnpm contrato`: sin diferencias en `packages/contrato/openapi.json`. `pnpm db:generate`: "No schema changes".
- `dart run swagger_parser` (apps/app): 75 ficheros generados, `git status` sin diferencias.
- `flutter analyze`: "No issues found". `flutter test --exclude-tags golden`: "All tests passed!" (1828).
- Árbol al terminar: solo `.claude/settings.json` modificado (no es mío); todas las mutaciones revertidas con `git checkout`.

## Mutaciones temporales (todas revertidas)
| Mutación | Resultado |
| :--- | :--- |
| `deny` escribe el 404 a mano (`c.json(errorBody('not_found',…),404)`) en vez de `socialNotFound` | Detectada: 7 tests de `uniform-404.test.ts` fallan (falta el suelo de 50 ms) |
| `decideAccess` sin `blockedByTarget` | Detectada: 17 tests fallan (access, uniform-404, blocks) |
| `resolveLocked` sin `lockPair` (cerrojo 2008) | Detectada: falla "20 rondas de dos solicitudes cruzadas" |
| `acceptInvite` sin `used_at IS NULL` etc. en el UPDATE que gasta el enlace | Detectada: falla "dos aceptaciones simultáneas del mismo enlace" |
| Ruta nueva `GET /friends/:userId/probe` con 404 a mano y texto distinto ("Ese usuario no existe.") | **No detectada**: `uniform-404` (14) y `contrato` (11) pasan (hallazgo 1) |
| Quitar `requireLiveSession` de `guard()` de `routes/social.ts` (usado también por `routes/invites.ts`) | **No detectada**: 374 tests de `test/social`, `test/auth` y `test/lib` pasan (hallazgo 2) |
| Quitar `requireLiveSession` de `group-privacy.ts` | Detectada por el test de sesión viva de `group-privacy.test.ts` |

## Criterios de aceptación
- [x] 1. `decideAccess`/`resolveAccess`: el orden de `access.ts` coincide con R2 y §5.5 (1 social de quien llama → 403; 2 inexistente, me bloqueó o social apagado → 404; 3 self; 4 bloqueado por mí; 5 relación). Los casos de `privacidad.json` → `acceso` los ejecuta `access.test.ts` contra la función pura. Una sola sentencia para los tres tipos de destino (`userId`, `username`, `inviteTokenHash`; el JOIN con invitaciones va siempre, con hash nulo si no hay token; id mal formado → `NULL::uuid`); la matriz lo comprueba con un contador de sentencias de postgres-js sobre una conexión.
- [x] 1b. 404 uniforme: `socialNotFound` con cuerpo constante, cabeceras y suelo de 50 ms (reloj falso); sin el middleware del suelo lanza (falla cerrado). Revisión a mano de `routes/social.ts`, `routes/invites.ts` y `routes/group-privacy.ts`: ningún 404 escrito a mano (el único `c.notFound()` es el de `assetlinks.json` sin configurar, fuera de `/api/v1`). Los 4xx de validación (422 de formato de nombre, token de más de 200 caracteres) solo se dan con entradas que ningún usuario o token real puede tener, así que no revelan existencia. `validationHook` solo cita nombres de campo, nunca valores. Los 500 de `respondStrict` no llevan datos y el log solo código y ruta. El 429 sale antes de consultar nada y es igual exista o no el nombre. Orden de la cadena: suelo, auth, límite, sesión viva, validación, acceso.
- [x] 2. Matriz T010 (`uniform-404.test.ts`): cubre `lookup`, `request`, `accept`, `invite` (vista previa y aceptación) con todos los casos de `privacidad.json` (usuario propio, bloqueado, bloqueador, social apagado, amistad eliminada = sin fila, etc.), comparando estado, cabeceras, bytes, número de sentencias y suelo con un destino fantasma; IDOR de solicitud ajena, grupo ajeno e invitación ajena; rutas idempotentes con 204 y cuerpo vacío, incluido id mal formado; ninguna respuesta no `ok` lleva nombre, nombre visible ni id del destino. Limitación: lista fija (hallazgo 1).
- [x] 3. Amistades: 20 rondas de solicitudes cruzadas con dos conexiones dan una sola fila `accepted` (la mutación sin cerrojo lo rompe); rechazo silencioso (`declined`, outgoing idéntico a `pending`, mismo JSON al volver a pedir); cancelar con `DELETE /friends/{id}` y reenviar; eliminar sin aviso; bloqueo que borra la amistad o pasa su solicitud entrante a `declined`.
- [x] 3b. **Desviación 4 (si A bloquea a su amigo B, B ya no puede bloquear a A): no es fallo.** `contracts/api.md` §4 ("Solo actúa si hay una relación"), T008 ("`POST /blocks` con un id sin relación → 204 sin crear fila") y spec.md línea 158 ("Bloquear a quien me había bloqueado… no se distingue de que no exista") la piden de forma explícita. FR-005 se cumple para todo usuario visible para quien bloquea. Consecuencia anotada en el hallazgo 4.
- [x] 4. Invitaciones: token de 32 bytes en base64url, solo se guarda el SHA-256 (test lo comprueba en la base); URL con el token en el fragmento; vista previa y aceptación con el token en el cuerpo; el log de peticiones no lo contiene (test) y el logger solo escribe método, ruta, estado y ms; uso único gastado con un UPDATE condicional antes de escribir la amistad (la mutación lo detecta); caducidad de 7 días con `expires_at` forzado por SQL; máximo de 5 con cerrojo 2009 (5 simultáneas más una sexta); revocación propia y ajena (204, la ajena sigue valiendo); invitador apagado o que bloqueó → mismo 404 uniforme; `GET /invitacion` estática sin datos y con las cabeceras de `reset-pages.ts`; `assetlinks.json` solo con `ANDROID_APP_LINK_SHA256`, sin datos personales; purga de invitaciones antiguas en `maintenance.ts` con test.
- [x] 5. Límite `socialLookup` 10/min y 60/h compartido por búsqueda, solicitud, vista previa y aceptación (tests en `friendships`, `invites` y `rate-limit`); `socialWrite` y `socialRead` configurados según R10. `requireLiveSession` existe, tiene test unitario y está en `group-privacy.ts` con test; en las rutas sociales falta el test de cableado (hallazgo 2).
- [x] 6. Los 13 modelos Dart preexistentes regenerados son salida del generador: `dart run swagger_parser` no deja diferencias y `flutter analyze` y `flutter test` pasan. Ver hallazgo 5.
- [x] 7. Guardia de T010 anotada en `reglas-de-errores.md`; `ANDROID_APP_LINK_SHA256` en `.env.example` (vacía) y en `config.ts` con test (vacía = ausente = `[]`, huella mal formada rechazada). No se añade ningún provider ni parámetro Dart (solo modelos generados).

## Hallazgos
1. **[medio]** La matriz T010 es una lista fija (`ROUTES`, `IDEMPOTENT`) y no detecta una ruta social nueva ni un 404 a mano en una ruta que no esté en la lista.
   - Pasos: añadir en `apps/api/src/routes/social.ts` `r.get('/friends/:userId/probe', (c) => c.json(errorBody('not_found','Ese usuario no existe.'), 404))`; ejecutar `npx vitest run test/social/uniform-404.test.ts test/contrato.test.ts`.
   - Esperado: fallo. Obtenido: 14 + 11 tests aprobados. La fila de `reglas-de-errores.md` promete cubrir "un 404 escrito a mano", y depende solo de que quien programa se acuerde de añadir la ruta a `ROUTES` (el bloque 3 añade `schedule` y `cups` así).
   - Guardia propuesto: (a) un test que recorra las rutas registradas (`app.routes` o los `paths` del OpenAPI) bajo `/social`, `/friends`, `/blocks`, `/invites` y `/groups/{id}/privacy` y exija que cada una esté en `ROUTES`, `IDEMPOTENT` o en una lista de exentas con motivo (`GET /friends`, `GET /blocks`, `GET /invites`, `POST /invites`); y (b) regla ESLint `no-restricted-syntax` contra `.json(…, 404)` y `c.notFound()` en `routes/social.ts`, `routes/invites.ts` y `routes/group-privacy.ts`.
2. **[medio]** El cableado de `requireLiveSession` en las rutas sociales y de invitación no tiene test (R11, cierra la ventana de 15 min de S2 justo en los datos de otras personas).
   - Pasos: quitar `requireLiveSession(ctx.db),` de `guard()` en `routes/social.ts` y ejecutar `npx vitest run test/social test/auth test/lib`: 374 aprobados. El test de `live-session.test.ts` solo usa una ruta sintética `/p`.
   - Esperado: fallo. Obtenido: pasa.
   - Guardia propuesto: test que haga `logout-all` y recorra todas las rutas de `ROUTES`, `IDEMPOTENT` y las GET (`/friends`, `/blocks`, `/invites`, `POST /invites`) esperando 401 y sin efecto en la base (se puede ligar al guardia del hallazgo 1).
3. **[leve]** Los límites `socialWrite` y `socialRead` solo se prueban en rutas sintéticas (`rate-limit.test.ts`) y en `group-privacy`; ninguna ruta social real verifica que usa `write` o `read` en vez de otra clase. El tipo de límite de cada ruta es una constante a mano en `guard(ctx, kind)`. No lo comprobé por mutación. Propuesta: un test por clase (la trigésima primera escritura y la sexagésima primera lectura dan 429).
4. **[leve]** Consecuencia de la desviación 4 (conforme a spec y contrato): tras `A bloquea a B (amigos)`, B no tiene bloqueo propio, así que si A desbloquea a B, B puede volver a buscarlo y solicitarle. El bloqueo mutuo solo se logra con una solicitud pendiente. No requiere cambio; conviene dejarlo escrito en `decisiones.md` como residuo aceptado.
5. **[leve]** La regeneración de modelos Dart toca 13 modelos ya existentes (`_readJsonInteger` en lugar de `as int`): es salida del generador, reproducible y sin diferencias, pero hace los enteros ligeramente más permisivos (acepta un `double` entero). No investigué por qué cambia ahora (versión del generador o formato del OpenAPI). Sin acción salvo que Manuel prefiera comprobarlo.

## Notas
- No encontré fuga por Content-Length, Retry-After ni mensajes de error; el 404 es siempre `{"error":{"code":"not_found","message":"No encontrado."}}`.
- `POST /invites` devuelve el token en el cuerpo 201 (diseño de R7: solo aquí); no se registra.
- `ANDROID_APP_LINK_SHA256` no está en `docker-compose.yml` ni en `deploy/README.md`; es tarea del bloque de despliegue (T028), no de este.
- No se auditó la privacidad de la Fase 4 (cuadrante y rankings, bloque 3 y posteriores).
