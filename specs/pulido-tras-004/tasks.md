# Tasks: Pasada de pulido tras la 004

**Input**: `specs/pulido-tras-004/` (spec.md, plan.md) y `.claude/informes/pulido-tras-004/decisiones.md`

**Formato**: `- [ ] Txxx [OPUS?] (PU-nn) Descripción con ruta`. Una tarea, sus tests y un commit.
`[OPUS]` = requiere Opus (toca la sincronización). Si una tarea sin marca falla dos veces con
Sonnet, se escala a Opus. `[MANUEL]` = necesita a Manuel en persona: van al final, no bloquean nada y
Desarrollo deja el guion preparado (T028). "Tests primero" = principio VII: el test se ve fallar antes
del arreglo. QA revisa al acabar cada bloque; los bloques se hacen en orden.

**No se toca** el esquema de datos (`apps/api/src/db/schema.ts`, migraciones, esquema de drift) ni
`.claude/settings.json`. El único cambio de contrato es T016. **Restricción D4:** el sondeo de 25 s y
los pasos del ciclo de sincronización no cambian; cada commit que toque `apps/app/lib/sync/` lo declara.

## Bloque 1 — Cimientos: sesión, rutas, instancia única y entorno (PU-01 a PU-06)

- [x] T001 (PU-01) **Primera tarea.** Tests del controlador de sesión en `apps/app/test/features/auth/` (arranque con refresh `5xx` y login de otra cuenta persiste tokens y perfil; refresh lento que acaba en `401 invalid_refresh_token` mientras termina `iniciarSesion` de otra cuenta conserva la sesión nueva) y arreglo de `_renovar` en `apps/app/lib/core/api_client.dart` (releer el refresh token tras el `await` y borrar solo si coincide). Ver los dos tests en rojo antes del arreglo. Si el 5xx del arranque borra sesión sin que lo cubra el código, parar y avisar al Director (A1 pasaría a la 005).
- [x] T002 (PU-02) Test con el router real en `apps/app/test/core/router_rutas_test.dart` (el actual `router_test.dart` ya existe; ampliar o añadir): recorrer `/`, `/cuadrante`, `/calendario`, `/sin-fecha`, `/grupos`, `/grupos/nuevo`, `/grupos/editar`, `/tareas/nueva`, `/tareas/editar` y `/perfil` con `routerProvider` real y sesión iniciada, comprobar la pantalla de cada una y que `/tareas/nueva` no acaba en Hoy. Añadir la regla "cada ruta nueva lleva su test con el router real" a la plantilla de tareas (`CLAUDE.md`, sección de la app).
- [x] T003 (PU-03, PRE) Instancia única en Windows: mutex con nombre en `apps/app/windows/runner/main.cpp`; un segundo arranque restaura y trae al frente la ventana existente y sale. Compilar `flutter build windows --debug` y `--release`. Escribir en `quickstart.md` de la pasada el guion de la prueba de dos arranques (la hace Manuel: T031). No se puede probar automáticamente; QA revisa el código y la compilación.
- [x] T004 (PU-04) Tests de S3: `reset-password` concurrente en `apps/api/test/` (dos peticiones con el mismo token, una sola contraseña nueva) y 429 de login en `apps/app/test/features/auth/` (mensaje de límite, sin reintento en bucle). Si la API no cumple, se corrige lo mínimo y se anota.
- [x] T005 (PU-05, PRE) `validarApiBaseUrl` en `apps/app/lib/core/config.dart`: en release rechaza `http` salvo `localhost` y `127.0.0.1`; `10.0.2.2` solo en debug. Test unitario en `apps/app/test/core/config_test.dart`. Documentar el error en `CLAUDE.md`.
- [x] T006 (PU-06) Documentar ATL, NDK 28.2 y Modo desarrollador en la guía de entorno (`CLAUDE.md`, sección de comandos, o `specs/001-cuenta-y-sesiones/quickstart.md` si es donde está la guía; una sola fuente) con la comprobación de que cada herramienta está instalada. Sin código.

## Bloque 2 — Revisión de diseño y deuda baja de la 004 (PU-18, PU-19, PU-22 a PU-27)

