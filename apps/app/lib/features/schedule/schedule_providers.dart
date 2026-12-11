// Proveedores compartidos por Calendario y Cuadrante (research R2, R3 y R11 de la 004 y R2 de la 005).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/occurrences/engine.dart';
import '../../data/local/database.dart' show LocalTask;
import '../../domain/occurrences/local_date.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/tasks_providers.dart';
import '../tasks/tasks_repository.dart';
import 'calendar_grid.dart';
import 'week_layout.dart';

/// Día que muestra el cuadrante. `null` = "hoy": sigue solo la medianoche (R2).
final selectedDayProvider = NotifierProvider<SelectedDay, LocalDate?>(
  SelectedDay.new,
);

class SelectedDay extends Notifier<LocalDate?> {
  @override
  LocalDate? build() => null;

  /// Fija el día; `null` vuelve a "hoy".
  void select(LocalDate? dia) => state = dia;
}

/// Día que se ve de verdad: el seleccionado o, si no hay, hoy.
final viewedDayProvider = Provider<LocalDate>(
  (ref) => ref.watch(selectedDayProvider) ?? ref.watch(todayProvider)(),
);

/// Día elegido en el Calendario (research R2 de la 005). `null` = "hoy": sigue la
/// medianoche. No se comparte con el Cuadrante ([selectedDayProvider]): cada pestaña
/// conserva el suyo (SC-003).
final calendarSelectedDayProvider =
    NotifierProvider<CalendarSelectedDay, LocalDate?>(CalendarSelectedDay.new);

class CalendarSelectedDay extends Notifier<LocalDate?> {
  @override
  LocalDate? build() => null;

  /// Fija el día; `null` vuelve a "hoy".
  void select(LocalDate? dia) => state = dia;
}

/// Día que muestra de verdad la lista del Calendario.
final calendarDayProvider = Provider<LocalDate>(
  (ref) => ref.watch(calendarSelectedDayProvider) ?? ref.watch(todayProvider)(),
);

enum CalendarMode { month, week }

/// Mes o semana del calendario (R11); Semana por defecto (research R2 de la 005).
final calendarModeProvider =
    NotifierProvider<CalendarModeNotifier, CalendarMode>(
      CalendarModeNotifier.new,
    );

class CalendarModeNotifier extends Notifier<CalendarMode> {
  @override
  CalendarMode build() => CalendarMode.week;

  void set(CalendarMode modo) => state = modo;
}

/// Fecha ancla única del calendario: conserva el periodo al cambiar entre mes y
/// semana (R11). `null` = hoy.
final calendarAnchorProvider = NotifierProvider<CalendarAnchor, LocalDate?>(
  CalendarAnchor.new,
);

class CalendarAnchor extends Notifier<LocalDate?> {
  @override
  LocalDate? build() => null;

  void set(LocalDate? fecha) => state = fecha;
}

/// Ancla resuelta: la fijada o, si no hay, hoy.
final calendarAnchorDayProvider = Provider<LocalDate>(
  (ref) => ref.watch(calendarAnchorProvider) ?? ref.watch(todayProvider)(),
);

/// Rango de días [desde, hasta], ambos incluidos (clave con igualdad para `family`).
typedef RangeKey = (LocalDate, LocalDate);

/// Ocurrencias que tocan el rango, en modo `touches` (lo que empezó antes y sigue en
/// curso cuenta en el día), desde la base local.
final _rawRangeProvider = StreamProvider.autoDispose
    .family<List<TaskOccurrence>, RangeKey>(
      (ref, rango) => ref
          .watch(tasksRepositoryProvider)
          .watchOccurrences(
            DateRange(rango.$1, rango.$2),
            mode: RangeMode.touches,
          ),
    );

