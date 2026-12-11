# QA 005-diseno-interfaz · bloque 2 · 2026-12-10

**Resultado:** FAIL

Alcance: T006 a T009 (commits ece1b96, d82f6aa, 81c5692, 64e5419 y e53ec73 en la rama
`005-diseno-interfaz`, sin subir). Criterios: los de cada tarea en `tasks.md`, FR-004, FR-005
(navegación), FR-006, FR-016, FR-020, FR-021, FR-025, FR-026 y SC-003; research R1, R3 y R13;
tabla de rutas de `contracts/README.md`; láminas 5, 6, 9, 10 y 12-15.

Motivo del FAIL: un hallazgo grave (la marca "Sin subir" desaparece en cuanto el motor intenta
subir, también sin red: no cumple FR-021) y un hallazgo medio repetido (texto del indicador por
debajo de 4,5:1, que el guardia de contraste del bloque 1 no detectó).

## Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias** ("No issues found!").
- `flutter test --exclude-tags golden` (Windows, batería completa de la app): **992 aprobados,
  0 fallidos** ("All tests passed!").
- `scripts/goldens.sh --check` (Docker, Flutter 3.50.1): **8 goldens aprobados, 0 fallidos**
  (los 5 del bloque 1 más `sin_conexion_compacto`, `indicador_amplio` y `social_compacto`).
  Sin ficheros modificados después.
- `pnpm typecheck`: **sin errores** (apps/api y packages/contrato).
- CI del PR: **no comprobable** (rama sin subir). Queda como condición.

## FR-026 y alcance

- `git diff main --stat -- apps/app/lib/sync/sync_engine.dart apps/app/lib/sync/sync_scheduler.dart
  apps/api packages/contrato apps/app/lib/data/local apps/app/lib/data/generated
  apps/app/lib/domain/occurrences`: **vacío**. `main` local está al día con `origin/main`.
- T009 es solo lectura: `watchPendingTaskIds` es un `selectOnly(...).watch()` y hay un test
  ("no escribe en la cola"). `pendingTaskIdsProvider` solo envuelve ese flujo.
- Commits: ninguno lleva `Co-Authored-By` ni líneas de atribución; `.claude/settings.json` no
  está en ningún commit del bloque. Sin secretos en el diff.

## Criterios de aceptación

- [x] T006 / R3: `breakpoints.dart` con `windowClassFor` y test de 599/600/1099/1100.
- [x] T006 / R1 / FR-004: cinco destinos con `StatefulShellRoute.indexedStack` en el orden de R1,
  iconos `AppIcons.nav*` (relleno el elegido), barra inferior < 600 dp y raíl >= 600 dp con
  `TaskilloLogo` (`app_shell_test`: 400/800 dp y corte exacto en 600). Menú de la barra retirado.
- [x] T006 / contracts: `router_rutas_test.dart` cubre todas las filas de la tabla: `/`,
  `/sin-fecha` y `/plantillas` (hijas de `/`, con raíl, pestaña 0 y flecha atrás), `/cuadrante`,
  `/grupos`, `/social`, `/perfil` (cada una con su índice de pestaña), `/grupos/nuevo` y
  `/grupos/editar` (navegador raíz, raíl no alcanzable; sin grupo vuelve a la lista),
  `/tareas/nueva` y `/tareas/editar` (raíz; sin tarea vuelve a `/`), `/calendario` → `/`,
  `/tareas` → `/`, y las de acceso: con sesión `/cargando`, `/entrar`, `/registro`, `/olvide`
  llevan a Calendario; sin sesión `/entrar`, `/registro` y `/olvide` muestran su pantalla.
- [x] US1 escenario 5: barra a 400 dp, raíl con logo a 800 dp.
- [x] US1 escenario 6 / T007 / FR-016: `SocialScreen` sin estado, sin proveedores propios, sin
  red, sin botones ni campos en el cuerpo (`social_screen_test`), título como encabezado y
  golden compacto. Comparado con la lámina 9: textos e ilustración coinciden.
- [x] T007 / FR-006: `TopBar` en los cinco destinos; logo solo en Calendario, "Hoy" en
  Calendario y Cuadrante, indicador en todos (`app_shell_test`, "cada pestaña tiene su barra").
- [x] T008 / FR-020 / US6 escenario 5: cuatro iconos distintos, etiqueta semántica de botón,
  texto en amplio (1099 sin texto, 1100 con texto), explicación al tocar con pendientes, el
  diálogo de rechazos se mantiene, zona táctil >= 48 dp. Golden de amplio comparado con las
  láminas 12-15.