- [x] T007 (PU-18) Revisión `/impeccable` (modo *Operate*, `android.md`, `audit.native.md`, `adapt.native.md`) de `apps/app/lib/features/` (auth, profile, groups, tasks, schedule, shell). Informe `.claude/informes/pulido-tras-004/impeccable.md` con hallazgos por prioridad. Decisión sobre Dynamic Color registrada (propuesta: no). Alta y media se corrigen en T008, T026, T027 y T012; lo demás va al cierre.
- [x] T008 (PU-19) Pantallas de cuenta (deuda 10 de la 001): "Cambiar correo", campos no editables al enviar, tabulación y "Enviando". Widget tests de cada punto en `apps/app/test/features/auth/` y `profile/`.
- [x] T009 (PU-22) V2: la marca de las 16:00 no tapa el título del bloque de las 16:15 (`apps/app/lib/features/schedule/day_timeline.dart`). Test de widget primero.
- [x] T010 (PU-23) V3: Mes a Semana con el criterio de `spec.md` (fecha seleccionada, hoy, primera semana). Tests en `calendar_month_test.dart` y `calendar_week_test.dart`.
- [x] T011 (PU-24) V4 y color: contraste en tema oscuro de los días de otro mes, "+N" en el mes cuando cabe, tono de color de grupo por tema. Tests de contraste.
- [x] T012 (PU-25) Foco y tamaños (diseño de la 004): bloques de al menos 32 dp, mes como un grupo de foco con flechas por semanas, foco tras pulsar un hueco, Hoy vacío con un solo botón. Widget tests.
- [x] T013 (PU-26) Tests menores de QA b1–b4 (`localMinuteIn`, borrado durante el arrastre, `TaskActions`, "Nueva tarea" con título vacío, 600 dp, Sin fecha en blanco, localización en `montarVista`, `minuteFromDy` con NaN). Si alguno revela un fallo, se arregla en esta tarea.
- [x] T014 (PU-27) Solapamiento que cruza medianoche y sin borrados pendientes en el aviso de `task_form.dart`; `writeStartTime` relee la fila dentro de la escritura. Un test por cada punto, antes del arreglo.

## Bloque 3 — Antes del primer despliegue: base de Windows, contrato y alarmas (PU-07 a PU-10)

- [x] T015 (PU-07) Mover la base local de Windows al directorio de soporte de la app con migración única del fichero antiguo (con `-wal` y `-shm`); mantener la apertura de Android y de `enSegundoPlano`. Tests de los tres casos (hay antigua; no hay; ya hay nueva). Decisión razonada en `decisiones.md`. Comprobación manual: T036.
- [x] T016 (PU-08, PRE, contrato) Limitar fechas a 2000-01-01..2100-12-31 en Zod (`apps/api/src/sync/schemas.ts` y rutas con rango). Tests de los bordes en `apps/api/test/`. Después `pnpm contrato` y `dart run swagger_parser` (en `apps/app`) y subir `packages/contrato/openapi.json` y `lib/data/generated/`. Primero comprobar que ninguna fila local de desarrollo queda fuera de rango. Lo decide el Director: aprobado aquí.
- [x] T017 (PU-09, PRE, privacidad) `sesionCaducada` cancela las alarmas de Android, vacía `scheduled_alarms` y cancela la tarea de `workmanager`. Test en `apps/app/test/alarms/alarm_service_test.dart` (tras caducar, nada programado). Prueba en dispositivo: T035.
- [x] T018 (PU-10) Reprogramar las filas futuras de `scheduled_alarms` al arrancar el servicio y al volver a primer plano, idempotente. Test: `scheduled_alarms` llena y programador vacío programa las futuras.

## Bloque 4 — API y sincronización: deuda de la 002 (PU-13 a PU-17)

- [x] T019 (PU-13) `/auth/refresh` responde `503` sin PostgreSQL (`apps/api/src/auth/`). Test con la base caída primero.
- [x] T020 (PU-14) `runSyncMaintenance` valida `batchSize` y se añaden los tests: dos usuarios en un lote, `scheduleSyncMaintenance` con reloj falso (5 min y 24 h) y log sin datos de filas.
- [x] T021 [OPUS] (PU-15) Respetar `Retry-After` en 429 en el cliente de sincronización (`apps/app/lib/sync/`), con tope. Sin cambiar el sondeo ni añadir pasos al ciclo. Tests con reloj falso.
- [x] T022 [OPUS] (PU-16) Ciclo inmediato al recuperar la red tras arrancar sin ella e indicador de estado desde el arranque (`apps/app/lib/sync/`, `shell/`). Sin cambiar el sondeo; si se toca el planificador, anotarlo para T038.
- [x] T023 (PU-17) `_reordenar` captura los fallos de un `pull` simultáneo sin parpadear; se elimina `_color` de `group_form.dart` (usar `colorDeGrupo`); aviso de cierre de sesión en singular con 1 cambio (`profile_screen.dart`). Tests de cada uno.

## Bloque 5 — Resto de la 003 y diseño de grupos y tareas (PU-11, PU-12, PU-20, PU-21)

