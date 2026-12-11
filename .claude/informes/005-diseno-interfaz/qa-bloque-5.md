# QA 005-diseno-interfaz · bloque 5 · 2026-12-11

**Resultado:** PASS

Alcance: T020 a T023 (commits `d3424ed`, `8046635`, `a8a796d` y `2cd8117`) y los dos arreglos del
QA del bloque 4 (`4a35c72`, hallazgo 2; `ee4190a`, hallazgo 6), con las diferencias 28 a 48 de
`diferencias.md`. Tests, análisis y goldens en verde. FR-026 se respeta y se cumplen todos los
criterios del bloque. Hay un hallazgo medio: desde Plantillas, la edición puede anclarse en una
ocurrencia con fecha original pasada y entonces no se puede guardar. Las reglas del agente no
hacen FAIL por un hallazgo medio, pero hay que corregirlo antes de cerrar la spec. Además, tres
hallazgos leves. Ninguno es grave ni repetido.

## Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias** ("No issues found!").
- `flutter test --exclude-tags golden` (Windows, toda la batería de la app): **1164 aprobados,
  0 fallidos** (1122 al cerrar el bloque 4). Incluye `test/alarms/` completo.
- `scripts/goldens.sh --check` (Docker, Flutter 3.50.1): **30 aprobados, 0 fallidos** (22 de
  antes y 8 nuevos: formulario arriba claro y oscuro, formulario abajo, Plantillas claro y oscuro,
  alcance claro y oscuro, borrado de grupo). Después del check no queda ningún fichero
  modificado. He comparado a ojo `formulario_abajo_claro`, `plantillas_claro` y
  `dialogo_alcance_claro` con las láminas 7, 6 y 11.
- `pnpm typecheck`: **sin errores** (apps/api y packages/contrato).
- Pruebas propias de QA, en la carpeta temporal de la sesión (fuera del repositorio, sin commit):
  - `nextPendingOccurrence` con una semanal de los lunes y el lunes 7-12 movido al jueves 10-12,
    con hoy el miércoles 9-12. Devuelve `date=2026-12-10` y `occurrenceDate=2026-12-07`
    (hallazgo 1).
  - Formulario a 360 × 800 dp con la letra al 130 %: Hoy, hora 23:00, 2 horas y "Días de la
    semana". No hay excepciones ni desbordes y se lee "Termina a las 01:00 del día siguiente".
    Los círculos miden 48 × 48, pero el D baja a una segunda línea (hallazgo 2).
- CI del PR: **no se puede comprobar** (la rama no está subida). Queda como condición.

## FR-026, alcance y commits

- `git diff --stat 4258571..2cd8117` sobre `packages/contrato`, `apps/api`,
  `apps/app/lib/data/local`, `apps/app/lib/data/generated`, `apps/app/lib/domain` y
  `apps/app/lib/sync`: **vacío**. Contra `main`, en `lib/sync` solo aparecen
  `offline_notice.dart`, `outbox.dart` (`watchPendingTaskIds`, de solo lectura) y
  `sync_indicator.dart`, todos del bloque 2 y ya aceptados.
- `watchRecurring()` (T022) es de solo lectura. Proyecta el `_watchSnapshot()` que ya existía
  (tareas, excepciones y completados) en `List<RecurringTask>` y no escribe nada. No cambian ni
  el esquema ni la cola. El data-model dice `Stream<List<LocalTask>>`: queda como condición para
  el Director.
- Las escrituras del formulario son las de siempre: `create`, `update`, `moveOnly` y `splitFrom`.
  `TaskValues` no cambia. `splitFrom` sigue rechazando fechas anteriores a hoy, y por eso el
  hallazgo 1 no corrompe datos.
- No hay `Icons.*` en lo rediseñado (`features/tasks`, `features/templates`, `features/schedule`,
  `alarms`, `delete_group.dart`). Quedan en `groups_screen.dart`, `group_form.dart` y
  `shared/widgets.dart`, que son del bloque 6.
- Commits: ninguno lleva `Co-Authored-By` ni líneas de atribución, y ninguno incluye
  `.claude/settings.json`.

## Alarmas (T023, FR-022): revisión a fondo

- **Cuándo y cómo se programan: sin cambios.** `reconcile`, `_programar`, `_ajustarExactas`,
  `reprogramarFuturas` y `recheckExactAlarms` no se tocan. En `alarm_scheduler.dart`, el resto
  del diff de `DesktopAlarmScheduler` es solo formato.
- **"Permisos ya pedidos":** `_pedirPermisosUnaVez` sigue igual. Marca
  `kAlarmPermissionsAskedKey` antes de pedir y solo una vez. Ahora pasa
  `beforeExactSettings: explainExactAlarms`.
