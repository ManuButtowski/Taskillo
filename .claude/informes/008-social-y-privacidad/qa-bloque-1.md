# QA 008-social-y-privacidad · bloque 1 (T001 a T005) · 2026-12-16

**Resultado:** PASS

Commits `b0a0ad5` a `e825670`, rama `008-social-y-privacidad`. Modelo: Sonnet (el bloque no es la
auditoría de privacidad de cierre, que se hace con Opus). Árbol final: solo `.claude/settings.json`
modificado (no es mío); todas las mutaciones se revirtieron con `git checkout`.

## Tests ejecutados
- `pnpm typecheck`: sin errores.
- `pnpm test` (API, PostgreSQL 16 de Docker): 55 ficheros, **1342 aprobados**, 0 fallidos.
- `pnpm build`: OK. `pnpm contrato`: sin diferencias en `packages/contrato/openapi.json`.
- `pnpm db:generate`: "No schema changes, nothing to migrate" (esquema, migración y snapshot coinciden).
- App (`apps/app`): `dart run swagger_parser` sin diferencias; `flutter analyze`: sin problemas;
  `flutter test --exclude-tags golden`: **1828 aprobados**, 0 fallidos.

## Comprobaciones con mutaciones (todas revertidas)
| Mutación temporal | Test que la detecta |
| :--- | :--- |
| Migración 0007 sin `DISABLE TRIGGER trg_task_completions_sync` | `social-schema.test.ts` "received_on = GREATEST(...) sin cambiar version, server_seq ni updated_at" falla |
| Añadir `SELECT 1/0;` al final de `0007_social.sql` (test temporal, ya borrado) | La migración se revierte entera (sin columnas, sin tablas, disparador `tgenabled = 'O'`); con el fichero bueno se aplica y una segunda ejecución no hace nada |
| `normalize` del completado copia `receivedOn` de la entrada (con el esquema de entrada ampliado) | `received-on.test.ts` "un receivedOn en la entrada del push no se usa (alta y revivir)" falla |
| `normalize` con `...input` sin ampliar el esquema | No falla: el esquema Zod ya lo descarta antes. Defensa doble, no es hallazgo |
| `toValues` del grupo escribe `isVisibleToFriends` y `privateScheduleMode` (esquemas de entrada ampliados) | `group-privacy.test.ts`: fallan "alta con isVisibleToFriends: true..." y "edición con los campos de privacidad" |
| `PATCH /groups/{id}/privacy` sin filtro por `user_id` | falla "grupo de otra cuenta, borrado, inexistente...: el mismo 404" |
| La misma ruta sin `deleted_at IS NULL` | falla el mismo test |

## Criterios de aceptación
- [x] Migración atómica y repetible: probado a mano con un fallo al final (todo vuelve atrás, incluido el disparador encendido) y reaplicación doble.
- [x] Relleno de `received_on` = `GREATEST(día de created_at en la zona actual, cup_date)`, sin cambiar `version`, `server_seq` ni `updated_at`, con el disparador encendido después: cubierto por `social-schema.test.ts` con cuatro zonas (Kiritimati, Pago Pago, Nueva York, Madrid), alta, revivir y desmarcado.
- [x] Restricciones (pareja única con LEAST/GREATEST, sin auto-amistad, estados, `accepted_at` coherente, bloqueos, invitaciones con hash `^[0-9a-f]{64}$`, caducidad, `used_by` sin `used_at`, cascadas y `used_by` a NULL): leídas en el SQL y cubiertas por 13 tests de `social-schema.test.ts`.
- [x] Valores por defecto privados (social y compartir apagados, grupo no visible y `BUSY`): SQL y tests.
- [x] `received_on` solo lo escribe el servidor (alta y revivir; desmarcar no lo toca); `TaskCompletionRow` no lo lleva; `RANKING_LATE_DAYS` (0..60, 7) en `config.ts`, `AppContext`, `index.ts`, `.env.example` (con comentario) y `config.test.ts`.
- [x] `GET`/`PATCH /me` con `socialEnabled` y `shareSchedule`: solo en `User` (login, registro, `GET`/`PATCH /me`, con `publicUserColumns`); ningún otro esquema del OpenAPI los lleva. La copia de perfil de la app con campos ausentes cae a `false` (test en `profile_cache_test.dart`).
- [x] `PATCH /groups/{id}/privacy`: 404 idéntico para ajeno, borrado, inexistente o id mal formado; 422 con cuerpo vacío o modo inválido; sin cambios no toca la fila; sube `version` y `server_seq` y avisa al notificador; el `push` ignora los campos; un renombrado con `baseVersion` atrasada no deshace la privacidad.
- [x] `privacidad.json`: 95 casos de acceso y 9 de cuadrante revisados a mano contra §5.5 y R2 (orden: yo apagado, no existe/bloqueado/apagado/sin amistad, yo mismo, bloqueado por mí, estado). Correctos: tarea sin grupo o con grupo borrado → OCUPADO (`clasificacion`), `HIDDEN` no se envía, bloqueos mutuos y 404 uniforme, `cups` con compartir apagado → ok, `schedule` con compartir o social apagado → 404, `accept` solo con `pending_in`. Cuadrante: orden de R3 (nulos primero, visibles antes), cruce de medianoche (la tarea de 21:00 a 22:00 no entra), `MOVE` desde otro día, `SKIP`, color gris `#9CA3AF` sin colores reales en `prohibido`.
- [x] Cableado (6): el bloque no añade providers ni parámetros nuevos en la app; solo el cambio de `ProfileCache` (con test) y los modelos generados. Guardias de `received_on` y de privacidad del grupo anotadas en `reglas-de-errores.md` (líneas de T003 y T005).

## Hallazgos
1. **[leve]** La ruta `PATCH /groups/{id}/privacy` escribe su propio 404 (`errorBody('not_found', 'No encontrado.')`) en vez de usar `socialNotFound`, que aún no existe (T006). El cuerpo coincide byte a byte con el contrato y es un recurso propio, así que no hay fuga. Revisar al hacer T006 que use el mismo ayudante, porque `tasks.md` dice "ninguna ruta escribe su propio 404".
2. **[leve]** Ningún test commiteado comprueba que la migración 0007 es atómica ante un fallo a mitad (lo comprobé a mano). El riesgo concreto es que el disparador `trg_task_completions_sync` quede apagado. Guardia opcional: un test de `social-schema.test.ts` que añada un fallo al final de una copia de la 0007 y compruebe `tgenabled = 'O'`.
3. **[leve]** La guardia del relleno de T002 (disparador apagado solo durante el `UPDATE`) no está anotada en `reglas-de-errores.md`, aunque su test existe y falla sin ella (mutación 1).
4. **[leve, informativo]** Pendiente para T006 (no es fallo): límite de intentos (`socialLookup`, `socialWrite`, `socialRead`) y `requireLiveSession`. `PATCH /groups/{id}/privacy` usa `requireAuth` y el 401 de familia revocada aún no rige hasta T006.

## Pasos para reproducir
```bash
docker compose up -d postgres mailpit
pnpm typecheck && pnpm test && pnpm build && pnpm contrato && pnpm db:generate   # git status sin cambios
cd apps/app && dart run swagger_parser && flutter analyze && flutter test --exclude-tags golden
```
Mutaciones: editar el fichero indicado en la tabla, ejecutar `pnpm exec vitest run <test>` en `apps/api` y `git checkout <fichero>`.
