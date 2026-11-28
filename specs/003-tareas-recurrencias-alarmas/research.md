# Research · 003-tareas-recurrencias-alarmas

Decisiones de diseño de la spec 003, con su porqué y las alternativas descartadas. Planificado
por el Director con **Opus** (esquema de datos, motor de recurrencias y sincronización).
Las decisiones marcadas **(provisional)** esperan confirmación de Manuel; el plan está hecho
para que cambiarlas cueste poco (ver "Cómo cambiarla" en cada una).

Punto de partida: el motor de la 002 (`specs/002-grupos-y-sincronizacion/research.md` R1–R15
y `data-model.md`, "Cómo añadir una tabla sincronizable"). Esta spec **no cambia el
protocolo** (FR-013): añade entidades al registro y ganchos internos del servidor.

## R1. Ids deterministas para excepciones y completados (UUIDv5)

- **Decisión:** el id de una excepción y el de un completado no es un UUIDv7 aleatorio sino
  un **UUIDv5** derivado de la tarea y la fecha original:
  `id = uuidv5(NS_TASKILLO, "<tipo>:<taskId>:<occurrenceDate>")`, con `tipo` =
  `exception` | `completion`, `taskId` en minúsculas canónicas y la fecha `YYYY-MM-DD`.
  `NS_TASKILLO` es una constante fija (en `data-model.md`). El servidor **rechaza**
  (`validation_error`) un cambio cuyo id no coincide con el derivado.
- **Porqué:** `UNIQUE (task_id, occurrence_date)` es la regla de idempotencia (FR-009,
  SC-005). Con ids aleatorios, dos dispositivos sin conexión que completan la misma
  ocurrencia generan dos ids distintos para la misma clave única: el servidor tendría que
  "fusionar" filas con ids diferentes y el cliente cambiar el id de una fila local, algo que
  el protocolo de la 002 no contempla. Con el id derivado, los dos dispositivos escriben **la
  misma fila**: el segundo `upsert` es `unchanged` o `conflict` (gana el último), sin cambiar
  el protocolo. Lo mismo para dos excepciones de la misma ocurrencia.
- **Desmarcar y volver a marcar** la misma ocurrencia reutiliza el id: por eso completados y
  excepciones usan la política **`revive`** del registro (R2). Las tareas siguen con
  `tombstone`.
- **Alternativas:** UUIDv7 + `ON CONFLICT (task_id, occurrence_date)` en el servidor (obliga
  a reescribir ids en el cliente: cambio de protocolo); clave primaria compuesta (rompe el
  registro genérico, que trabaja por `id`).
- **Desviación de la constitución** ("los IDs se generan en el cliente, UUIDv7"): se siguen
  generando en el cliente, pero con v5 en estas dos tablas. Justificada en "Complexity
  Tracking" del plan.

## R2. Ganchos internos del registro de entidades (servidor)

El registro de la 002 (`src/sync/entities.ts`) tiene `validate(tx, userId, input)`. La 003
lo amplía con ganchos opcionales que `push.ts` llama en este orden, **sin cambiar el
protocolo** (mismos estados, mismas respuestas):

1. `inputSchema.safeParse` (como hoy).
2. `normalize?(tx, userId, id, input) → input`: ajustes con la BD o el reloj del servidor.
   - `task`: si `groupId` no es un grupo **vivo del mismo usuario**, se guarda `null`
     (D18 de la 002, punto 3 de "Borrado de un grupo"). No revela si el grupo existe en otra
     cuenta: el resultado es el mismo que si no existiera.
   - `taskCompletion`: `completedAt = min(completedAt, now())`.
3. `validate?(tx, userId, id, input)` (se le añade el `id`):
   - `taskException` y `taskCompletion`: el id es el derivado (R1); la tarea existe, es del
     usuario y no está borrada (si no, `rejected` con código **`task_gone`**, el mismo para
     "no existe", "es de otra cuenta" y "está borrada", para no revelar nada: principio II).
   - `taskException`: la tarea es recurrente (si no, `validation_error`); en `MOVE`, una
     duración efectiva exige hora de inicio efectiva.
4. Comparación `sameContent` sobre la entrada **ya normalizada** (si no, una tarea con un
   grupo borrado nunca sería `unchanged`).