- [x] T024 [OPUS] (PU-11) Una `HH:MM` mal formada recibida del servidor descarta la fila con aviso y no aborta el ciclo (`apps/app/lib/sync/` y el mapeo de tareas). Test de `pull` con una fila mala y otra buena.
- [x] T025 (PU-12) Invalidar `deviceTimeZoneProvider` en `AppLifecycleState.resumed` y recalcular alarmas. Test con zona simulada.
- [x] T026 (PU-20) Pantalla de grupos (D17 de la 002): pista para reordenar, aviso al descartar con Esc/Atrás, estado vacío explicativo, "Reintentar" en el error de lectura local y nombre de los iconos del selector. Widget tests. Dynamic Color no.
- [x] T027 (PU-21) Pantallas de tareas (003 p.17 y 19 c-g): plural al borrar grupo, ayuda de "Solo esta", salir con cambios, diálogo de rechazos con acción útil, foco de la alta rápida (H4), texto "a las 01:00" (H5) y icono propio monocromo de la notificación (H7, solo recurso Android). Widget tests de lo comprobable.

- [x] T027b (PU-13) Declarar `503` (`service_unavailable`, `errorResponse`) en `refreshRoute` (`apps/api/src/auth/`), ejecutar `pnpm contrato` y `dart run swagger_parser`, y subir `openapi.json` y los modelos. Solo en refresh. Los tests de contrato y de modelos al día siguen en verde. Aprobado por el Director (2026-12-01).

## Bloque 6 — Cierre (PU-28)

- [x] T028 (PU-28) Escribir los guiones de las tareas `[MANUEL]` en `specs/pulido-tras-004/quickstart.md` (pasos, qué mirar, qué apuntar y dónde: `.claude/informes/pulido-tras-004/verificacion-manual.md`). Incluir el guion de SC-001 de la 001 con cronómetro y el de T015 de la 004 (ya descrito en su cierre).
- [x] T029 (PU-28) Batería completa local (API, app, typecheck, build, analyze, `pnpm contrato`, `swagger_parser` y `build_runner` sin diff, actionlint si se tocó un workflow), `git diff main` sin secretos y comprobación de que `lib/sync` solo cambió en T021, T022 y T024. Informe `t029-bateria-y-deuda.md`.
- [x] T030 (PU-28) Actualizar `CLAUDE.md` (instancia única, `API_BASE_URL` en release, ruta de la base local, regla de rutas con router real) y `specs/README.md` (estado de la pasada y lo que queda para Manuel).

## Bloque 7 — Correcciones tras la verificación manual y la revisión de seguridad (PU-29 a PU-32)

Origen: `.claude/informes/pulido-tras-004/verificacion-manual.md` y `seguridad-2026-12-02.md`. Este
bloque no toca el esquema de datos ni `lib/sync`. Los tests nuevos se ven fallar antes del arreglo.