- **Segundo plano:** `background.dart` crea el servicio con `askPermissions: false` y sin
  explicador, así que `_pedirPermisosUnaVez` nunca se llama. Además,
  `requestExactAlarmsExplained` con `explain == null` no abre los ajustes (hay test). Por ninguno
  de los dos caminos puede salir el diálogo ni abrirse los ajustes.
- **Windows:** `DesktopAlarmScheduler.requestPermissions` y `NoopAlarmScheduler` siguen vacíos y
  `canScheduleExact` sigue en `true`. Nunca hay diálogo.
- **Orden:** primero el permiso de avisos y después, solo si `canScheduleExact()` es falso, el
  diálogo. "Ir a ajustes" abre los ajustes y "Ahora no" o cerrarlo sin elegir no los abre. Los
  cuatro casos tienen test en `exact_alarm_dialog_test.dart`, y otro test comprueba que el
  servicio pasa su explicador al planificador (`alarm_service_test.dart`).
- **Router sin contexto:** `exactAlarmExplainerProvider` lee
  `routerDelegate.navigatorKey.currentContext` al llamarse y devuelve `false` si es `null` o no
  está montado. No hay excepción ni fuga. El cierre solo guarda la `ref` de un `Provider` que no
  es `autoDispose`. `showDialog` con el contexto del propio `Navigator` funciona porque
  `Navigator.of` lo reconoce. Ese camino no tiene test (hallazgo 3).
- No he podido probarlo en un Android real sin el permiso: queda como condición para T033.
- `debugPrint` solo escribe `runtimeType`, sin títulos ni datos.

## Criterios de aceptación

- [x] **US4 escenario 1 (atajos de fecha):** los cuatro atajos con la fecha completa debajo
  ("Miércoles, 9 de diciembre de 2026"). Tests en `task_form_test.dart` y golden
  `formulario_arriba_*`.
- [x] **US4 escenario 2 ("Termina a las…"):** "Termina a las 11:00", "Sin duración, es un aviso a
  esa hora" y el cruce de medianoche "Termina a las 01:00 del día siguiente". Tests (línea 387) y
  prueba propia a 360 dp.
- [x] **US4 escenario 3 (siete círculos, resumen, Desde y Hasta):** círculos de 48 × 48 con el
  nombre del día para el lector, resumen con `describeRule` y nota de los meses cortos en
  mensual. Tests y golden `formulario_abajo_claro`.
- [x] **US4 escenario 4 (selectores):** el de fecha en español con "L" en la primera columna y
  "Cancelar/Aceptar"; el de hora en esfera de 24 h, "Elige la hora de inicio" y sin AM/PM (test
  de la línea 832).
- [x] **US4, test independiente:** Revisar API del backend, hoy 09:00, 2 h, de lunes a viernes,
  15 minutos antes (08:45) y notas. Lo guardado coincide (`v.recurrenceDays == [1..5]`,
  `alarmOffsetMinutes == 15`, etc.).
- [x] **Solo título obligatorio, Intro guarda y validaciones:** tests "crear solo con título" e
  "Intro en el título guarda". Con el interruptor de hora encendido y vacío no se puede guardar.
  Al apagarlo se guarda sin hora. Los tests de solapamiento de la 004 siguen en verde.
- [x] **US7 escenario 1:** las cuatro reglas de la lámina con su horario y "Próxima: hoy / sábado
  12 / jueves 31", ordenadas por grupo. Con la de hoy completada sale "Próxima: mañana, jueves
  10".
- [x] **US7 escenario 2:** "En meses más cortos, el último día".
- [x] **US7 escenario 3:** al tocar se abre `/tareas/editar` con `estaYSiguientes`, anclado en la
  próxima pendiente y en la fecha original si se movió. En `router_rutas_test.dart` hay un caso
  nuevo. Ver el hallazgo 1 para el caso de una pasada movida al futuro.
- [x] **US7 escenario 4:** el atajo en amplio dice "1 tarea que se repite" o "N tareas que se
  repiten" (`atajo-plantillas-recuento`), y excluye las que se están borrando
  (`visibleRecurringProvider`).
- [x] **Casos límite de US7:** Plantillas vacía con su estado vacío, y una terminada con
  "Terminada", sin "Próxima" y sin `InkWell`. Con la letra al 130 % a 360 dp no desborda.
- [x] **US2 escenario 4:** "¿Qué quieres editar?" con dos tarjetas de 48 dp o más, la regla en
  palabras, `androidTapTargetGuideline` y `textContrastGuideline` (`edit_scope_dialog_test.dart`).
  Se conservan las claves `alcance-solo-esta`, `alcance-siguientes`, `alcance-pasada` y
  `alcance-cancelar`.
