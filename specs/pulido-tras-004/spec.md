# Spec: Pasada de pulido tras la 004

**Rama**: `pulido-tras-004` (cortada de `main` en 527b45a) · **Número**: ninguno (el 005 es de
`005-widget-y-notificacion`) · **Módulo de `docs/especificacion.md`**: ninguno; no hay
funcionalidad nueva.

## Para qué

Cerrar la deuda de las specs 001 a 004 antes del primer despliegue real. Origen de cada punto:
`cierre.md` de cada spec en `.claude/informes/00N-*/` y, para la 004, `verificacion-2026-11-30.md`,
`diseno-2026-11-30.md` y los `qa-2026-11-30-bloque1..4.md`. La lista y su reparto están en
`specs/README.md` ("Pasada de pulido tras la 004").

## Alcance

No entra nada que no figure aquí. Ninguna tarea cambia el esquema de datos ni el sondeo de 25 s
(restricción D4 de la 002). Solo cambia el contrato el punto PU-02.

Marcas: **PRE** = obligatorio antes del primer despliegue. **M** = necesita a Manuel en persona
(tareas `[MANUEL]` del final de `tasks.md`; no bloquean el resto).

### A. Sesión, rutas y plataforma

| ID | Origen | Qué | Criterio de aceptación |
| :--- | :--- | :--- | :--- |
| PU-01 | 002 D1/A1 | Test del controlador de sesión y arreglo de `_renovar` (`api_client.dart`) | (a) arranque con refresh `5xx`, login de otra cuenta: tokens y perfil se persisten; (b) un refresh lento que acaba en `401 invalid_refresh_token` mientras termina `iniciarSesion` de otra cuenta **conserva** la sesión nueva (tras el `await`, solo se borra si el refresh token vigente sigue siendo el usado). Los dos tests fallan antes del arreglo |
| PU-02 | 004 #3 | Test con el router real (`lib/core/router.dart`) | Un test recorre `/`, `/cuadrante`, `/calendario`, `/sin-fecha`, `/grupos`, `/grupos/nuevo`, `/grupos/editar`, `/tareas/nueva`, `/tareas/editar`, `/perfil` y comprueba que cada una muestra su pantalla y que `/tareas/nueva` no redirige a Hoy. Falla si se reintroduce la redirección de `/tareas` sobre sus hijas |
| PU-03 | 004 #2, V1 (**PRE**) | Instancia única en Windows (mutex con nombre en `windows/runner/main.cpp`) | Un segundo arranque no abre ventana nueva: trae al frente y restaura la existente y termina. Compila en `--release` y `--debug`. Prueba de dos arranques: `[MANUEL]` |
| PU-04 | 001 S3 | Tests de `reset-password` concurrente (API) y del 429 de login (app) | Dos `reset-password` simultáneos con el mismo token: uno `200` y otro error de token, y una sola contraseña nueva. Login con 429: la app muestra el mensaje de límite y no reintenta en bucle |
| PU-05 | 001 S4 (**PRE**) | Rechazar `API_BASE_URL` con `http` en release | En `kReleaseMode`, una URL `http://` cuyo host no sea `localhost` ni `127.0.0.1` falla al arrancar con un mensaje claro; en debug y con `https` no. Test unitario de la función de validación. Vale para Windows y Android (decisión en `decisiones.md`) |
| PU-06 | 001 S6 | Documentar ATL, NDK 28.2 y Modo desarrollador en la guía de entorno | Un PC limpio llega a `flutter run -d windows` y a un APK siguiendo solo `CLAUDE.md`/`quickstart.md` (revisión de lectura por QA) |
| PU-07 | 004 #8 | Valorar mover la base local de Windows de `Documents` al directorio de soporte | Decisión razonada en `decisiones.md` (hecha: se mueve). Si se mueve: la base nueva se abre en el directorio de soporte, la antigua se migra una vez (copia y borrado) y un test cubre "existe la antigua", "no existe" y "ya existe la nueva" |

### B. Antes del primer despliegue (contrato, privacidad, alarmas)

