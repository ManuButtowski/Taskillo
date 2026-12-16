# QA 008-social-y-privacidad · bloque 4 (T017 a T020) · 2026-12-16

**Resultado:** PASS (sin hallazgos graves ni repetidos; 4 leves)

Rama `008-social-y-privacidad`, commits `3e9af89` (T017), `940ca63` (T018), `b68df01` (T019), `de6f714` (T020) y `bd58946` (correcciones del QA del bloque 3). Modelo: Sonnet. No hay auditoría de privacidad con Opus: este bloque es app (copia local, ajustes, enlace); la parte de servidor que decide la privacidad se revisó en los bloques 2 y 3.

## Tests ejecutados
- `pnpm typecheck`: sin errores. `pnpm test` (PostgreSQL 16 real): 70 ficheros, **1663 aprobados**, 0 fallidos. `pnpm build`: bien. `pnpm contrato`: sin diferencias. `pnpm db:generate`: "No schema changes".
- App: `dart run swagger_parser` (88 ficheros) y `dart run build_runner build` (0 salidas nuevas): `git status` sin diferencias. `flutter analyze`: "No issues found". `flutter test --exclude-tags golden`: **1959 aprobados**, 0 fallidos (eran 1830 en el bloque 3).
- Árbol al terminar: solo `.claude/settings.json` modificado (no es mío). Todas las mutaciones se revirtieron con `git checkout`; el script auxiliar está en el scratchpad, fuera del repositorio.

## Mutaciones temporales (todas revertidas)
Cierre de los hallazgos del bloque 3 (`apps/api/src/routes/social.ts`, test `route-guards.test.ts -t "sin 404 a mano"`): añadí una ruta de prueba con cada variante. **Detectadas 9 de 10**: `404 as const`, `NF as never`, `c.status(404)`, `c.json.bind(c)`, `HTTPException`, estado calculado (`400+4`), plantilla `` `40${4}` ``, `new Response(..., {status: 404})` y `const {json} = c; json.call(c, x, 404)`. Pasa sin detectar `new Response('x', {status: 4 * 101})` (estado calculado en un `Response` literal; evasión deliberada, ver hallazgo 4).

App (cada fila, la suite indicada):

| Mutación | Resultado |
| :--- | :--- |
| Meter `isVisibleToFriends` en el payload del push del grupo | Detectada (`sync_engine_test`, guardia de claves exactas, y `groups_repository_test`) |
| Copia social: no comprobar el dueño / no comprobar la época / caducidad 7 → 30 días / guardar un ranking que no es del periodo actual | Detectadas las cuatro |
| `clearLocal` sin `clearSocial` / `endLostSession` sin borrar la clave / guardia sin el caso "apagado" / guardia sin el caso "SessionAnonymous" / 403 `social_disabled` sin borrar | Detectadas las cinco |
| `_mismaSesion` siempre verdadero (perfil de otra cuenta se aplica) | Detectada |
| Privacidad del grupo: sin comprobar el dueño de la base / escribir la fila entera sobre un cambio pendiente / llamar con el grupo sin `version` | Detectadas las tres |
| Ancla y `today` del ranking en UTC con el reloj en vez de `currentDayProvider` (zona del perfil, Pago Pago en el test) | Detectadas las dos |
| `kSyncSchemaVersion` 5 → 4 | Detectada (`local_session_test`) |
| Migración local sin transacción (atomicidad) | Detectada (4→5; el 5→6 usa la misma estructura); poner `user_version` antes de tiempo dentro de la transacción es inocuo |
| `upsertLocal` sin los campos de privacidad (pull y respuesta del push) | Detectada las dos (`group_privacy_test`, `sync_engine_test`) |
| Enlace: sin comprobar host / puerto / usuario en la URL (`userInfo`) / `hasQuery` | Detectadas |
| Enlace: sin comprobar el esquema | **No detectada** (hallazgo 1) |
| `PendingInvite.take` sin olvidar el token | Detectada |
| Diálogo de invitación sin `if (_aceptando) return;` | **No detectada** (hallazgo 2) |