- [x] **US6 escenario 3:** "¿Qué hacemos con sus N tareas?" con los dos radios y el botón rojo
  "Borrar grupo" (`error`/`onError`, que el test de contraste del tema mide como texto de botón).
  Comprueban contraste y 48 dp en `group_form_test.dart`. Siempre se ofrece "Dejarlas sin grupo".
- [x] **US6 escenario 7 / FR-022:** el diálogo "Alarmas a la hora exacta" sale antes de abrir los
  ajustes, y "Ahora no" no los abre. Tests unitarios y de widget. Falta la prueba en un dispositivo
  real (condición para T033).
- [x] **"Cerrar sesión en todos":** diálogo con icono y acción en texto rojo. La clave
  `confirmar-cerrar-todos` se conserva. Con Cancelar no se llama a `/auth/logout-all`
  (`profile_screen_test.dart`).
- [x] **FR-011:** el menú no cambia en este bloque. Las claves de los diálogos se conservan y en
  `task_actions.dart` solo se añade `tarea:` al diálogo de alcance.
- [x] **FR-012, FR-015, FR-022:** cubiertos por los escenarios de arriba.
- [x] **FR-025:** círculos de 48 × 48 y las tarjetas del alcance de 48 dp o más.
  "L–V" y "S–D" tienen `semanticsLabel`. Los círculos son `InkResponse` con `Semantics` (botón con
  nombre, estado seleccionado y foco con teclado). A 360 dp el D salta de línea (hallazgo 2).
- [x] **FR-026:** ver arriba.
- [x] **SC-005:** el formulario (prueba propia) y Plantillas (test) a 360 dp con la letra al 130 %
  no tienen desbordes ni texto solapado.
- [x] **SC-006:** `textContrastGuideline` en los cuatro diálogos y el test de contraste del tema
  (`error` sobre todas las superficies y `onError` sobre `error`, en claro y oscuro). Hay goldens
  oscuros del formulario, Plantillas y el alcance.
- [x] **Arreglos del bloque 4:**
  - Hallazgo 2: `coloresDeBloque` devuelve el color del icono, oscurecido hasta 3:1. Lo prueban
    los 12 colores y "sin grupo" en claro y oscuro, y el test de la semana comprueba que se usa.
    Está anotado en `reglas-de-errores.md`.
  - Hallazgo 6: es la diferencia 28, con un motivo razonable (R4 de la 004).
- [x] **Diferencias 29 a 48:** todas son diferencias aceptables, no fallos. Las que cambian
  comportamiento (30, 31, 37, 42, 43 y 47) lo explican y coinciden con el código y los tests. La
  47 (cuándo sale el diálogo) cumple US6 escenario 7 al pie de la letra.

## Hallazgos

1. **[medio]** Plantillas ancla "esta y las siguientes" en una ocurrencia cuya fecha original ya
   pasó si se movió al futuro, y entonces no se puede guardar. `nextPendingOccurrence` devuelve la
   primera pendiente por **fecha efectiva**. El motor incluye las `MOVE` de fechas pasadas, así
   que una ocurrencia pasada movida a hoy o al futuro puede ser la próxima.
   `templates_screen.dart` pasa esa ocurrencia como ancla (`TaskEditRequest(ocurrencia: proxima,
   alcance: estaYSiguientes)`), y `splitFrom` lanza `ArgumentError` si `d` es anterior a hoy
   (`tasks_repository.dart`, línea 333). El formulario lo captura y dice "Esa ocurrencia ya no
   existe como era.". No se corrompe nada, pero desde Plantillas esa plantilla no se puede editar
   hasta que pase la ocurrencia movida. Rompe además la regla R6 (solo "esta y las siguientes"
   con fecha original de hoy o posterior), que el resto de la app aplica con `permiteSiguientes`.
   - Pasos: una semanal de los lunes. El miércoles 9-12, mover con "Solo esta" la del lunes 7-12
     al jueves 10-12. Abrir Plantillas: sale "Próxima: jueves 10" (correcto). Tocarla, cambiar el
     título y pulsar Guardar.
   - Esperado: se guarda desde la primera ocurrencia con fecha original de hoy o posterior (el
     lunes 14-12, o el jueves 10-12 si es de una ocurrencia no pasada). "Próxima" sigue mostrando
     el jueves 10.
   - Obtenido: "Esa ocurrencia ya no existe como era." y no se guarda. Lo he confirmado con la
     prueba propia (`occurrenceDate=2026-12-07` con hoy 9-12). `splitFrom` lo rechaza según el
     código.
   - Corrige: **T022**. Que el ancla de la edición sea la primera pendiente con `occurrenceDate`
     de hoy o posterior, separada de la que se muestra como "Próxima". Si no hay ninguna, la
     tarjeta no se toca o explica por qué.
   - Guardia propuesto: un test en `templates_screen_test.dart`, "una pasada movida al futuro sale
     como Próxima pero la edición se ancla en una ocurrencia de hoy o posterior", y otro que
     guarde con el repositorio real (o un `assert` en la pantalla de que
     `ocurrencia.occurrenceDate >= hoy`). Está relacionado con el hallazgo 4 del bloque 3 (faltaba
     el test de la `MOVE` pasada a futuro en "Próxima"), pero es otro error, así que no lo marco
     como repetido.