| ID | Origen | Qué | Criterio de aceptación |
| :--- | :--- | :--- | :--- |
| PU-08 | 003 p.1 (**PRE**, cambia el contrato) | Limitar fechas en Zod a 2000-01-01..2100-12-31 | Fechas de tareas, excepciones, completados y parámetros de rango fuera de rango dan `validation_error` en `push` y `400` en rangos; `2000-01-01` y `2100-12-31` pasan. `pnpm contrato` y `dart run swagger_parser` regenerados y subidos; el motor de Dart no cambia; ninguna fila de desarrollo queda fuera |
| PU-09 | 003 p.11 (**PRE**, privacidad) | Cancelar las alarmas de Android al caducar la sesión | `sesionCaducada` cancela las alarmas programadas, vacía `scheduled_alarms` de la cuenta y cancela la tarea de `workmanager`. Test en `alarm_service_test.dart`: tras caducar no queda ninguna alarma programada |
| PU-10 | 003 p.16 | Reprogramar alarmas futuras al arrancar el servicio y al volver a primer plano | Test: con `scheduled_alarms` llena y el programador del sistema vacío, el arranque programa las futuras; idempotente (mismo id de notificación); no programa las pasadas |
| PU-11 | 003 p.3 | `HH:MM` mal formada del servidor no aborta el ciclo | Una fila con hora mal formada se descarta con aviso en el indicador y el resto del ciclo se aplica. Test de `pull` con una fila mala y otra buena |
| PU-12 | 003 p.15, H3 | Zona del dispositivo al volver a primer plano | Test: cambiar la zona y pasar a `resumed` invalida `deviceTimeZoneProvider` y las alarmas se recalculan |

### C. API y sincronización (deuda de la 002)

| ID | Origen | Qué | Criterio de aceptación |
| :--- | :--- | :--- | :--- |
| PU-13 | 002 D2 | `/auth/refresh` responde 503 (no 500) sin PostgreSQL | Test de la ruta con la base caída: `503` con el cuerpo de error estándar y sin detalles internos |
| PU-14 | 002 D7, D8 | Validar `batchSize` de la purga y tests que faltan | `runSyncMaintenance` con `batchSize <= 0` lanza un error de validación en vez de bucle. Tests: dos usuarios en un lote, `scheduleSyncMaintenance` (primera pasada a los 5 min y cada 24 h, con reloj falso) y log sin datos de filas |
| PU-15 | 002 D11 | Respetar `Retry-After` en 429 | La cola espera `Retry-After` (segundos o fecha, con tope razonable) antes de reintentar; sin la cabecera, se mantiene el comportamiento actual. Test con reloj falso |
| PU-16 | 002 D12, D13 | Ciclo inmediato al recuperar la red al arrancar sin ella; indicador desde el arranque | Test: arrancar sin red y recuperarla dispara un ciclo sin esperar al sondeo; el indicador refleja el estado del motor aunque la pantalla de inicio aún no se haya montado. No cambia el sondeo de 25 s ni añade pasos al ciclo |
| PU-17 | 002 D14, D15, D3 | `_reordenar` robusto, `_color` duplicado, singular | `_reordenar` captura los fallos de un `pull` simultáneo sin parpadear; `_color` de `group_form.dart` desaparece (usa `colorDeGrupo`); el aviso de cierre de sesión dice "se perderá" con 1 cambio y "se perderán" con más |

### D. Diseño y accesibilidad (revisión `/impeccable`)

| ID | Origen | Qué | Criterio de aceptación |
| :--- | :--- | :--- | :--- |
| PU-18 | 001 deuda 10, 002 D17, 003 p.19 | Revisión `/impeccable` de las pantallas 001–004 | Informe `.claude/informes/pulido-tras-004/impeccable.md` con hallazgos priorizados; los de prioridad alta o media se corrigen en PU-19 a PU-21 y el resto va a `cierre.md`. Decisión sobre Dynamic Color registrada |
| PU-19 | 001 deuda 10 | Pantallas de cuenta | "Cambiar correo" con el mismo patrón que el resto; campos de texto no editables mientras se envía; orden de tabulación lógico; texto "Enviando" coherente. Widget tests de cada punto |
| PU-20 | 002 D17 | Pantalla de grupos | Pulsación larga para reordenar descubrible (pista o asa); Esc/Atrás con cambios pregunta antes de descartar; estado vacío que explica qué es un grupo; error de lectura local con "Reintentar"; los iconos del selector muestran su nombre (tooltip) |
| PU-21 | 003 p.19 c-g, H4, H5, H7 | Pantallas de tareas | Plural/singular al borrar un grupo con una tarea; ayuda no repetida en campos desactivados de "Solo esta"; salir del formulario con cambios pregunta; el diálogo de rechazos ofrece una acción útil además de "Entendido"; el alta rápida no roba el foco al volver del formulario (H4); texto unificado "a las 01:00" (H5); icono propio y monocromo en la notificación (H7) |

### E. Deuda baja de la 004