/// Ocurrencias de un rango sin las de tareas pendientes de borrar (R3).
final rangeOccurrencesProvider = Provider.autoDispose
    .family<AsyncValue<List<TaskOccurrence>>, RangeKey>((ref, rango) {
      final ocultas = ref.watch(
        pendingDeletionsProvider.select((s) => s.tareas),
      );
      return ref
          .watch(_rawRangeProvider(rango))
          .whenData(
            (l) => ocultas.isEmpty
                ? l
                : [
                    for (final o in l)
                      if (!ocultas.contains(o.task.id)) o,
                  ],
          );
    });

/// Ocurrencias que tocan un día (cuadrante y lista de Hoy).
final dayOccurrencesProvider = Provider.autoDispose
    .family<AsyncValue<List<TaskOccurrence>>, LocalDate>(
      (ref, dia) => ref.watch(rangeOccurrencesProvider((dia, dia))),
    );

/// Rango de días que dibuja el calendario según el modo y el ancla: la cuadrícula de
/// 42 días (mes) o los 7 de la semana.
final calendarRangeProvider = Provider.autoDispose<RangeKey>((ref) {
  final modo = ref.watch(calendarModeProvider);
  final ancla = ref.watch(calendarAnchorDayProvider);
  final dias = modo == CalendarMode.month ? monthGrid(ancla) : weekDays(ancla);
  return (dias.first, dias.last);
});

/// Lo que dibuja el calendario, calculado una vez por cambio de periodo o de datos y
/// no en `build` (SC-003).
class CalendarData {
  const CalendarData({required this.dots, required this.porDia});

  final Map<LocalDate, DayDots> dots;
  final Map<LocalDate, List<TaskOccurrence>> porDia;

  bool get vacio => porDia.isEmpty;
}

final calendarDataProvider = Provider.autoDispose<AsyncValue<CalendarData>>((
  ref,
) {
  final rango = ref.watch(calendarRangeProvider);
  final r = DateRange(rango.$1, rango.$2);
  return ref
      .watch(rangeOccurrencesProvider(rango))
      .whenData(
        (l) =>
            CalendarData(dots: dotsByDay(l, r), porDia: occurrencesByDay(l, r)),
      );
});

enum ScheduleMode { day, week }

/// Día o semana del Cuadrante (FR-013, data-model de la 005); Día por defecto. Es
/// propio del Cuadrante: el Calendario tiene el suyo (SC-003).
final scheduleModeProvider =
    NotifierProvider<ScheduleModeNotifier, ScheduleMode>(
      ScheduleModeNotifier.new,
    );

class ScheduleModeNotifier extends Notifier<ScheduleMode> {
  @override
  ScheduleMode build() => ScheduleMode.day;

  void set(ScheduleMode modo) => state = modo;
}

/// Lo que dibuja el Cuadrante semanal (research R11), calculado una vez por cambio de
/// semana o de datos y no en `build` (SC-004): el reparto de cada día, las tareas y las
/// ocurrencias por clave `taskId|occurrenceDate`.
class WeekData {
  const WeekData({
    required this.dias,
    required this.porDia,
    required this.tareas,
    required this.porClave,
  });

  final List<LocalDate> dias;
  final Map<LocalDate, DayLayout> porDia;
  final Map<String, LocalTask> tareas;
  final Map<String, TaskOccurrence> porClave;
}

/// Clave de una ocurrencia en [WeekData.porClave].
String claveDeOcurrencia(Occurrence o) => '${o.taskId}|${o.occurrenceDate}';

/// Datos de la semana de [dia]: una sola consulta al motor, del lunes al domingo
/// (modo `touches`), sin las tareas pendientes de borrar.
final weekDataProvider = Provider.autoDispose
    .family<AsyncValue<WeekData>, LocalDate>((ref, dia) {
      final (lunes, domingo) = weekRange(dia);
      final dias = weekOf(lunes);
      return ref
          .watch(rangeOccurrencesProvider((lunes, domingo)))
          .whenData(
            (l) => WeekData(
              dias: dias,
              porDia: layoutWeek([for (final o in l) o.occurrence], dias),
              tareas: {for (final o in l) o.task.id: o.task},
              porClave: {for (final o in l) claveDeOcurrencia(o.occurrence): o},
            ),
          );
    });