5. `onDeleted?(tx, userId, id)`: efectos de un `delete` aplicado, en el mismo `SAVEPOINT`:
   - `taskGroup`: `UPDATE tasks SET group_id = NULL WHERE group_id = $id AND user_id = $u
     AND deleted_at IS NULL`. Red de seguridad para las tareas del grupo que el dispositivo
     que borra no conocía (creadas en otro sin conexión): pasan a "sin grupo" y llegan a
     todos por el `pull`.
   - `task`: `UPDATE task_exceptions SET deleted_at = now() WHERE task_id = $id AND
     user_id = $u AND deleted_at IS NULL` (caso límite "borrar una recurrente borra sus
     excepciones"). Los completados **no** se tocan: quedan ocultos porque su tarea no
     existe en ningún cliente (caso límite "oculta sus completados"; el historial servirá a
     la Fase 3).
   Las filas tocadas por la cascada pasan por `sync_touch()` (nueva `version` y
   `server_seq`) y llegan en el siguiente `pull`; el resultado del `push` solo lleva la
   fila principal, como hoy.
- **Porqué:** son reglas de la entidad, no del protocolo; caben en el registro genérico y la
  purga y el `pull` no cambian.
- **Alternativa descartada:** cascadas en disparadores de la BD (más difíciles de probar y
  de leer; mezclan lógica de producto con el disparador común de la 002).

## R3. Motor de ocurrencias: uno por lado, misma batería de casos

- **Decisión:** dos módulos puros sin E/S ni zonas horarias:
  - TypeScript: `apps/api/src/occurrences/engine.ts`.
  - Dart: `apps/app/lib/domain/occurrences/engine.dart` (con un tipo propio `LocalDate`
    y minutos del día para la hora; nunca `DateTime` local, que arrastra la zona del
    sistema).
  - Casos compartidos en **`packages/contrato/casos/ocurrencias.json`**, que leen los tests
    de los dos lados (Vitest y `flutter test`). Un caso nuevo se añade **solo** ahí.
- **Algoritmo** (§5.3 de la especificación, detallado en `data-model.md`, "Motor de
  ocurrencias"): candidatos = fechas originales de la regla dentro del rango ∪ fechas
  originales de las excepciones `MOVE` de la tarea que son ocurrencias válidas; se aplica la
  excepción (`SKIP` quita, `MOVE` sustituye fecha, hora o duración); se queda lo que cae en
  el rango; se unen las puntuales; se marca `done`.
- **Una excepción sobre una fecha que ya no es ocurrencia** (la plantilla se editó después)
  se ignora: nunca crea una ocurrencia que la regla no tenga.
- **Dos modos de rango:** `belongs` (la ocurrencia empieza en el rango: lista del día,
  completado, alarma) y `touches` (la ocurrencia ocupa algún minuto del rango: incluye las
  del día anterior que cruzan la medianoche; lo usará el cuadrante de la 004). El fin es
  exclusivo: 00:00 + 1440 min termina a las 00:00 del día siguiente y no lo "toca".
- **Orden de salida** fijado (los casos lo comprueban): fecha efectiva; hora de inicio con
  las "sin hora" al final; `taskId`; `occurrenceDate`.
- **El servidor no usa el motor en la 003** (lo usarán widget, rankings y cuadrante de amigos
  en fases posteriores), pero existe y pasa los casos (FR-008, SC-002).
- **Alternativas:** un solo motor compartido (imposible: no compartimos código, principio
  VIII); casos duplicados en cada lado (se desincronizan); guardar ocurrencias (lo prohíbe
  la constitución).

## R4. Hora de reloj, fechas y cambio de hora

- **Formato en el contrato:** fechas `YYYY-MM-DD`; horas `HH:MM` (precisión de minuto, de
  `00:00` a `23:59`). En PostgreSQL, `date` y `time` con segundos a cero (`CHECK`).
- **Duración en minutos de reloj:** el fin es `inicio + duración` en aritmética de reloj
  (23:00 + 120 min = 01:00 del día siguiente). Un día de cambio de hora no altera el fin de
  reloj (01:30 + 120 min = 03:30 aunque solo pasen 60 min reales). Coherente con la "hora de
  reloj" de la constitución y con el cuadrante, que dibuja horas de reloj.
- **El motor no conoce zonas horarias.** "Lunes a las 9:00" es 09:00 antes y después del
  cambio de hora (US2-3): los casos de cambio de hora del JSON comprueban exactamente eso en
  los dos lados.
- **La zona solo entra al programar alarmas** (constitución): `toInstant(fecha, hora, zona)`
  en Dart con el paquete `timezone`. Reglas, con tests:
  - hora inexistente (salto de primavera, 02:30 en `Europe/Madrid` el último domingo de
    marzo) → se adelanta la duración del salto (03:30);
  - hora ambigua (otoño, 02:30 dos veces) → el **primer** instante (horario de verano).

## R5. Completado de tareas no recurrentes

- **Decisión:** una tarea puntual o "Sin fecha" está hecha si tiene **algún** completado no
  borrado. Al completarla se crea el completado con `occurrenceDate` = `scheduledDate` (con
  fecha) o la fecha de hoy en la zona del usuario ("Sin fecha"). Desmarcar borra todos sus
  completados vivos.
- **Porqué:** `occurrence_date` es `NOT NULL` (§5.2) y una tarea "Sin fecha" no tiene
  fecha; y si una puntual completada se cambia de día, debe seguir hecha.
- **Caso límite aceptado:** dos dispositivos sin conexión que completan una "Sin fecha" en
  días distintos dejan dos completados; la tarea sigue "hecha" y desmarcar borra los dos.
  SC-005 habla de la misma ocurrencia, que sí deja uno.

## R6. Edición de recurrentes: "solo esta" y "esta y las siguientes"

- **"Solo esta"** (FR-006, US3-4): crea o actualiza la excepción `MOVE` de esa ocurrencia
  (id derivado). Solo permite cambiar **fecha, hora de inicio y duración** (lo que admite
  `task_exceptions`); el resto de campos se muestran desactivados con la indicación "Para
  cambiar esto, edita esta y las siguientes". Si los valores vuelven a ser los de la
  plantilla y la fecha original, se borra la excepción (la ocurrencia queda como era).
  Una excepción `MOVE` no puede quitar la hora de una ocurrencia (`NULL` = la de la
  plantilla): limitación aceptada.
- **"Saltar"** (`SKIP`): acción directa sobre la ocurrencia, con "Deshacer" (borra la
  excepción; posible porque las excepciones son `revive`).
- **"Esta y las siguientes" desde el día D** (US3-3): en **una** transacción local:
  1. Si `D` es la fecha de inicio de la plantilla, se edita la plantilla en su sitio (no hay
     ocurrencias anteriores que conservar).
  2. Si no: la plantilla original pasa a `recurrenceEndDate = D − 1`; se crea una tarea
     nueva (UUIDv7) con los valores del formulario, `recurrenceStartDate = D` y el fin
     original (o el que se edite).
  3. Excepciones de la original con fecha ≥ D: **se borran** (provisional, R6-b).
  4. Completados de la original con fecha ≥ D (p. ej. la de hoy ya hecha): se **pasan** a la
     nueva (se crea el completado con el id derivado de la nueva y se borra el antiguo). No
     es provisional: perder "hecho hoy" al editar sería un fallo.
  5. Alarma: la nueva hereda la del formulario, que se abre con la alarma de la original
     (provisional, R6-b).
- **"Esta y las siguientes" solo se ofrece si D es hoy o posterior.** En una ocurrencia
  pasada solo hay "solo esta": cerrar la plantilla en D < hoy reescribiría ocurrencias
  pasadas, que la constitución prohíbe. Nunca existe "todas, incluidas las pasadas"
  (US3-5).
- **R6-b (provisional, pregunta 4 de Manuel):** se hereda la alarma (prellenada y editable
  en el mismo formulario) y **no** se arrastran las excepciones futuras (se borran). Motivo:
  "esta y las siguientes" suele cambiar hora o días, y un `MOVE` futuro calculado sobre la
  regla antigua deja de tener sentido o cae en una fecha que la regla nueva ya no tiene.
  **Cómo cambiarla:** `TasksRepository.splitFrom(...)` recibe `carryFutureExceptions`
  (por defecto `false`); con `true` copia las excepciones ≥ D a la nueva plantilla (ids
  derivados de la nueva). Para no heredar la alarma basta con vaciarla al prellenar el
  formulario. Un test cubre cada valor del parámetro.

## R7. Borrar un grupo con tareas, y "Deshacer" (F1, D18 de la 002)

- **Pregunta** (M02, FR-002 de la 002): si el grupo tiene tareas vivas, diálogo "¿Qué hacemos
  con sus N tareas?" con dos opciones, **"Dejarlas sin grupo"** y **"Borrarlas también"**,
  más "Cancelar". Sin tareas, no hay diálogo.
- **(provisional, pregunta 3 de Manuel):** "Dejarlas sin grupo" **preseleccionada** (es la
  opción que no destruye nada y la que se ejecuta con Intro). **Cómo cambiarla:** constante
  `kOpcionPorDefectoAlBorrarGrupo` (`dejarSinGrupo` | `borrar` | `ninguna`); con `ninguna`
  el botón de confirmar queda desactivado hasta elegir.
- **Escritura** (fijada en la 002): en **una** transacción local, **primero** los cambios de
  `task` (un `upsert` con `groupId = null` o un `delete` por tarea, y en el `delete` los de
  sus excepciones) y **después** el `delete` del grupo. El servidor hace el resto (R2).
- **"Deshacer" = escritura diferida.** El borrado en el servidor es definitivo (tombstone),
  así que no se puede deshacer una vez subido. Por eso la app **no escribe nada durante la
  ventana de "Deshacer"** (SnackBar de 6 s): un `PendingDeletions` en memoria oculta de las
  vistas el grupo (y sus tareas si se eligió borrarlas) y, al acabar la ventana, escribe la
  transacción. Se confirma antes de tiempo si empieza otro borrado, si la app pasa a
  `hidden`/`paused`/`detached` o al cerrar sesión (antes del ciclo de 5 s). "Deshacer" solo
  cancela. Si la app muere dentro de la ventana, el borrado no ocurre: el grupo reaparece,
  sin pérdida de datos.
- **El mismo mecanismo** sirve para borrar una tarea (con "Deshacer", sin diálogo de
  confirmación, fricción cero). Sin grupo con tareas y sin diálogo, el grupo vacío también
  se borra con "Deshacer" en vez de con la confirmación actual de la 002 (T018 de la 002 se
  ajusta).
- **Alternativas:** escribir al momento y "deshacer" recreando el grupo con otro id (las
  tareas borradas no se pueden resucitar: tombstone); retrasar la subida en la cola (cambia
  la cola genérica de la 002).

## R8. Aviso de cambios rechazados (F2, D10 de la 002)

- **Decisión (mínimo):** el motor ya registra el código de cada `rejected`. Además, antes de
  borrar la entrada de la cola, publica en `SyncRejections` (memoria, máximo 20) la entidad,
  una etiqueta legible sacada del `payload` de la entrada (título o nombre) y el código. El
  indicador de sincronización muestra una marca de aviso con "N cambios no se pudieron
  guardar"; al pulsarlo, un diálogo los lista en español ("La tarea «X» no se pudo guardar:
  la tarea ya no existe") con "Entendido", que vacía la lista.
- **Textos por código:** `validation_error` → "datos no válidos"; `task_gone` → "la tarea
  ya no existe"; `id_conflict` → "conflicto de identificador"; otro → "error del servidor".
- **No añade pasos al ciclo** (D4): se publica dentro del tratamiento de resultados que ya
  existe. No se persiste entre reinicios (mínimo pedido).

## R9. Alarmas

**Arquitectura** (`apps/app/lib/alarms/`):

1. `alarm_planner.dart` (puro, tests primero): a partir de las ocurrencias del motor en
   modo `belongs` del día anterior a hoy hasta hoy + 15 (cubre alarmas "N minutos antes" que
   caen el día anterior), calcula las alarmas deseadas: ocurrencias **no hechas** con alarma;
   instante = `toInstant(fecha efectiva, hora efectiva, zona) − offset` o
   `toInstant(fecha efectiva, alarmTime, zona)`; se quedan las de `ahora < instante ≤
   ahora + 14 días`, ordenadas, **las 400 primeras** (en todas las plataformas, por
   sencillez). Clave = `(taskId, occurrenceDate)`.
2. `alarm_service.dart`: compara lo deseado con la tabla local **`scheduled_alarms`** (no
   se sincroniza) y solo cancela o programa las diferencias (id de notificación = id
   autoincremental de la tabla; si cambian instante o texto se reprograma con el mismo id).
   Nunca "cancelar todo y volver a programar" en cada sincronización.
3. `AlarmScheduler` (interfaz) con dos implementaciones:
   - **Android:** `flutter_local_notifications` `zonedSchedule` con
     `AndroidScheduleMode.exactAllowWhileIdle`; si no hay permiso de alarmas exactas,
     `inexactAllowWhileIdle` y un aviso discreto en el formulario. Canal "Alarmas de
     tareas" de importancia alta; visibilidad `private` en la pantalla de bloqueo. El plugin
     reprograma tras reiniciar (`RECEIVE_BOOT_COMPLETED`).
   - **Escritorio (Windows):** **temporizador propio en el proceso**: un `Timer.periodic`
     de 20 s revisa `scheduled_alarms` y muestra la notificación (`show`) de las que han
     vencido hace menos de 15 min (las más antiguas, por suspensión del PC, se descartan sin
     sonar). No se usan notificaciones programadas del sistema.
     **Porqué:** el sistema las mostraría con la app cerrada y, si la ocurrencia se completa
     en el móvil mientras el PC está apagado, sonaría una alarma de algo hecho (contra
     US5-2). Con el temporizador, "app cerrada = no suena" (US5-5) y la cancelación siempre
     está al día. Un `Timer` largo tampoco sirve: tras suspender el PC se retrasa.
4. **Disparadores de la reprogramación** (todos fuera del ciclo de sincronización, D4):
   al abrir la app con sesión; cambios en las tablas `tasks`, `task_exceptions` y
   `task_completions` (stream de actualizaciones de `drift`, agrupado 1 s: cubre las
   escrituras locales **y** las filas que trae el `pull`, es decir "tras cada
   sincronización"); cambio de zona horaria; cada 6 h mientras la app está abierta (la
   ventana de 14 días avanza); y una vez al día en segundo plano en Android (R9-b).
   Completar una ocurrencia escribe un completado → la reprogramación cancela su alarma
   (FR-012).
5. **Permisos (US5-3):** al guardar la primera tarea con alarma en Android se piden
   `POST_NOTIFICATIONS` (Android 13+) y `SCHEDULE_EXACT_ALARM` (Android 12+;
   `requestExactAlarmsPermission()` abre los ajustes). Una preferencia local recuerda que ya
   se pidió. Negarlo nunca impide guardar.
6. **Cerrar sesión o entrar con otro usuario:** se cancelan todas las notificaciones y se
   vacía `scheduled_alarms` en la misma operación que borra la base local (no deben sonar
   tareas de otra cuenta). La sesión caducada no toca las alarmas (los datos se conservan).
- **R9-b. Una vez al día en segundo plano (Android):** `workmanager` con una tarea periódica
  de 24 h que abre la base local (drift con `shareAcrossIsolates`), ejecuta solo el
  planificador y el servicio de alarmas, y termina. **No sincroniza** (sin red en segundo
  plano en la Fase 1; el push FCM es de la Fase 2). En Windows no hay segundo plano: el
  temporizador de 6 h cubre la app abierta.
- **R9-c. PC: bandeja del sistema (provisional, pregunta 2 de Manuel).** En esta spec basta
  con la app **abierta o minimizada en la barra de tareas**: no se añade icono en la bandeja
  ni "cerrar a la bandeja". Lectura de US5-5: "minimizada" cumple; "cerrada" no suena.
  **Cómo cambiarla:** el temporizador de escritorio no depende de la ventana; una tarea
  aparte añadiría `tray_manager` + `window_manager` (gratuitos, MIT) para interceptar el
  cierre y ocultar la ventana en la bandeja, sin tocar `alarms/`.
- **Alternativas descartadas:** `android_alarm_manager_plus` para la renovación diaria (más
  configuración nativa que `workmanager` para lo mismo); alarmas exactas para la renovación
  (gasto de batería); un servicio de Windows aparte (la spec lo excluye).

## R10. Zona horaria del usuario

- **Decisión:** todas las tareas usan `users.timezone` (no hay zona por tarea, como en §5.2).
  La app la lee del perfil guardado en local (`ProfileCache`); si no lo hay, la del
  dispositivo (`flutter_timezone`).
- **(provisional, pregunta 1 de Manuel): cambiar la zona afecta a todas las tareas**, que
  mantienen su hora de reloj; las alarmas se reprograman con la zona nueva (caso límite de la
  spec). **Cómo cambiarla:** toda conversión pasa por `zoneFor(task)` en
  `alarms/alarm_planner.dart`, que hoy devuelve la zona del usuario. "Solo en las nuevas"
  sería una columna `tasks.timezone` (migración + campo del contrato) y cambiar esa función;
  ni el motor ni el servicio de alarmas cambian.
- **Cómo cambia la zona:** hoy no hay forma (se fija en el registro). Para que el caso límite
  se pueda usar y probar, `PATCH /me` acepta `timezone` (opcional, validada como en el
  registro, identificador IANA canónico) y la pantalla de perfil muestra "Zona horaria: X";
  si la del dispositivo es distinta, ofrece "Usar la de este dispositivo (Y)". Sin selector
  completo de zonas (YAGNI). Cambio de contrato decidido aquí.
- **"Hoy"** para la app (lista, completar "Sin fecha", alarmas) es la fecha actual en la
  zona del usuario.

## R11. Dependencias nuevas (principio IV)

Todas gratuitas, de código abierto y sin servicio de pago detrás:

| Paquete | Dónde | Licencia | Para qué |
| :--- | :--- | :--- | :--- |
| `flutter_local_notifications` | app | BSD-3 | notificaciones locales en Android y Windows |
| `timezone` | app | BSD-2 | base de datos IANA para `toInstant` y `zonedSchedule` |
| `workmanager` | app (Android) | MIT | renovación diaria en segundo plano |

`flutter_timezone` ya está (001). En la API ninguna: UUIDv5 con el paquete `uuid` que ya
está; en Dart, `uuid` también tiene v5. **Riesgo:** las notificaciones de Windows de
`flutter_local_notifications` necesitan identidad de app (AUMID y GUID) y su soporte en apps
sin empaquetar MSIX debe comprobarse al empezar el bloque 5. **Alternativa preparada:**
`local_notifier` (MIT, sin empaquetar) detrás de la misma interfaz `AlarmScheduler`; y, si
ninguna funciona, aviso dentro de la app con sonido del sistema. Cualquiera de las tres es
0 €. Si Desarrollo encuentra algo de pago o con riesgo de coste, para y avisa.

## R12. Límites y validación

| Campo | Regla |
| :--- | :--- |
| `title` | 1–200 caracteres tras recortar |
| `notes` | `null` o 1–2000 caracteres (vacío → `null`). Con 2000 caracteres, 100 cambios por `push` (lotes del cliente) caben en 1 MiB |
| `startTime` / `alarmTime` | `HH:MM`; exigen fecha o recurrencia |
| `durationMinutes` | 1–1440; exige `startTime` |
| `alarmOffsetMinutes` | 0–1440; exige `startTime`. La interfaz ofrece 0, 5, 10, 15, 30, 60, 120 y 1440 |
| `alarmTime` | exige **no** tener `startTime` (FR-010); nunca junto a `alarmOffsetMinutes` |
| Alarma | exige fecha o recurrencia (una "Sin fecha" no puede sonar) |
| `recurrenceType` | `DAILY` (días `null`), `WEEKLY` (1–7 días distintos entre 1 y 7, ordenados), `MONTHLY` (exactamente un día entre 1 y 31) |
| `recurrenceEndDate` | ≥ `recurrenceStartDate` |
| `scheduledDate` | `null` si hay recurrencia |

La API normaliza (recorta, ordena y quita repetidos de `recurrenceDays`, `notes` vacía →
`null`); la BD tiene los `CHECK` como red de seguridad; la app valida lo mismo antes de
guardar. Mensual con varios días no se admite (la spec pide "un día concreto de cada mes").

## R13. Pantallas de la 003 y frontera con la 004

- La 004 hace la lista del día, el calendario, el cuadrante y la bandeja "Sin fecha"
  definitiva. La 003 necesita **lo mínimo para crear, ver, completar y editar**: una
  pantalla **Tareas** (`/tareas`, acceso desde inicio) con:
  - campo de alta rápida arriba (título + Intro = tarea "Sin fecha"; SC-001);
  - sección **"Sin fecha"** (FR-002, US1-1);
  - sección **"Próximas"**: ocurrencias de hoy a hoy + 60 días agrupadas por día, con la
    casilla de completar (un toque), color del grupo y hora; permite comprobar SC-003 a
    ojo;
  - acciones por ocurrencia: completar/desmarcar, saltar, editar, borrar.
- Los componentes (`TaskTile`, formulario, diálogo de alcance, `PendingDeletions`) quedan en
  `features/tasks/` para que la 004 los reutilice al montar la lista del día.

## R14. Restricciones heredadas de la 002

- **D4:** no se toca `kPullInterval` (25 s) ni se añaden pasos al ciclo. Las entidades nuevas
  solo añaden filas al `pull` y al `push` existentes; la reprogramación de alarmas y los
  avisos van fuera del ciclo. Se vuelve a medir "completar en el PC se ve en el móvil en
  menos de 30 s" en la verificación final (criterio §6.3 que la 003 completa).
- **A1 (`_renovar`):** no entra; sigue en la pasada de pulido salvo que se repita en uso
  real (condición de adelanto del cierre de la 002).
- **D20:** SC-004 de la 002 se mide en Android con la 004, no aquí.
- **`kSyncSchemaVersion` 1 → 2:** al actualizar la app, resincroniza desde 0 conservando lo
  pendiente (mecanismo de la 002).
