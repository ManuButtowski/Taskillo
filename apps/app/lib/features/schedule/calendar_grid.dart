// Lógica pura del calendario (data-model.md "calendar_grid.dart", research R11).
// Sin lógica de recurrencia propia: trabaja sobre las ocurrencias del motor (FR-011).
import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../tasks/tasks_repository.dart';

/// Máximo de puntos por celda del mes.
const maxDots = 4;

/// Lunes de la semana de [d].
LocalDate _lunes(LocalDate d) => d.addDays(1 - d.isoWeekday);

/// Cuadrícula del mes de [anchor]: 42 días (6 semanas) de lunes a domingo, con los
/// días de los meses vecinos que completan las semanas.
List<LocalDate> monthGrid(LocalDate anchor) {
  final inicio = _lunes(LocalDate(anchor.year, anchor.month, 1));
  return [for (var i = 0; i < 42; i++) inicio.addDays(i)];
}

/// Los 7 días (lunes a domingo) de la semana de [anchor].
List<LocalDate> weekDays(LocalDate anchor) {
  final inicio = _lunes(anchor);
  return [for (var i = 0; i < 7; i++) inicio.addDays(i)];
}

/// Puntos de un día: grupos distintos en orden de aparición (`null` = sin grupo, punto
/// neutro), hasta [maxDots]; [overflow] cuenta los grupos que no caben y [count] las
/// ocurrencias del día.
class DayDots {
  const DayDots({
    required this.groupIds,
    required this.overflow,
    required this.count,
  });

  final List<String?> groupIds;
  final int overflow;
  final int count;
}

/// "3 tareas: Trabajo, Casa" (R12): el color no es la única pista.
String resumenDeDia(DayDots d, Map<String, LocalTaskGroup> grupos) {
  final nombres = [
    for (final id in d.groupIds)
      id == null ? 'Sin grupo' : (grupos[id]?.name ?? 'Sin grupo'),
  ];
  final mas = d.overflow > 0 ? ' y ${d.overflow} más' : '';
  final n = d.count == 1 ? '1 tarea' : '${d.count} tareas';
  return '$n: ${nombres.join(', ')}$mas';
}

/// [d] desplazado [meses] meses; si el día no existe en el mes de destino, el último.
LocalDate addMonths(LocalDate d, int meses) {
  final total = d.year * 12 + (d.month - 1) + meses;
  final y = total ~/ 12, m = total % 12 + 1;
  final dia = d.day > LocalDate.daysInMonth(y, m)
      ? LocalDate.daysInMonth(y, m)
      : d.day;
  return LocalDate(y, m, dia);
}

/// Días que toca una ocurrencia: el de inicio y, si cruza la medianoche, los siguientes.
/// El fin es exclusivo: acabar a las 00:00 no toca el día siguiente.
Iterable<LocalDate> _diasTocados(Occurrence o) sync* {
  yield o.date;
  final endDate = o.endDate, endTime = o.endTime;
  if (endDate != null && endTime != null) {
    final ultimo = endTime == 0 ? endDate.addDays(-1) : endDate;
    for (var d = o.date.epochDay + 1; d <= ultimo.epochDay; d++) {
      yield LocalDate.fromEpochDay(d);
    }
  }
}

bool _dentro(LocalDate dia, DateRange range) =>
    dia.compareTo(range.from) >= 0 && dia.compareTo(range.to) <= 0;

/// Ocurrencias de cada día de [range] (una que cruza la medianoche está en los dos),
/// con las que tienen hora primero (por hora) y las sin hora después.
Map<LocalDate, List<TaskOccurrence>> occurrencesByDay(
  List<TaskOccurrence> occurrences,
  DateRange range,
) {
  final porDia = <LocalDate, List<TaskOccurrence>>{};
  for (final t in occurrences) {
    for (final d in _diasTocados(t.occurrence)) {
      if (_dentro(d, range)) porDia.putIfAbsent(d, () => []).add(t);
    }
  }
  for (final l in porDia.values) {
    l.sort((a, b) {
      final ha = a.occurrence.startTime, hb = b.occurrence.startTime;
      if (ha == null || hb == null) {
        if (ha == hb) return a.task.id.compareTo(b.task.id);
        return ha == null ? 1 : -1;
      }
      return ha != hb ? ha - hb : a.task.id.compareTo(b.task.id);
    });
  }
  return porDia;
}

/// Puntos por día de [occurrences] (modo `touches`) dentro de [range]. Una ocurrencia
/// que cruza la medianoche pone punto en los dos días.
Map<LocalDate, DayDots> dotsByDay(
  List<TaskOccurrence> occurrences,
  DateRange range,
) {
  final grupos = <LocalDate, List<String?>>{};
  final cuentas = <LocalDate, int>{};

  for (final t in occurrences) {
    final o = t.occurrence;
    for (final dia in _diasTocados(o)) {
      if (!_dentro(dia, range)) continue;
      final l = grupos.putIfAbsent(dia, () => []);
      if (!l.contains(o.groupId)) l.add(o.groupId);
      cuentas[dia] = (cuentas[dia] ?? 0) + 1;
    }
  }

  return {
    for (final e in grupos.entries)
      e.key: DayDots(
        groupIds: e.value.take(maxDots).toList(),
        overflow: e.value.length > maxDots ? e.value.length - maxDots : 0,
        count: cuentas[e.key]!,
      ),
  };
}

/// Ancla al pasar de Mes a Semana (V3): la fecha seleccionada si está en el mes visible;
/// si no, hoy si está en él; si no, el día 1 (la primera semana del mes).
LocalDate anclaAlPasarASemana({
  required LocalDate visible,
  required LocalDate? seleccionada,
  required LocalDate hoy,
}) {
  bool delMes(LocalDate d) => d.year == visible.year && d.month == visible.month;
  if (seleccionada != null && delMes(seleccionada)) return seleccionada;
  if (delMes(hoy)) return hoy;
  return LocalDate(visible.year, visible.month, 1);
}