| ID | Origen | Qué | Criterio de aceptación |
| :--- | :--- | :--- | :--- |
| PU-22 | V2 | Marca a las 16:00 tapa el título de un bloque de las 16:15 | Test de widget: el título del bloque queda visible y no solapado por la etiqueta de la marca |
| PU-23 | V3 | Mes a Semana | Criterio: semana de la fecha seleccionada si está en el mes visible; si no, la de hoy si está en el mes; si no, la primera semana del mes. Test de los tres casos (incluido "mes siguiente desde el 30-11") |
| PU-24 | V4, diseño | Contraste en tema oscuro y colores de grupo | Puntos de días de otro mes >= 3:1 en tema oscuro; "+" del mes con número ("+N") cuando cabe; tono de color de grupo por tema (claro/oscuro) conservando contraste de texto >= 4,5:1. Tests de contraste |
| PU-25 | diseño | Foco y tamaños del cuadrante y del mes | Bloque con altura mínima de 32 dp; el mes es un solo grupo de foco con flechas por semanas; tras pulsar un hueco, las flechas siguen actuando; Hoy vacío muestra un solo botón de crear |
| PU-26 | QA b1-b4 | Tests menores que faltan | `localMinuteIn` (28-3 y 31-10 de 2027, 00:00 y 23:59); tarea borrada durante el arrastre; `TaskActions` (rutas de editar desde el cuadrante); "Nueva tarea" con título vacío; cambio barra/raíl en 600 dp; Sin fecha con texto en blanco; localización en `montarVista` con "Cancelar"/"Aceptar"; `minuteFromDy` con NaN |
| PU-27 | QA b1-b4 | Solapamiento entre días y `writeStartTime` | El aviso "Se solapa con" compara también la cola de una tarea que cruza medianoche (23:00 + 120 min contra algo a las 00:30) y no cuenta borrados con "Deshacer" pendiente; `writeStartTime` relee la fila dentro de la escritura. Un test por cada uno |

### F. Cierre

| ID | Qué | Criterio de aceptación |
| :--- | :--- | :--- |
| PU-28 | Batería completa y guiones manuales | Batería local en verde (API, app, typecheck, build, analyze, contrato y modelos al día), sin secretos en `git diff main`, guiones de las tareas `[MANUEL]` escritos, `CLAUDE.md` y `specs/README.md` al día |

### G. Con Manuel (`[MANUEL]`, no bloquean)

PU-M1 a PU-M8 en `tasks.md`: dos arranques en Windows (PU-03), S7 con cronómetro, T015 de la 004 en
su móvil, sonido de la notificación de Windows, TalkBack (H6), alarmas de Android tras PU-09/PU-10,
base movida en Windows (PU-07) y SC-001 de la 002 si se toca el sondeo.

## Ya hecho en `main` (no se repite)

Comprobado en el código de `527b45a`:

- V1 (instancia única) **no** está hecho: `main.cpp` no tiene mutex.
- Del diseño de la 004 (`diseno-2026-11-30.md`), ya corregido en T014: zonas táctiles de 48 dp,
  contraste de bloques hechos, contorno de bloques claros, letra al 130 %, contraste de días de
  otro mes en tema claro, bandeja en Windows, flechas de teclado, título "¿A cuáles asignar la
  hora?", aviso de hora fija de la alarma, "continúa" en la semana, import circular y tests de
  `addMonths`. No se repiten.
- S1, S2 y S5 de la 001 ya se hicieron antes de su merge.

Todo lo demás de la lista de `specs/README.md` sigue pendiente (se comprobó por búsqueda en el
código: `_color` duplicado, `batchSize` sin validar, sin `Retry-After`, sin tests de 429 ni de
`reset-password` concurrente).

## Fuera de alcance

- Dynamic Color (Material You): se decide en PU-18; la propuesta es no hacerlo (principio VI).
- Alarmas con la app cerrada en Windows (bandeja del sistema): decisión confirmada de la 003.
- Autenticación con Google, widget, foto de perfil: spec 005.

## Criterios de éxito

- **SC-P1**: batería completa en verde y CI en verde en el PR.
- **SC-P2**: ninguna de las marcas **PRE** queda abierta (PU-03, PU-05, PU-08, PU-09); si Manuel no
  ha hecho aún PU-M3 (T015), el cierre lo dice.
- **SC-P3**: cada punto tiene su test o, si es de diseño, su comprobación en el informe de QA.
- **SC-P4**: `git diff main` sin secretos; `lib/sync` solo cambia en PU-11, PU-15 y PU-16.
