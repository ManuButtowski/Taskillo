# Research: Lista del día, calendario y cuadrante

Cada punto: decisión, motivo y cómo cambiarla.

**R1. Navegación.** `StatefulShellRoute.indexedStack` de `go_router` con tres ramas: Hoy (`/`),
Cuadrante (`/cuadrante`) y Calendario (`/calendario`). Barra inferior de Material 3 por debajo de
600 dp y `NavigationRail` a partir de 600 dp (Windows). "Sin fecha" (`/sin-fecha`), Grupos y Perfil
se abren con `push` desde un menú de la barra superior; "Sin fecha" tiene además un acceso con
contador en la lista de Hoy (FR-002). Se elimina `/tareas` y `HomeScreen`; `/tareas/nueva` y
`/tareas/editar` se mantienen. Cambiarla: solo el router y `app_shell.dart`.

**R2. Día seleccionado.** `selectedDayProvider` guarda un `LocalDate?`; `null` significa "hoy" y
por tanto sigue la medianoche (`todayProvider`, 003). Pulsar un día del calendario fija la fecha y
cambia a la rama Cuadrante. Un botón "Hoy" vuelve a `null`.

**R3. Rango y modo.** Cada vista pide al repositorio ocurrencias en modo `touches` (lo que empezó
antes y sigue en curso cuenta en el día; consistente con la lista de la 003). El cuadrante pide
`[d, d]`; el mes, la cuadrícula completa (42 días con los de los meses vecinos); la semana, 7 días.
Sin lógica de recurrencia propia (FR-011). Las vistas filtran lo que está pendiente de borrar
(`PendingDeletions`), como hacía la pantalla de Tareas.

**R4. Recorte por día (FR-005).** Función pura `sliceForDay(occurrence, day)` que devuelve los
minutos de inicio y fin dentro de ese día (0-1440) y si continúa desde el día anterior o hacia el
siguiente, a partir de `date`, `startTime`, `endDate` y `endTime` de la ocurrencia. La duración
máxima de 1440 min garantiza que una ocurrencia toca como mucho dos días. El eje es siempre de reloj
00:00-24:00, así que el cambio de hora no lo afecta (casos 28-3-2027 y 31-10-2027).

**R5. Columnas (FR-006).** Agrupación clásica de intervalos: se ordenan por inicio, se forman
grupos de bloques que se solapan en cadena y dentro de cada grupo se asigna la primera columna
libre; el ancho de cada bloque es 1/columnas del grupo. Máximo de columnas visibles según el ancho
(2 a 6; unos 96 dp mínimos por columna); lo que no cabe se agrupa en un chip "+N" que abre una hoja
con la lista. Las marcas (hora sin duración) no entran en el algoritmo (FR-007).

**R6. Marcas.** Una línea fina a todo el ancho a su hora y un chip con el título; si varias
coinciden, los chips van en fila. Se dibujan por encima de los bloques.

**R7. Asignar hora arrastrando (FR-008).** `LongPressDraggable` en Android y `Draggable` en
Windows; `DragTarget` sobre todo el eje. El minuto sale de la posición vertical, redondeado a 15 min
y limitado a 00:00-23:45. Qué se escribe: puntual -> `update` con la hora; recurrente -> diálogo
"Solo esta" (`moveOnly` con la hora, misma fecha) o "Esta y las siguientes" (`splitFrom`; solo si la
ocurrencia es de hoy o posterior, regla de la 003). Si la tarea tenía una **hora fija de aviso**
(`alarmTime`), el esquema prohíbe tenerla junto a una hora de inicio: al asignar hora de inicio en
una puntual o en "esta y las siguientes" se convierte en "0 minutos antes" (suena a la hora de
inicio) y se avisa con un mensaje; en "Solo esta" no hace falta (la 003 conserva la hora fija en
`MOVE`). Sin "Deshacer": la tarea se puede volver a mover o editar. Alternativa sin arrastrar
(accesibilidad y teclado): tocar la tarea de la bandeja abre un selector de hora. Las tareas hechas
no se arrastran. Cambiarlo: `task_actions.dart`.

**R8. Aviso de solapamiento.** La bandeja "Sin hora" solo contiene tareas sin duración, así que
soltar una en el cuadrante nunca solapa (las marcas no cuentan). El aviso (informativo, nunca
bloquea) se implementa como función pura `overlapsWith` y se muestra al guardar desde el formulario
una tarea con fecha, hora y duración que se solapa con otra del mismo día ("Se solapa con «X»"), que
es donde realmente puede ocurrir. Cambiarlo: quitar la llamada del formulario.

**R9. Alta rápida de Hoy.** Intro en el campo de la lista de Hoy crea la tarea **con fecha de hoy**,
no "Sin fecha": en la lista del día, lo que se escribe es para hoy. La bandeja "Sin fecha" conserva
su alta rápida sin fecha. Cambia el comportamiento de la 003 (alta rápida = "Sin fecha"); queda como
pregunta a Manuel, con "hoy" como valor por defecto. Cambiarlo: una línea en `today_screen.dart`.

**R10. Orden.** Lista de Hoy: el orden del motor (por hora y las "sin hora" al final por `taskId`,
que equivale a orden de creación por ser UUIDv7). Las completadas se quedan en su sitio, tachadas,
para que la lista no salte al tocar. Cambiarlo: ordenar en `today_screen.dart`.

**R11. Calendario.** Cabecera con el periodo ("diciembre de 2026" o "7-13 de diciembre"), flechas,
"Hoy" y un `SegmentedButton` Mes/Semana. La semana empieza en lunes. Cada celda muestra hasta 4
puntos de grupos distintos (color del grupo; gris neutro para "sin grupo") y un "+" si hay más. El
periodo se conserva al cambiar de mes a semana y al revés (fecha ancla única). La **semana** es una
lista de 7 filas (día, puntos y hasta 3 tareas con hora y título, "+N"), no un segundo cuadrante: es
más legible en móvil y cumple FR-003. Cambiarlo: solo `calendar_screen.dart`.

**R12. Accesibilidad y color.** El color del grupo nunca es la única pista: los bloques llevan
título y hora y, si caben, el nombre del grupo; los puntos del calendario tienen una etiqueta
semántica ("3 tareas: Trabajo, Casa"). El texto sobre un color elige blanco o negro según su
brillo. Tema oscuro y letra al 130 % se comprueban en T017.