2. **[leve]** A 360 dp, el séptimo círculo (D) salta solo a una segunda línea. La lámina 7 los
   enseña en una fila. Siete círculos de 48 dp suman 336 dp y el formulario deja 328 (360 − 2 ×
   16). No hay texto cortado (SC-005 se cumple), pero se rompe la fila L–D en el ancho más común
   en Android. Además, ningún test del formulario prueba 360 dp con la letra al 130 % (el golden
   es de 400 dp).
   - Pasos: abrir "Nueva tarea" a 360 dp y elegir "Días de la semana".
   - Esperado: L–D en una fila con 48 dp de zona táctil. Obtenido: L–S en una fila y D debajo
     (D en `Rect(16, 378.8, 64, 426.8)`).
   - Corrige: T021 o T031. Por ejemplo, con 12 dp de margen lateral en compacto (7 × 48 = 336 =
     360 − 24). Si no se cambia, que se anote como diferencia para T033. Añadir un test del
     formulario a 360 dp con la letra al 130 % que compruebe que los siete círculos tienen la
     misma `dy`.

3. **[leve]** No hay test del camino de `exactAlarmExplainerProvider` sin contexto del router.
   Si el diálogo no se puede mostrar (no hay contexto), la marca "permisos ya pedidos" ya se ha
   gastado y la explicación no vuelve a salir: las alarmas quedan inexactas sin que el usuario lo
   sepa. Antes de T023, en ese caso, se abrían los ajustes igualmente. Es improbable, porque la
   primera pasada llega con sesión y la app en pantalla, tras 1 s de espera.
   - Corrige: T023. Añadir un test con un `ProviderContainer` sin `MaterialApp.router` montado:
     el explicador devuelve `false` sin lanzar. Valorar no gastar la marca cuando no se pudo
     mostrar.

4. **[leve]** Una plantilla cuya próxima pendiente cae fuera del horizonte de 400 días sale como
   "Terminada" sin estarlo. Pasa con una regla que empieza dentro de más de 400 días o con todas
   las ocurrencias del horizonte saltadas con `SKIP`. Es raro y no rompe nada, salvo que la
   tarjeta no se puede tocar.
   - Corrige: T022 (opcional). Decidir "Terminada" con `recurrenceEndDate < hoy` (o sin
     ocurrencias desde hoy hasta `recurrenceEndDate`) en lugar de "no hay próxima en 400 días".

## Condiciones abiertas

- **Hallazgo 1** corregido (T022) y revisado por QA antes de cerrar la spec.
- **CI del PR en verde** al subir la rama (analyze, tests, goldens en Linux, modelos y drift al
  día).
- **FR-022 en un Android real** sin el permiso de alarmas exactas: primera alarma → diálogo →
  "Ir a ajustes" abre "Alarmas y recordatorios". Con "Ahora no", no se abre nada y no vuelve a
  salir. Para T033.
- **Director:** actualizar `specs/005-diseno-interfaz/data-model.md`. `recurringTasksProvider` /
  `watchRecurring()` devuelven `List<RecurringTask>` (tarea, excepciones y completados del
  motor), no `List<LocalTask>`. Añadir `visibleRecurringProvider`.
- Siguen abiertas las condiciones del bloque 4 (FR-025 a 360 dp en la cabecera de la semana,
  T031).
- Las skills de apoyo no se han lanzado enteras. Para las pantallas se han aplicado los puntos de
  `impeccable/reference/audit.native.md`: etiquetas, escala de texto, zonas táctiles, contraste,
  tema oscuro y conjunto de iconos. No he cargado `security-audit` porque el bloque no toca
  autenticación, sesiones, privacidad, sincronización ni despliegue. El permiso de alarmas es
  local y no cruza ninguna frontera de confianza.
