# Data Model: Lista del día, calendario y cuadrante

**No hay tablas, columnas ni migraciones.** Las vistas usan `LocalTask`, `LocalTaskGroup` y las
`Occurrence` del motor de la 003. Lo nuevo son tipos y funciones puras en
`apps/app/lib/features/schedule/` (sin importar Flutter).

## day_layout.dart

```text
DaySlice { occurrence, startMinute, endMinute?, fromPreviousDay, intoNextDay }
  endMinute == null  -> marca (hora sin duración)
sliceForDay(Occurrence, LocalDate day) -> DaySlice?        // null si no toca ese día
PlacedBlock { slice, column, columns, hidden }              // hidden: no cabe -> cuenta en "+N"
layoutColumns(List<DaySlice> bloques, {int maxColumns}) -> LayoutResult { placed, overflowGroups }
overlapsWith(List<DaySlice>, startMinute, durationMinutes) -> List<DaySlice>   // ignora marcas
minuteFromDy(double dy, double hourHeight, {int snap = 15}) -> int             // 0..1425
```

Reglas: el tramo del primer día va de `startTime` a 1440 y el del segundo, de 0 a `endTime`. Dos
bloques se solapan si `a.start < b.end && b.start < a.end`. Las marcas no participan en columnas ni
en solapamientos.

## calendar_grid.dart

```text
monthGrid(LocalDate anchor) -> List<LocalDate>      // 42 días, semana de lunes a domingo
weekDays(LocalDate anchor) -> List<LocalDate>       // 7 días
DayDots { groupIds (distintos, orden de aparición, máx. 4), overflow, count }
dotsByDay(List<TaskOccurrence>, DateRange) -> Map<LocalDate, DayDots>   // modo touches
```

## Escrituras

Solo una nueva: asignar hora de inicio a una tarea de la bandeja "Sin hora" (research R7), con los
métodos existentes del repositorio (`update`, `moveOnly`, `splitFrom`). Cada uno ya escribe fila +
cola en una transacción (principio III).
