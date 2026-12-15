# Tasks: Pasada de pulido tras la 006 (widget y notificación)

**Input**: `.claude/informes/006-widget-y-notificacion/cierre.md` (hallazgos 4a a 4f) y los leves de los
informes de QA de bloque de esa carpeta que el cierre no recoge y siguen sin resolver. Rama
`pulido-tras-006`, desde `main` con la 006 fusionada. Sin spec ni plan: es una pasada corta.

**Formato**: `- [ ] Txxx Descripción con ruta`. Una tarea, sus tests y un commit. Todas con Sonnet
(ninguna es `[OPUS]`: no toca el motor de ocurrencias ni el esquema, y lo de sesión y privacidad ya está
decidido en la 006). `[QA]` en los bloques que tocan sesión, arrendamientos entre aislados o
sincronización (principio VII). Cada tarea lleva **Hecho** (criterio comprobable) y **Guardia**
(principio IX).

**No se toca**: contrato OpenAPI (`pnpm contrato` sin diferencias), esquema y migraciones (`db:generate`
sin cambios), reglas de privacidad ni `.claude/settings.json`. Si una tarea descubre que necesita
cambiar alguno, Desarrollo **para** y avisa al Director: no lo decide él.

**Antes de cada tarea**, reproducir el hallazgo con los pasos del informe citado. Si ya no se
reproduce (algún bloque lo corrigió de paso), se anota en `decisiones.md` y se cierra la tarea solo
con su guardia.

**Descartado** (no es de esta pasada):

- Hallazgos 1 a 3 y 5 del cierre (versiones de Android, Firebase, `e11-bloqueo.png`, SC-001): son de
  Manuel (T029, T031, T032).
- Hallazgo 7 del cierre (el widget no se vacía por aviso remoto tras "cerrar sesión en todos") y el leve 3
  del bloque 5 (revisión: sesión perdida en segundo plano con el token de acceso aún vigente 15 min):
  deuda de seguridad S2.
- Leve 3 del bloque 3 (un `400 INVALID_ARGUMENT` por otro campo borraría el token): exige FCM real, que
  llega con T029; se retoma entonces.
- Leve 2 del bloque 3 (base local vaciada al subir `kSyncSchemaVersion`): documentado en el cierre
  ("Qué debe saber Manuel antes de desplegar"); patrón de migración aceptado.
- Resueltos o aceptados por el cierre: `ttl` a 24 h, `TodayModel.key`, texto de T020 sobre `setWindow`,
  guardia del doble toque, tercera pasada del bloque 6 (hallazgo 6, aceptado).

## Bloque 1 — API: avisos push (`apps/api`)

- [x] T001 Interbloqueo de `PUT /me/push-token` cruzados (cierre 4e). `setPushToken` en
  `apps/api/src/push/` toma un cerrojo de transacción único (`pg_advisory_xact_lock` con una clave fija
  del espacio de push-token; la ruta admite 10 peticiones por minuto, así que no hay contención real).
  **Hecho**: el test de intercambio (dispositivo A con X y B con Y; A registra Y y B registra X a la vez,
  8 rondas) devuelve siempre `204`, sin `40P01`. Además, el test de `DELETE` comprueba antes de borrar que
  cada dispositivo de la misma cuenta conserva su token (leve 1 del bloque 1). **Guardia**: ambos tests
  en `apps/api/test/push/`; mutación documentada en el commit (quitar el cerrojo hace fallar el de
  intercambio).
- [x] T002 Conexión del emisor y caché OAuth (leves 2 y 3 del bloque 2). (a) Un test de
  `apps/api/test/routes/sync-notify.test.ts` con `buildTestApp({ db, pushSender: espía })`, un dispositivo
  Android con token y un push de sincronización desde otro: el espía recibe el envío (si ya existe, solo
  se comprueba que falla al sustituir `deps.pushSender ?? new NoopPushSender()` por `new NoopPushSender()`).
  (b) Ante un `401` de FCM se vacía el token de acceso OAuth en caché y el siguiente envío pide uno
  nuevo. **Hecho**: ambos tests en verde y el (a) falla con la mutación indicada. **Guardia**: esos
  tests.