- [x] T008 / FR-021 (aviso): `OfflineNotice` ámbar bajo la barra de los cinco destinos con
  "Sin conexión · N cambios pendientes" (singular, plural y sin pendientes) y el texto de la
  lámina; no sale en los otros tres estados. Golden comparado con la lámina 10: coincide.
- [x] SC-003 (parcial): `app_shell_test` comprueba con contadores en cada rama que el estado se
  conserva al cambiar de pestaña. No hay prueba con las pantallas reales (hallazgo 4).
- [ ] **US6 escenario 6 / FR-021 (marca "Sin subir")**: la lectura de T009 deja de marcar la
  tarea en cuanto el motor intenta subir el cambio, aunque no haya red. Ver hallazgo 1.
- [ ] **FR-025 / SC-006 (contraste)**: "Sin conexión" en amplio, tema claro, a 4,24:1. Ver
  hallazgo 2.
- [x] FR-025 (resto en lo que toca al bloque): 48 dp en indicador y "Hoy"; etiquetas
  semánticas; textos en español. El aviso no tiene controles. Sin prueba de teclado
  (hallazgo 3).
- [x] Sin `Icons.*` en lo rediseñado del bloque (`app_shell.dart`, `sync_indicator.dart`,
  `offline_notice.dart`, `social_screen.dart`, `top_bar.dart`, `templates_screen.dart`). Siguen
  en el cuerpo de Calendario y Cuadrante, que se rediseñan en los bloques 3 y 4.

## Desviaciones declaradas por Desarrollo

1. **`closeStreamsSynchronously: true` en el arnés.** No oculta un problema de producción: la app
   nunca cierra la base (`AppDatabase` vive lo que el proceso; no hay `close()` en `lib/`), y el
   cuelgue venía del `Timer.run` de drift atrapado en el reloj simulado de `testWidgets`, que en
   ejecución real sí corre. La única diferencia con producción es que en los tests la consulta
   vigilada no se reutiliza si alguien se vuelve a suscribir enseguida (rendimiento, no
   comportamiento). Guardia anotado en `reglas-de-errores.md`. **Aceptada.**
2. **`TopBar.todayKey` y nuevos `AppIcons`.** Cambio mínimo y compatible; los iconos nuevos son
   `Symbols.*_rounded` como el resto. **Aceptada.**
3. **Sin fecha y Plantillas sin `TopBar` completa ni aviso.** Son subrutas, no destinos (FR-006
   habla de destinos); T015 y T022 las rehacen. **Aceptada**, con la condición 3 (Sin fecha no se
   puede abrir desde la interfaz hasta T011).
4. **Desmarcar un completado o borrar una excepción no marca su tarea.** La entrada de borrado no
   trae `payload` y la fila local ya no existe, así que no hay `taskId` que leer sin tocar el
   esquema ni la cola. El recuento del aviso sí la cuenta. **Aceptada como leve** (hallazgo 5):
   debe anotarse en `diferencias.md`.
5. **`TodayScreen` sin enlazar.** Código muerto con su test hasta el bloque 3. **Aceptada.**

## Hallazgos

