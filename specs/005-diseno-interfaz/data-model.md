# Modelo de datos · 005-diseno-interfaz

**Sin tablas, columnas ni migraciones** (FR-026): ni PostgreSQL ni `drift` cambian. Lo que sigue
es estado de interfaz y funciones puras.

## Estado de interfaz (Riverpod)

| Proveedor | Tipo | Notas |
| :--- | :--- | :--- |
| `calendarSelectedDayProvider` | `LocalDate?` | Día elegido en Calendario; `null` = hoy (sigue la medianoche) |
| `calendarModeProvider` | `CalendarMode` (`week`, `month`) | Ya existe; el valor inicial pasa a `week` |
| `calendarAnchorProvider` | `LocalDate?` | Ya existe; periodo visible |
| `selectedDayProvider` | `LocalDate?` | Ya existe; día del Cuadrante |
| `scheduleModeProvider` | `ScheduleMode` (`day`, `week`) | Nuevo; modo del Cuadrante |
| `selectedOccurrenceProvider(DetailDestination)` | `OccurrenceKey?` = `(taskId, occurrenceDate, date)`; `date` es el día en que se ve la ocurrencia (una movida no obliga a recorrer meses) | Nuevo; detalle abierto en Calendario, Cuadrante o Sin fecha (`DetailDestination.undated`, para que al volver de Sin fecha no quede abierto en Calendario) (research R4; QA bloque 3) |
| `selectedGroupProvider` | `String?` (id o "nuevo") | Nuevo; grupo en el editor de la vista amplia |
| `recurringTasksProvider` | `Stream<List<RecurringTask>>` (tarea con sus excepciones y completadas, para calcular "Próxima") | Nuevo; `TasksRepository.watchRecurring()`, solo lectura (QA bloque 5) |
| `visibleRecurringProvider` | `List<RecurringTask>` | Nuevo; recurrentes visibles en Plantillas y número del atajo del Calendario |
| `pendingTaskIdsProvider` | `Stream<Set<String>>` | Nuevo; `Outbox.watchPendingTaskIds()` (solo lectura) |
| `groupTaskCountsProvider` | `Stream<Map<String?, int>>` | Nuevo si no existe; tareas no borradas por grupo (`null` = sin grupo) |

## Funciones puras (sin Flutter, con tests primero)

`lib/features/tasks/rule_text.dart`:

- `String describeRule(LocalTask t)`: "Cada día", "De lunes a viernes", "Lunes, miércoles y
  viernes", "Cada sábado", "Cada mes, el día 15".
- `String? shortMonthNote(LocalTask t)`: "En meses más cortos, el último día" si el día del mes
  es 29, 30 o 31.
- `LocalDate? nextOccurrence(LocalTask t, LocalDate hoy, {horizonte = 400 días})`: con el motor
  existente; respeta excepciones `SKIP`/`MOVE`; `null` si terminó.
- `String describeNext(LocalDate fecha, LocalDate hoy)`: "hoy", "mañana, jueves 10",
  "sábado 12", "lunes 4 de enero".

`lib/features/schedule/week_layout.dart`:

- `List<LocalDate> weekOf(LocalDate dia)`: lunes a domingo.
- `Map<LocalDate, DayLayout> layoutWeek(List<TaskOccurrence> occ, List<LocalDate> dias)`:
  `sliceForDay` + `layoutColumns` por día (cruce de medianoche en los dos días).
- `int dayFromDx(double dx, double anchoColumna)`: 0-6, acotado.

`lib/core/breakpoints.dart`:

- `WindowClass windowClassFor(double ancho)`: `compact` (< 600), `medium` (600-1099),
  `expanded` (>= 1100).