- [x] T003 Documento (cierre 4f y leve 4 del bloque 4). `specs/006-widget-y-notificacion/data-model.md`:
  la línea 31 sigue citando `^[A-Za-z0-9_:-]{1,4096}$` como formato del CHECK; aclarar que ese patrón es
  el de Zod y que el CHECK real (`0005_widget_push.sql`) separa el patrón y `char_length <= 4096`.
  Añadir a `.claude/informes/006-widget-y-notificacion/decisiones.md` una fila de riesgo aceptado: la
  caducidad del arrendamiento usa el reloj de pared (salto de reloj o suspensión pueden hacer que dos
  motores coincidan; la ventana es estrecha y el servidor ya revoca la familia ante un reuso).
  **Hecho**: `grep -n "{1,4096}" specs/006-widget-y-notificacion/data-model.md` solo da la línea de Zod,
  con la aclaración. **Guardia**: ninguno (texto); el CHECK ya lo cubre el test de la API.

## Bloque 2 — App: sesión, arrendamientos y token FCM `[QA]`

- [ ] T004 Arrendamiento huérfano (cierre 4c; leve 3 del bloque 4). (a) En Windows (instancia única por
  el mutex `Local\`), `cross_isolate_lease` vacía los arrendamientos al arrancar. (b) En Android, una
  reconciliación de alarmas que se abandona por `LeaseTimeoutException` se reintenta cuando caduca la
  fila (como mucho 70 s), en vez de esperar al siguiente cambio de la base o a las 6 h; `cancelAll` del
  cierre de sesión no espera 10 s adicionales a un arrendamiento cuyo dueño ya expiró. Sin tocar los
  plazos de `sync` y `refresh`. **Hecho**: con una fila `alarms` huérfana (dueño inexistente, caduca en
  60 s) y reloj simulado, `reconcile()` acaba programando las alarmas sin intervención y en Windows el
  primer ciclo de sincronización no espera; un arrendamiento vivo de otro motor sigue sin pisarse (test
  existente). **Guardia**: tests en `apps/app/test/` junto a los de `cross_isolate_lease`; anotar el
  caso en `.claude/informes/reglas-de-errores.md`.
- [ ] T005 `LeaseTimeoutException` no es "servidor" (cierre 4d). `clasificarFallo` en
  `apps/app/lib/sync/sync_engine.dart` trata el fallo de arrendamiento aparte: no marca error ni muestra
  "El servidor tiene un problema ahora mismo"; el ciclo se da por no ejecutado y se reintenta con el
  siguiente disparador. **Hecho**: test del motor de sincronización con un arrendamiento ocupado: el
  estado no es error y no sale el texto del aviso de servidor. **Guardia**: ese test más uno que exija
  que todo fallo que no sea `DioException` y no tenga clasificación propia siga yendo a `servidor`
  (para que el cambio no oculte errores reales).
- [ ] T006 Token FCM tras cerrar sesión sin red (cierre 4b; leve 3 del bloque 8). Hoy el servidor
  conserva el token del dispositivo hasta que otra cuenta lo registre o caduque la sesión. Objetivo: que
  no siga recibiendo avisos de una sesión que el usuario cerró. Opción preferida: el cierre de sesión sin
  red deja una revocación pendiente y se reintenta `POST /auth/logout` (o `DELETE /me/push-token`, según
  lo que ya acepte el servidor con ese refresh token) en el siguiente arranque con red; el servidor, al
  revocar la sesión de un dispositivo, anula también su `fcm_token`. **Hecho**: test de la app (sin red al
  cerrar, vuelve la red, se envía la revocación pendiente una sola vez y se borra de local) y test de la
  API (revocar la sesión de un dispositivo deja su `fcm_token` a `NULL` y no toca el de los demás de la
  cuenta). **Guardia**: ambos tests. **Si exige cambiar el contrato o el esquema, parar y avisar al
  Director.**
- [ ] T007 Cierre de sesión: orden y borrado (revisión del bloque 5, leves 1 y 4 y primera revisión leve
  4 y 6). (a) `endLostSession` borra el token solo si sigue siendo el de la sesión que se perdió (no el de
  una sesión nueva iniciada en el hueco). (b) Si la sesión se perdió en segundo plano, la próxima apertura
  muestra el aviso de sesión caducada, no solo el arranque en frío. (c) Guardia del orden "borrar el perfil
  antes de cancelar y publicar": un programador y una superficie falsos que, en `cancelAll` y al publicar
  `signedOut`, exigen que el perfil ya no esté en el almacén; un caso para `sesionCaducada` y otro para
  `endLostSession`. **Hecho**: en `wiring_test.dart` o `background_tasks_test.dart`, el test (c) falla al
  mover el borrado del perfil al final de cada función; hay un test para (a) y otro para (b).
  **Guardia**: esos tests; anotar la regla en `reglas-de-errores.md`.

## Bloque 3 — Widget de Android (`apps/app/android` y `apps/app/test`)

- [ ] T008 Widget 2×2 (cierre 4a; leve 4 del bloque 6). En `res/layout/today_row.xml` (y el XML del
  widget si hace falta) los títulos de tamaño estrecho caben en dos líneas (`maxLines="2"`) o la hora
  pasa encima del título, y la fecha de la cabecera no se corta. El tamaño por defecto (4×3) no cambia.
  **Hecho**: nueva captura del emulador en 2×2 (`.claude/informes/pulido-tras-006/`, junto a la medida
  anterior `t020-2x2`) donde se lee al menos 12 caracteres del título y la fecha completa, con una tarea
  de título largo; la 4×3 sin diferencias visibles. **Guardia**: un test JUnit de Kotlin si el reparto
  de texto se pudiera probar sin render; si no, la captura queda como evidencia y el guion de la
  re-medida se anota en `verificacion-emulador.md`.
- [ ] T009 Contrato Dart ↔ Kotlin del widget (leve 5 del bloque 6). Los nombres de campos del JSON de la
  instantánea, las claves de `inputData` y las URI de las acciones salen hoy de literales propios en
  cada lado. Mover esa lista a un fichero común (patrón de `packages/contrato/casos/`) que lean
  `kotlin_contract_test.dart` y los JUnit. **Hecho**: renombrar un campo en el lado Dart (o en el Kotlin)
  hace fallar `kotlin_contract_test.dart` o el JUnit; verificado con una mutación, que se cuenta en el
  commit. **Guardia**: el propio test con el fichero común. Si el fichero común ya existe (algún bloque
  lo hizo), solo se amplía y se anota.

## Bloque 4 — Cierre (batería y registro)

- [ ] T010 (cierre) Batería: `pnpm typecheck`, `pnpm test`, `pnpm build`, `pnpm contrato` y
  `pnpm db:generate` sin cambios; en la app `flutter analyze`, `flutter test --exclude-tags golden`,
  `dart run swagger_parser` y `dart run build_runner build` sin cambios; JUnit
  (`testDebugUnitTest`); goldens con `scripts/goldens.sh --check` si algo de la interfaz de Dart cambió.
  Dejar `.claude/informes/pulido-tras-006/cierre.md` (qué se hizo, qué no, deuda) y las filas de
  `reglas-de-errores.md`. **Hecho**: todo verde y sin diferencias en el contrato ni en el esquema.

## Cómo se prueba

API: Vitest con PostgreSQL y Mailpit levantados (`docker compose up -d postgres mailpit`; `pnpm
db:test:crear` si el volumen ya existía). App: `flutter test --exclude-tags golden` en Windows y
`gradlew testDebugUnitTest` para Kotlin. Widget 2×2: emulador (guion de `verificacion-emulador.md`).
Orden: bloque 1 -> 2 -> 3 -> 4; dentro de un bloque, por número, salvo T006 (necesita el bloque 1 si
cambia la API).

## Revisión de QA

QA revisa el bloque 2 (sesión, arrendamientos, token FCM) al acabarlo. Los bloques 1 y 3 los cubren sus
tests y la CI; QA los ve en la revisión de cierre. Ningún hallazgo de esta pasada es grave; si T006 resulta
tocar el contrato o el esquema, el Director lo decide antes de seguir.
