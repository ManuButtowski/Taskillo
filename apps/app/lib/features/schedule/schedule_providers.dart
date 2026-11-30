// Proveedores compartidos por Hoy, Cuadrante y Calendario (research R2, R3 y R11).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/tasks_providers.dart';
import '../tasks/tasks_repository.dart';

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

enum CalendarMode { month, week }

/// Mes o semana del calendario (R11).
final calendarModeProvider =
    NotifierProvider<CalendarModeNotifier, CalendarMode>(
      CalendarModeNotifier.new,
    );

class CalendarModeNotifier extends Notifier<CalendarMode> {
  @override
  CalendarMode build() => CalendarMode.month;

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
