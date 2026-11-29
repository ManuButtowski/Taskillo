# T024 · Verificación de extremo a extremo · 2026-11-29

Recorrido de `quickstart.md` (escenarios 1 a 12) en local, hecho por Claude a petición de
Manuel. **Parcial:** Manuel no concedió el control del escritorio para la app de Windows, así
que la parte de Windows queda pendiente (ver "Lo que falta").

Entorno: API con `pnpm dev`, PostgreSQL 16 y Mailpit en Docker (migraciones 0003 y 0004
aplicadas con `pnpm db:migrate`), app Flutter debug en el emulador `Taskillo_Pixel`
(Android 16, API en `10.0.2.2:3000`) manejada con `adb` (toques, `uiautomator dump`,
capturas, `dumpsys alarm`, `dumpsys notification`, `cmd jobscheduler`). El papel del PC lo
hizo un cliente de prueba en Node que habla con la API como otro dispositivo (`platform:
windows`): registro con el código de Mailpit, `push` y `pull`. Cada paso se contrastó con
`pull` o con PostgreSQL, no solo con la pantalla. El reloj y la zona del emulador se
movieron con `adb root` para los casos de medianoche, mes corto, alarmas de otros días y
zona horaria, y se dejaron como estaban al acabar.

Cuenta: `prueba003@taskillo.test`, creada para esta verificación en la base local. La
contraseña no se guarda en el repositorio.

## Resultados por escenario