1. **[grave]** La marca "Sin subir" desaparece al primer intento de subida, también sin red.
   `Outbox.watchPendingTaskIds()` (apps/app/lib/sync/outbox.dart) filtra `attempts = 0`, pero el
   motor llama a `markSent` (sube `attempts`) **antes** del `POST /sync/push`
   (`sync_engine.dart`, `_push`), y toda escritura local de tareas pide un ciclo a los 300 ms
   (`onLocalChangeProvider` → `notifyLocalChange` → `requestSync`) sin mirar si hay red. Sin
   conexión, el ciclo marca la entrada como enviada, el `POST` falla y la entrada sigue en la
   cola con `attempts = 1`: el recuento del aviso la cuenta, pero la tarea pierde la marca.
   Es justo el caso de US6 escenario 6 y de la lámina 10.
   - Pasos para reproducir: con sesión, quitar la red (o con el servidor caído); completar o
     editar una tarea; esperar más de 300 ms. Con código: encolar un `upsert` de una tarea,
     `markSent([seq])` sin borrar la entrada y leer `watchPendingTaskIds().first`.
   - Esperado: la tarea sigue en el conjunto mientras su cambio esté en la cola (hasta que el
     servidor responde y la entrada se borra), igual que el recuento. Obtenido: el conjunto sale
     vacío; el test "tras markSent desaparecen" de `outbox_test.dart` fija el comportamiento
     erróneo.
   - Origen: la redacción de R13 y del criterio de T009 ("sin enviar", "tras `markSent`
     desaparecen") no tiene en cuenta que `markSent` va antes del envío. Corrige **T009**: quitar
     el filtro `attempts = 0` (sigue siendo solo lectura y no toca el motor) y cambiar el test
     por "con `markSent` siguen; al borrarse la entrada (respuesta del servidor) desaparecen".
     El Director debe ajustar R13 y el texto de T009 en `tasks.md`.
   - Guardia propuesto: test en `test/sync/outbox_test.dart` (o en `sync_engine_test.dart`, con
     el adaptador que falla por red) que encola un cambio de tarea, ejecuta un ciclo fallido y
     comprueba que `watchPendingTaskIds` sigue conteniendo la tarea y que su tamaño coincide con
     lo que cuenta `watchPendingCount` para tareas.

2. **[medio] (repetido)** El texto "Sin conexión" del indicador en amplio, tema claro, tiene un
   contraste de **4,24:1** (`tokens.warning` `#B26A00` sobre `surface` `#FFFFFF` de la barra),
   por debajo del 4,5:1 de WCAG AA para texto normal (`labelLarge`, 14 sp, w500). Incumple SC-006
   y FR-025. "Sincronizado" (`#2E7D32`, 5,13:1) y "Error al sincronizar" (`#C62828`) sí pasan; en
   oscuro, los cuatro pasan. Es **repetido**: es el error de la regla del 2026-12-10 ("un token
   de color baja el contraste de texto"), cuyo guardia (`theme_contrast_test.dart`) no lo
   detectó porque prueba `warning` y `success` solo como componente (3:1), no como texto.
   - Pasos para reproducir: `sync_indicator.dart`, rama `SyncKind.offline` con `amplio`; ratio
     calculado con la fórmula de WCAG sobre los tokens de `theme.dart`.
   - Esperado: >= 4,5:1. Obtenido: 4,24:1.
   - Corrige **T008**: pintar el texto con un color de texto que pase (por ejemplo
     `onSurfaceVariant` u `onWarningSoft`, o un token `warningText` más oscuro) y dejar el icono
     en `warning` (3:1 basta). Aviso para T011: la etiqueta "Sin subir" de la lámina 10 va en
     ámbar y caería en lo mismo.
   - Guardia propuesto: en `theme_contrast_test.dart`, comprobar como **texto** (4,5:1 sobre
     `surface` y `tokens.page`, claro y oscuro) cada token que se use como color de texto
     (`success`, `warning`, `error`, `info`); y en `sync_indicator_test.dart`, los cuatro
     estados en amplio, claro y oscuro, con `expectLater(tester, meetsGuideline(textContrastGuideline))`.
     Anotarlo en `reglas-de-errores.md` como ampliación del guardia existente.

3. **[leve]** El indicador pasa a ser interactivo y no hay prueba de teclado (FR-025): que se
   llega con el tabulador desde la barra superior (orden: "Hoy", marca de rechazos si la hay,
   indicador) y que Intro o Espacio muestran la explicación. Por el código (`InkWell` enfocable
   dentro de `Semantics(excludeSemantics)`) debería funcionar.
   - Corrige T008 (o T031): widget test con `sendKeyEvent(LogicalKeyboardKey.tab)` hasta el
     indicador y `Enter`, comprobando el aviso flotante.

4. **[leve]** SC-003 solo se prueba con un armazón sintético (contadores). No hay prueba con las
   pantallas reales de que el modo y la fecha de Calendario y el día y el desplazamiento de
   Cuadrante se conservan al ir a otra pestaña y volver.
   - Corrige T012/T016 (o T031): test con `montarApp` que cambia modo y periodo en Calendario,
     día y scroll en Cuadrante, pasa por Grupos y vuelve.

5. **[leve]** Desviación 4 (desmarcar un completado o borrar una excepción no marca su tarea) no
   está anotada en `.claude/informes/005-diseno-interfaz/diferencias.md` (el fichero aún no
   existe). Corrige T009 o T011: anotarla, para que T033 la presente a Manuel.

Ningún otro hallazgo coincide con los del bloque 1 ni con `reglas-de-errores.md`.

## Condiciones abiertas

1. **CI del PR**: en el primer push, comprobar que el trabajo de la app pasa en GitHub Actions
   con los 8 goldens (heredada del bloque 1).
2. **Revisión de la corrección**: QA vuelve a revisar solo los hallazgos 1 y 2 (y el guardia del
   2) cuando Desarrollo los corrija.
3. **Sin fecha sin acceso desde la interfaz** desde T006 hasta T011 (el menú se retiró y el
   atajo llega en el bloque 3). No bloquea este bloque, pero el bloque 3 debe cerrarlo antes de
   cualquier PR a `main`.
4. Evidencias del bloque 1 (capturas del icono de la app) siguen pendientes para T033.

## Revisión de correcciones · 2026-12-10

**Resultado:** PASS

Revisados solo los hallazgos 1, 2 y 3 (commits `131f4b5`, `7520fa5` y `dcb1f7c`). Los hallazgos
4 y 5 quedan para T011/T012/T016/T031, como estaba previsto.

### Tests ejecutados

- `flutter analyze` (desde `apps/app`): sin problemas.
- `flutter test --exclude-tags golden`: 1005 aprobados, 0 fallidos.
- `scripts/goldens.sh --check`: 8 aprobados, 0 fallidos.
- `git diff --stat main -- apps/app/lib/sync/sync_engine.dart apps/app/lib/sync/sync_scheduler.dart apps/api packages/contrato apps/app/lib/data apps/app/lib/domain`:
  vacío. Motor, programador, API, contrato, esquema local y motor de ocurrencias sin cambios
  (FR-026, D4 de la 002).

### Hallazgos del informe

1. **Resuelto.** `watchPendingTaskIds()` ya no filtra `attempts = 0`; sigue siendo solo lectura.
   El test de `outbox_test.dart` ahora exige que la tarea siga tras `markSent` y salga al borrarse
   la entrada. Guardia nuevo en `sync_engine_test.dart`: ciclo con `push` fallido por red, la
   entrada queda con `attempts = 1`, la tarea sigue marcada y el número de tareas marcadas
   coincide con `watchPendingCount`. R13 y T009 reescritos en `research.md` y `tasks.md`.
   **Prueba del guardia:** volviendo a poner el filtro `attempts = 0` (sin commitear, revertido)
   fallan los dos tests (`sync_engine_test` "sin red, la tarea con cambios sigue en
   watchPendingTaskIds" y `outbox_test` "con markSent siguen; al borrarse la entrada
   desaparecen").
2. **Resuelto.** Token `warningText` (`#8A5300` en claro, `#FFB74D` en oscuro) para el texto
   "Sin conexión"; el icono sigue en `warning`. Los demás usos de `warning` en `lib/` son iconos
   (`AppNotice`, insignia de Social), donde 3:1 basta. Guardias: `theme_contrast_test.dart`
   prueba como texto (4,5:1) `success`, `warningText`, `error`, `info` y `onSurfaceVariant` sobre
   superficie y fondo de página, y `warningText` sobre `warningSoft`, en claro y oscuro;
   `sync_indicator_test.dart` aplica `meetsGuideline(textContrastGuideline)` a los cuatro estados
   en amplio, claro y oscuro. Fila añadida en `reglas-de-errores.md` como repetido con guardia
   ampliado. **Prueba del guardia** (sin commitear, revertido):
   - `warningText` con el color antiguo `#B26A00`: fallan `theme_contrast_test` ("tokens usados
     como texto", tema claro) y `sync_indicator_test` ("estado sin conexión: texto en amplio con
     contraste AA (tema claro)").
   - Indicador pintando el texto con `t.warning` en vez de `t.warningText`: falla
     `sync_indicator_test` (mismo test, tema claro).
3. **Resuelto.** Dos tests de teclado (Intro y Espacio) en `sync_indicator_test.dart`: con Tab el
   foco pasa por "Hoy", la marca de rechazos y el indicador, en ese orden; la tecla muestra la
   explicación con los cambios pendientes y no abre el diálogo de rechazos.

### Criterios de aceptación reabiertos

- [x] US6 escenario 6 / FR-021 (marca "Sin subir"): la tarea sigue marcada tras un ciclo fallido
  por red, hasta que la respuesta del servidor borra la entrada (tests de outbox y del motor).
- [x] FR-025 / SC-006 (contraste): "Sin conexión" en amplio a 6,33:1 en claro; los cuatro estados
  pasan `textContrastGuideline` en claro y oscuro.

### Hallazgos nuevos

Ninguno.

### Condiciones abiertas

1. **CI del PR**: comprobar en el primer push que el trabajo de la app pasa en GitHub Actions con
   los 8 goldens (heredada del bloque 1).
2. **Sin fecha sin acceso desde la interfaz** hasta T011: el bloque 3 debe cerrarlo antes de
   cualquier PR a `main`.
3. Hallazgos 4 (SC-003 con pantallas reales, T012/T016/T031) y 5 (desviación 4 en
   `diferencias.md`, T009/T011) siguen abiertos como leves.
4. Para T011: la etiqueta "Sin subir" de la lámina 10 debe usar `warningText`, no `warning`
   (el guardia de `theme_contrast_test` ya cubre `warningText` sobre `warningSoft`).
5. Evidencias del bloque 1 (capturas del icono de la app) siguen pendientes para T033.