- [x] T039 (PU-29, S1) Límite de tamaño del cuerpo en la API (`apps/api/src/app.ts`, y un módulo pequeño en `apps/api/src/lib/` si hace falta). `bodyLimit` de Hono como middleware global de 64 KB y un límite propio de 2 MB solo en `POST /api/v1/sync/push` (el global no debe aplicarse antes a esa ruta: montar el límite por ruta o excluirla). Al pasarse responde 413 con el sobre habitual (`errorBody('payload_too_large', 'El cuerpo de la petición es demasiado grande.')`), sin loguear el cuerpo; el 413 se registra como aviso, no como error. Aceptación: 413 por encima del límite y 2xx justo por debajo en las dos rutas. Tests (Vitest, `apps/api/test/`): (a) `POST /auth/register` con 64 KB + 1 devuelve 413 con el sobre y el cuerpo no llega a Zod; (b) con un cuerpo válido algo por debajo de 64 KB no devuelve 413; (c) `POST /sync/push` autenticado con más de 64 KB y menos de 2 MB no devuelve 413; (d) `push` con 2 MB + 1 devuelve 413; (e) `push` con 200 cambios con título de 200 y notas de 2000 caracteres (peor caso real) devuelve 200; (f) un cuerpo grande sin `Content-Length` (troceado) también da 413.
- [x] T040 (PU-29, S1) `deploy/Caddyfile`: `request_body { max_size 2MB }` dentro del bloque del dominio, con comentario de por qué (defensa en profundidad; la API aplica 64 KB y 2 MB en push). Aceptación: el Caddyfile valida con `docker run --rm -v "$PWD/deploy:/etc/caddy" caddy:2 caddy validate --config /etc/caddy/Caddyfile` (con `ACME_EMAIL` y `API_DOMAIN` de ejemplo) y `deploy/README.md` menciona el tope. No hay test automático; la validación se anota en el informe.
- [x] T041 (PU-29, S1) Contrato OpenAPI: **decisión del Director: no se declara el 413** (ver `decisiones.md`). Tarea de comprobación tras T039: `pnpm contrato` no produce diff en `packages/contrato/openapi.json` y `dart run swagger_parser` tampoco. Si hubiera diff, no se sube y se avisa al Director.
- [x] T042 (PU-30) Cuadrante con letra al 130 %: el texto de los bloques cortos no desborda (`apps/app/lib/features/schedule/day_timeline.dart` y `day_layout.dart`). Criterio: un bloque de 15 min con letra al 130 % no lanza `RenderFlex overflowed`; si el título no cabe se recorta con elipsis (`maxLines`, `TextOverflow.ellipsis`) y el título completo queda en `Semantics`/`tooltip`. Tests de widget (`apps/app/test/features/schedule/`) con `MediaQuery(textScaler: TextScaler.linear(1.3))`: (a) dos bloques contiguos de 15 min (16:26 y 16:42, títulos tipo "Alarma C") sin excepciones (`tester.takeException()` nulo); (b) un bloque de 30 min y otro de 60 con título largo, sin desbordes; (c) el título completo sigue disponible para accesibilidad (`find.bySemanticsLabel`).
- [x] T043 (PU-31) Cuadrante a 100 %: los bloques consecutivos en la misma columna se distinguen (`day_timeline.dart`, y `day_layout.dart` si afecta). Criterio: entre dos bloques que se tocan hay una separación visible (hueco de 1 a 2 dp o borde propio con el color de fondo) sin cambiar la hora que representan ni el reparto en columnas. Tests: (a) si cambia el cálculo en `day_layout`, los casos existentes de solapes y columnas no varían; (b) widget test con tres bloques contiguos en una columna (16:26, 16:42, 16:57, de 15 min) que comprueba con `tester.getRect` que `rect[i].bottom < rect[i+1].top` y que la parte superior sigue alineada con su hora. Se ejecuta con letra a 100 % y a 130 % (test parametrizado junto con T042).
- [ ] T044 (PU-32) Guion de T035 punto 1 en `specs/pulido-tras-004/quickstart.md`: la app detecta la sesión revocada al refrescar el token de acceso (hasta 15 min; 651 s en la prueba), así que las alarmas anteriores pueden sonar por diseño y solo las posteriores se cancelan. Aceptación: el texto coincide con el informe y con la decisión sobre S2. **Hecha por el Director al planificar.**
- [x] T045 (PU-32) Repetir la comprobación visual del cuadrante tras T042 y T043 (letra al 130 % y 100 %, bloques de 15 min contiguos) y anotar el resultado en `verificacion-manual.md` (sección T037). `[MANUEL]` si no hay emulador disponible.

## Con Manuel `[MANUEL]` (no bloquean; Desarrollo prepara el guion en T028)

- [ ] T031 [MANUEL] (PU-03) Dos arranques en Windows: el segundo trae al frente la ventana, también si está minimizada. Cierra V1.
- [ ] T032 [MANUEL] (S7) Volver a medir SC-001 de la 001 con cronómetro y un flujo conocido. Si supera 2 min de forma estable, revisar la UX del paso 2.
- [ ] T033 [MANUEL] (T015 de la 004, **antes del primer despliegue**) SC-003 y arranque en frío en su móvil Android (`flutter run -d <android> --profile -t benchmark/rendimiento_main.dart`). Marca T015 de la 004. Si no cumple, la optimización es lo primero de la siguiente pasada.
- [ ] T034 [MANUEL] (004 #7) Comprobar de oído el sonido de la notificación de Windows; si no suena, revisar `<audio>` (tarea nueva).
- [ ] T035 [MANUEL] (PU-09, PU-10, H6) En Android: caducar la sesión (cerrar sesión en todos desde otro dispositivo) y comprobar que no suena ninguna alarma; revocar y devolver el permiso de alarmas exactas y comprobar que se reprograman; TalkBack con los días de la semana (H6).
- [ ] T036 [MANUEL] (PU-07) En Windows con datos locales previos: tras actualizar, la base se migra y las tareas siguen; `Documents\taskillo.sqlite` ya no existe.
- [ ] T037 [MANUEL] (PU-18 a PU-25) Pasada visual en móvil y PC: tema oscuro, letra al 130 %, foco con teclado en Windows, bloques cortos y mes.
- [ ] T038 [MANUEL] (D4; **aplica**: T022 tocó `sync_scheduler.dart`) Repetir SC-001 de la 002: completar en el PC y verlo en el móvil, 3 medidas con el sondeo normal (cada una <= 30 s; referencia anterior 27,4 s como máximo), más 1 prueba de arranque sin red y recuperación (el ciclo debe lanzarse al volver la red, sin esperar al sondeo).

## Dependencias

T001 primero. T002 antes de los bloques 2 y 5 (protege las pantallas). T007 antes de T008, T026 y T027.
T016 incluye regenerar contrato y modelos; T029 comprueba que no quede diff. El resto es
independiente dentro de su bloque. En el bloque 7, T041 va después de T039; T043 después de
T042 (tocan el mismo widget) y T045 después de ambas. Se mantiene el orden de los bloques.