| # | Escenario | Resultado | Evidencia |
| :-- | :--- | :--- | :--- |
| 1 | Solo título, 5 medidas (SC-001) | OK | 3,9 s · 2,9 s · 3,0 s · 3,0 s · 2,9 s (todas < 5 s). Medido desde el toque en el campo hasta que `uiautomator dump` contiene el título; incluye ~2 s de `adb` por medida, así que son cotas superiores. Las 5 llegaron al servidor |
| 2 | Tarea completa | OK (ver H5) | "Reunion equipo" 30/11 10:00, 45 min, grupo Trabajo, alarma 10 min antes, notas: en el servidor tal cual y en "Mañana" como "10:00–10:45 · 45 min · Trabajo". Sin fecha: hora desactivada ("Elige una fecha o una repetición…"). Con fecha y sin hora: no hay control de duración y la alarma solo ofrece "Avisarme a una hora" (HH:MM). 23:00 + 2 h: "Termina a las 01:00 del día siguiente" en el formulario y "termina al día siguiente" en la fila. Con el reloj a las 00:30 del día siguiente sigue bajo "Hoy" con "empezó ayer" |
| 3 | Recurrente L y J 18:00, saltar, mover, mensual 31 | OK (ver H1) | "Próximas" muestra solo lunes y jueves hasta el jueves 28/01 (60 días) y ningún otro día. Saltar el lunes 30: desaparece (excepción `SKIP` en el servidor). Jueves 3 a las 20:00 con "Solo esta": "20:00 · movida" (excepción `MOVE`); los demás jueves a las 18:00. Mensual 31 creada desde el PC: 30/11, 31/12 y, con el reloj en 15/01/2027, 31/01 y 28/02 |
| 4 | Esta y las siguientes | OK | Desde el jueves 10/12 a las 19:00: el 3/12 (20:00, movida) y el 7/12 (18:00) siguen igual; del 10/12 en adelante, 19:00. Servidor: la original termina el 09/12 y la nueva empieza el 10/12 con L y J. El diálogo no ofrece "todas". En una ocurrencia de ayer que sigue hoy ("Turno noche" 23:00–01:00 vista a las 00:30) solo sale "Solo esta" con el texto "Esta ocurrencia ya pasó…" |
| 5 | Completar, completado doble sin conexión, desmarcar | OK | Completar la de hoy de "Turno noche" deja pendiente la de mañana. Móvil en modo avión completa la del 30/11 y el PC sube el mismo completado; al reconectar, `SELECT count(*) … deleted_at IS NULL` = **1** (versión 1) y el móvil queda "Sincronizado" sin rechazos. Desmarcar en el móvil: el completado aparece con `deletedAt` en el `pull` del PC |
| 6 | Del PC al móvil < 30 s, 5 medidas (D4) | OK | 15,5 s · 20,0 s · 22,1 s · 22,8 s · 20,8 s (todas < 30 s). Medido desde la respuesta del `push` del PC hasta que el `dump` del emulador muestra la casilla marcada (cota superior: el `dump` tarda ~2 s). En la 002 (grupos): 13,0 · 27,4 · 16,4 · 25,1 · 13,9 s |
| 7 | Sin conexión: completar dos y borrar una | OK | Modo avión: "Sin conexión · 3 cambios pendientes". Al reconectar, el servidor tiene los dos completados y "Reunion equipo" con `deletedAt` |
| 8 | Alarmas en Android (US5, SC-004) | OK (ver H2) | Diaria creada **en el PC** a las 15:40 con aviso 1 min antes: el móvil programa 14 alarmas exactas (`window=0 exactAllowReason=permission`, del 29/11 al 12/12) unos 14 s después del `push` (US5-6). A las 15:39:00 salta la notificación "Tomar pastilla · A las 15:40" (canal `task_alarms`, importancia alta, `vis=PRIVATE`). Completar la del 30/11 antes de tiempo quita su alarma; con el reloj en el 30/11 no suena y en el 01/12 sí. Primer permiso (US5-3): al guardar la primera tarea con alarma la app pide notificaciones y luego abre "Alarmas y recordatorios" |
| 8b | Renovación con `workmanager` | OK | App sin pantalla, reloj en 05/12, `cmd jobscheduler run -f`: `Worker result SUCCESS` en 1,2 s y las alarmas pasan de terminar el 15/12 a terminar el 18/12. Ninguna petición a la API durante el trabajo (log de la API). Nota: WorkManager no ejecuta una tarea periódica forzada antes de su periodo ("being executed before schedule"); para probarla hay que adelantar el reloj 24 h |
| 8c | Escritura a la vez de app y segundo plano | OK | Con la app abierta escribiendo 6 tareas seguidas mientras corre el trabajo forzado: trabajo `SUCCESS`, las 6 tareas en el servidor, sin `database is locked` ni `SqliteException` en `logcat` |
| 9 | Alarmas en Windows | **Pendiente** | Sin control del escritorio (ver "Lo que falta") |
| 10 | Zona horaria | OK (ver H3) | Emulador en `Europe/Paris` con perfil `Europe/Madrid`: sale "Usar la de este dispositivo (Europe/Paris)". Emulador en `America/New_York` (tras reiniciar la app, ver H3): las alarmas estaban a las 09:39 de Nueva York (= 15:39 de Madrid); al pulsar el botón, el perfil pasa a `America/New_York` en el servidor, el botón desaparece, las tareas siguen a las 15:40 y 23:00 y las alarmas pasan a las 15:39 de Nueva York. Se volvió a `Europe/Madrid` igual |
| 11 | Borrar un grupo con tareas | OK | Diálogo "¿Qué hacemos con sus 2 tareas?" con "Dejarlas sin grupo" preseleccionada. "Deshacer" a tiempo: grupo y tareas intactos y **ningún** `push` nuevo en el log de la API. "Deshacer" a los 9 s: "Ya no se puede deshacer."; en el servidor el grupo tiene `deletedAt` y las dos tareas `groupId = null`. "Borrarlas también" no se probó a mano (lo cubren los tests) |
| 12 | Rechazos (D10) | OK | Móvil sin red completa "Informe", el PC la borra, el móvil reconecta: el indicador dice "1 cambio no se pudo guardar" y el diálogo, "Una marca de tarea hecha no se pudo guardar: la tarea ya no existe" |
| — | Letra al 130 % y tema oscuro (deuda h de T022) | OK | Lista y formulario con `font_scale 1.3` y modo noche: nada cortado ni solapado, contraste correcto; los días de la semana pasan a dos líneas |

## Hallazgos

- **H1 · El "Deshacer" de la lista sigue visible en el formulario y tapa "Guardar"
  (gravedad media).** Tras "Saltar esta vez" se abre "Editar" y la SnackBar "Ocurrencia
  saltada · Deshacer" sigue encima del formulario, justo donde está "Guardar". Un toque en
  "Guardar" deshizo el salto sin avisar (en el servidor, la excepción `SKIP` quedó con
  `deletedAt` a los pocos segundos). Además, con un servicio de accesibilidad activo
  (TalkBack, o `uiautomator` en esta prueba) Flutter no cierra sola una SnackBar con acción,
  así que el solape dura hasta que se cierra a mano. Propuesta: `hideCurrentSnackBar()` al
  abrir el formulario (o un `ScaffoldMessenger` propio en la pantalla de Tareas), con un
  widget test.
- **H2 · Las primeras alarmas quedan inexactas aunque se conceda el permiso (gravedad
  media).** `_pedirPermisosUnaVez()` se llama *después* de programar y sin esperar; la
  reconciliación solo reprograma filas que cambian. La alarma de "Reunion equipo",
  programada antes de conceder "Alarmas y recordatorios", quedó con `window=+1h` (inexacta,
  puede llegar hasta una hora tarde). Las creadas después ya salen exactas. Se corrige sola al
  reiniciar la app, pero hasta entonces las alarmas de los primeros 14 días pueden llegar
  tarde. Propuesta: al volver de pedir permisos, si ahora se pueden programar exactas,
  reprogramar todas las filas de `scheduled_alarms` (o comprobar el modo al reconciliar).
