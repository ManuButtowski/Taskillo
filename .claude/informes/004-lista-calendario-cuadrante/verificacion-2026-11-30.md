# Verificación del quickstart · 004 (T017)

Fecha: 2026-11-30, 20:42–20:52. Windows 11 (debug, ventana maximizada, 1456×819 lógicos) y emulador
`Taskillo_Pixel` (Android 16, 1080×2400), los dos contra la API local. Hecha por Claude con control
del escritorio (Windows) y `adb` (Android), con permiso de Manuel. Cuenta de prueba local
`qa-004@taskillo.test`, creada para la verificación con su código de Mailpit.

## Resultado: PASS tras corregir un fallo grave

**Fallo encontrado y corregido (commit `e1ff812`):** en la app real, "Nueva tarea", "Crear tarea" y
pulsar una franja libre del cuadrante llevaban a Hoy en vez de abrir el formulario. El `redirect` de
la ruta padre `/tareas` (T005) comparaba `state.matchedLocation`, que en una ruta padre vale
`/tareas` también al ir a `/tareas/nueva`. Se cambió a `state.uri.path` y se añadió un test con el
router real (`app_shell_test.dart`) que falla sin el arreglo. Los tests de las pantallas no lo
detectaron porque `montarVista` usa un router de prueba propio. Batería tras el arreglo: analyze sin
incidencias, 785 tests en verde.

| Escenario | Windows | Android | Notas |
| :--- | :--- | :--- | :--- |
| 1. Lista del día | PASS | PASS | Orden con hora y luego sin hora, color de grupo; completar se ve en < 0,3 s; saltar la recurrente la quita y "Deshacer" la devuelve; con sincronización activa y sin red |
| 2. Alta rápida | PASS | — | Crea con fecha de hoy |
| 3. Sin fecha | PASS | — | "Asignar fecha" con el selector en español; pasa a Hoy ("Fecha asignada.") |
| 4. Cuadrante | PASS | PASS | 10:00–11:30 y 10:30–11:30 en dos columnas; 12:00 como marca; 23:00 llega a 24:00 y el día siguiente muestra 00:00–01:00 |
| 5. Asignar hora | PASS | PASS | Arrastre directo en Windows y con pulsación larga en Android; tocar y elegir hora (reloj en español); el aviso a hora fija pasa a "0 minutos antes" con mensaje. "Solo esta" en una recurrente sin hora no se probó a mano (no había ninguna; cubierto por tests de T009) |
| 6. Franja libre | PASS | — | Pulsar 16:20 abre el formulario con 16:15 y el día; aviso "Se solapa con «Limpieza»" al guardar y se guarda igual |
| 7. Calendario | PASS | PASS | Tres puntos el día 30; lunes y jueves de diciembre con punto; semana con "continúa Turno noche" y "+7" |
| 8. Día desde el calendario | PASS | — | Pulsar el jueves 31 abre su cuadrante; al volver se conservan periodo y modo |
| 9. Sin conexión | PASS | PASS | Con la API parada: completar, crear, arrastrar y ver mes y semana; al volver la API los cambios llegan al servidor y al emulador |
| 10. Casos límite | PASS | PASS | Raíl lateral y lista centrada en Windows; barra inferior en Android; letra al 130 % y tema oscuro legibles en Hoy, Cuadrante y Calendario (Android); 28-3-2027 con el eje 00:00–24:00 completo. El paso de medianoche con la app abierta no se esperó (cubierto por tests de T004 y T006) |

## Deuda encontrada (para el cierre del Director)

| # | Hallazgo | Gravedad | Propuesta |
| :--- | :--- | :--- | :--- |
| V1 | Windows deja abrir la app dos veces sobre la misma base local; con dos instancias se perdió una tarea de la base local y se repitieron alarmas (ver `003.../verificacion-windows.md`) | Media | Instancia única en `windows/runner/main.cpp`; pasada de pulido |
| V2 | Una marca (tarea sin duración) a las 16:00 tapa el título de un bloque que empieza a las 16:15 | Baja | Desplazar la etiqueta de la marca o recortarla al bloque; pulido |
| V3 | Al pasar de Mes a Semana se muestra la semana de la fecha ancla (p. ej. tras "mes siguiente" desde el 30-11, la del 28-12), no la primera del mes | Baja | Decidir si la semana debe ser la primera del mes visible; pulido |
| V4 | Tema oscuro: los puntos atenuados de días de otro mes tienen poco contraste | Baja | Subir la opacidad mínima; pulido |
| V5 | En debug, el botón de menú de Windows queda bajo la banda "DEBUG" | Muy baja | Solo debug; nada |

Pendiente de T015 (no de esta verificación): SC-003 en un móvil real y el arranque en frío medido.
