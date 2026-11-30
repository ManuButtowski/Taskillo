// Lógica pura del calendario (data-model.md "calendar_grid.dart", research R11).
// Sin lógica de recurrencia propia: trabaja sobre las ocurrencias del motor (FR-011).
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

/// Puntos por día de [occurrences] (modo `touches`) dentro de [range]. Una ocurrencia
/// que cruza la medianoche pone punto en los dos días.
Map<LocalDate, DayDots> dotsByDay(
  List<TaskOccurrence> occurrences,
  DateRange range,
) {
  final grupos = <LocalDate, List<String?>>{};
  final cuentas = <LocalDate, int>{};

  void poner(LocalDate dia, String? grupo) {
    if (dia.compareTo(range.from) < 0 || dia.compareTo(range.to) > 0) return;
    final l = grupos.putIfAbsent(dia, () => []);
    if (!l.contains(grupo)) l.add(grupo);
    cuentas[dia] = (cuentas[dia] ?? 0) + 1;
  }

  for (final t in occurrences) {
    final o = t.occurrence;
    poner(o.date, o.groupId);
    final endDate = o.endDate, endTime = o.endTime;
    if (endDate != null && endTime != null) {
      // El fin es exclusivo: acabar a las 00:00 no toca el día siguiente.
      final ultimo = endTime == 0 ? endDate.addDays(-1) : endDate;
      for (var d = o.date.epochDay + 1; d <= ultimo.epochDay; d++) {
        poner(LocalDate.fromEpochDay(d), o.groupId);
      }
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