## Criterios de aceptación
- [x] Base local v6 (T017): `database_migration_test` migra con un fichero real 5→6 conservando grupos, cola y estado; una migración 5→6 cortada deja v5 intacto y el segundo intento abre; una base nueva sale en v6. `kSyncSchemaVersion` 5 reinicia el cursor sin tocar la cola (`local_session_test`). `TaskGroupAdapter` guarda los campos de privacidad del pull y de la respuesta del push; el payload del push del grupo lleva exactamente `name`, `colorHex`, `icon`, `sortOrder`, `isVisibleInWidget` (mutación detectada).
- [x] Copia social (T018): se borra al cerrar sesión, en todos los dispositivos, con la sesión caducada, en `endLostSession` (segundo plano), al apagar lo social y con 403 `social_disabled`; la petición en vuelo durante el cierre no la reescribe (época); dueño distinto o copia ilegible la borra; caducidad de 7 días; solo el periodo actual. Los tests comprueban en `SharedPreferences` (clave ausente / sin nombres ni fechas de amigos) tras cada salida.
- [x] Repositorio y providers (T018): sin red se enseña la copia de la sesión actual como caducada con su fecha; cuadrante, desglose, invitaciones y bloqueados solo de red (`friendScheduleProvider`, `friendCupsProvider`, `invitesProvider` y `blocksProvider` no tocan la copia); ancla en la zona del perfil con `currentDayProvider` (mutaciones detectadas); textos de §8 y 404 por contexto; el error genérico solo registra `runtimeType`; los providers con parámetros llevan su `cableado:` y `cableado_test` los vigila.
- [x] Ajustes de privacidad (T019): sesión y copia del perfil solo cambian con la respuesta del servidor (422 y sin red lanzan y no cambian nada); no escribe privacidad con un cambio local en cola, con la base de otra cuenta ni con el grupo sin sincronizar; `GET /me` al volver a primer plano no aplica un perfil de otra cuenta; `classify.dart` recorre los 9 casos de `privacidad.json` → `clasificacion`.
- [x] Invitación (T020): `parseInviteToken` (token suelto o enlace del mismo origen, ruta `/invitacion`, fragmento; rechaza otro host, subdominio, puerto, usuario, consulta y esquema propio); token solo en memoria (no hay escritura a disco ni `debugPrint` con él; `SocialException.toString` solo lleva el código; la ruta redirige sin dejarlo en la URL); se retoma tras iniciar sesión y se enseña una vez; ruta con sus casos en `router_rutas_test`.
- [x] El reloj del dispositivo no decide privacidad ni ranking: sin `DateTime.now` en `features/social`, `domain/social` ni `features/auth`; todo va por `clockProvider` y la zona del perfil.
- [x] Cierre de los hallazgos del bloque 3: (1) detector de 404 ampliado, 9 de 10 variantes detectadas y 404 dinámico en todas las rutas del registro; (2) FR-017 recorre todo el OpenAPI; (3) oráculo con NFD, uuid sin guiones y llamadas en más respuestas; (4) EXPLAIN de `dailyTotalsQuery`; (5) R4 actualizado; (7) cobertura por fichero que importa `../social/`. El 6 (duplicados de nombre) queda para T024, como decía el informe.
- [x] Guardias nuevas anotadas en `reglas-de-errores.md` (T017 a T020, 2026-12-16).

## Hallazgos
1. **[leve]** El guardia de T020 dice cubrir "otro esquema", pero ningún test lo ejercita por sí solo. Quitar `u.scheme == origin.scheme` en `parseInviteToken` deja los 28 casos en verde: los de "otro esquema" también cambian de puerto (80 frente a 443), y lo rechaza la comprobación del puerto.
   - Pasos: en `apps/app/lib/features/social/invite_link.dart` borrar `u.scheme == origin.scheme &&` y ejecutar `flutter test test/features/social/invite_link_test.dart`.
   - Esperado: fallo. Obtenido: 28 aprobados.
   - Guardia propuesto: caso con el mismo puerto y otro esquema (`http://taskillo.test:443/invitacion#<token>` con origen `https://taskillo.test`).
2. **[leve]** La protección contra doble envío del diálogo no tiene test propio. El test existente pasa con el `if (_aceptando) return;` borrado, porque el botón ya está deshabilitado tras el primer `pump`. Un segundo toque en el mismo fotograma, antes de reconstruir, sí llegaría a `_aceptar`.
   - Pasos: borrar esa línea de `_aceptar` en `invite_preview_dialog.dart` y ejecutar `invite_preview_dialog_test.dart`: 10 aprobados.
   - Guardia propuesto: llamar a `_aceptar` dos veces seguidas (dos `tap` sin `pump` entre medias) y comprobar `repo.aceptadas.length == 1`.
3. **[leve]** `PendingInvite.clear()` no lo llama ningún código de la app y su test se titula "cerrar sesión con una pendiente". Hoy no hace falta (con sesión activa el listener consume el token en el siguiente fotograma, y sin sesión no hay nada que cerrar), pero el nombre del test promete un comportamiento que no existe. Si luego se permite pegar un enlace con la sesión abierta y el armazón desmontado, debería llamarse al cerrar sesión. Propuesta: quitar `clear()` o cablearlo en `SessionController` (test de integración: guardar token, cerrar sesión, iniciar otra, no se enseña).
4. **[leve]** El detector de "404 a mano" sigue sin ver un estado calculado dentro de un `new Response(..., {status: 4 * 101})`. Es una evasión deliberada, no un descuido; el 404 dinámico cubre las rutas registradas. Propuesta: prohibir `new Response` y `Response.json` en la superficie social.

## Notas
- El token de la invitación solo viaja en el cuerpo de `POST /invites/preview` y `/invites/accept`; la ruta de la app `/invitacion` lo toma del fragmento y redirige a `/social`, así que no queda en la URL del historial. La consulta (`?token=`) no se acepta.
- La copia social no tiene forma de guardar cuadrante ni desglose (los providers son `autoDispose` y sin acceso a `SocialCache`).
- Una instancia de segundo plano que borra la clave con `SharedPreferences` no avisa a la copia en memoria de otro motor; lo cubre el guardia de `SessionAnonymous` al restaurar o perder la sesión en el primer plano. Mismo patrón que la copia de gamificación.
- Sin cambios en código de `apps/` ni `packages/`; el único fichero nuevo es este informe.