- **H3 · La zona del dispositivo solo se lee al arrancar (gravedad baja-media).**
  `deviceTimeZoneProvider` es un `FutureProvider` global que no se invalida. Con la app
  abierta, cambiar la zona del emulador no cambia el botón del perfil ("Europe/Paris"
  después de pasar a Nueva York, también tras 30 s y tras salir y volver al perfil). Hay que
  cerrar la app. Quien viaja con la app en segundo plano no ve el botón. Propuesta:
  invalidarlo en `AppLifecycleState.resumed`.
- **H4 · Al volver del formulario, el alta rápida coge el foco y abre el teclado (baja).**
  Un deslizamiento para desplazar la lista escribió "ty" en el campo (escritura por gestos
  del teclado). No se pierde nada, pero es incómodo en el móvil.
- **H5 · Texto "Termina a las 01:00 del día siguiente" (leve).** El quickstart dice "a la
  01:00". Correcto en los dos casos; anotar solo si se quiere unificar.
- **H6 · Los días de la semana no se exponen uno a uno a accesibilidad (baja, por
  confirmar con TalkBack).** `uiautomator` ve un único nodo con "Lunes…Domingo" y sin
  estado marcado por día. Puede ser solo cómo lo lee `uiautomator`; conviene comprobarlo
  con TalkBack en la 004.
- **H7 · Icono de la notificación.** Sale el icono por defecto de Flutter: la app aún no
  tiene icono propio. Solo informativo.
- **Ya conocido (deuda e de T022):** en el formulario, Escape (o atrás sin teclado) sale sin
  preguntar y se pierde lo escrito.

## Correcciones de H1 y H2 (mismo día)

- **H1, `d7e829c`:** la pantalla de Tareas cierra su SnackBar antes de abrir el formulario
  ("Editar" y "Nueva tarea con detalles"). En el emulador: saltar el jueves 3/12, abrir
  "Editar" del lunes 7/12 con el aviso aún visible, y en el formulario no hay ningún
  "Deshacer". Tras "Guardar", el `SKIP` del 3/12 sigue vivo en el servidor.
- **H2, `88c303e` + `2b03ec8`:** si se programa sin permiso exacto, se guarda la marca
  `alarm_inexact_pending`. Al acabar de pedir permisos y al volver a primer plano, si ya hay
  permiso, se reprograman todas las alarmas futuras. La primera versión fallaba en el emulador
  en el flujo de la primera vez. La primera pasada la hace el isolate de `workmanager`, que
  escribe la marca a disco, y el isolate principal la leía de su caché (`false`). Con
  `reload()` antes de leerla (`2b03ec8`): datos borrados, permiso exacto denegado, iniciar
  sesión da 13 alarmas inexactas. Al conceder "Alarmas y recordatorios" desde el diálogo de la
  app y volver, quedan 13 de 13 exactas y la marca a `false`.
- **Visto de paso (baja, pendiente):** si el usuario *retira* el permiso de alarmas exactas,
  Android cancela las alarmas exactas de la app. Al volver a abrirla, `scheduled_alarms`
  sigue con las filas y la reconciliación por diferencias no vuelve a programar nada hasta
  que cambie alguna tarea. Igual tras un "Forzar detención". Propuesta para la 004 o la
  pasada de pulido: al arrancar el servicio, reprogramar todas las filas futuras (o vaciar
  `scheduled_alarms`) en lugar de fiarse de la tabla.

## Lo que falta (Windows)

No se pudo controlar la app de Windows (permiso de control del escritorio no concedido), así
que quedan sin verificar:

- SC-001 en Windows (5 medidas de alta rápida).
- Escenario 9: con la app abierta y minimizada la alarma suena como notificación de Windows
  (sin MSIX); con la app cerrada no suena; con la sesión caducada no suena ni muestra
  títulos.
- El papel del PC en los escenarios 5, 6, 7, 11 y 12 lo hizo el cliente de prueba por la
  API, no la app de Windows. La sincronización es la misma, pero la interfaz de Windows no se
  ha mirado en esta spec.

La compilación release de Windows (`flutter build windows --release`) y la APK debug
compilan sin errores.

## Estado al terminar

- API (`pnpm dev`) y emulador en marcha; Docker con PostgreSQL y Mailpit.
- Emulador con la cuenta `prueba003`, zona `Europe/Madrid`, hora automática, letra al 100 %
  y tema claro. La tarea diaria "Tomar pastilla" sigue con alarma diaria a las 15:39.
