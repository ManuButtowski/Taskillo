import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../../sync/outbox.dart';
import '../groups/groups_providers.dart';
import 'tasks_repository.dart';

/// Fecha de hoy para las tareas ("hoy" de research R10). De momento es la del
/// reloj del dispositivo; T017 la calcula en la zona del usuario con
/// `userTimeZoneProvider`.
final todayProvider = Provider<LocalDate Function()>((ref) {
  return () {
    final now = DateTime.now();
    return LocalDate(now.year, now.month, now.day);
  };
});

final tasksRepositoryProvider = Provider<TasksRepository>(
  (ref) => TasksRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(outboxProvider),
    onLocalChange: ref.watch(onLocalChangeProvider),
    today: ref.watch(todayProvider),
  ),
);

/// Días que abarca "Próximas" desde hoy (T013).
const diasProximas = 60;

/// Ocurrencias de hoy a hoy + [diasProximas] días, desde la base local.
final upcomingProvider = StreamProvider.autoDispose<List<TaskOccurrence>>((
  ref,
) {
  final hoy = ref.watch(todayProvider)();
  return ref
      .watch(tasksRepositoryProvider)
      .watchOccurrences(DateRange(hoy, hoy.addDays(diasProximas)));
});

/// Bandeja "Sin fecha".
final undatedProvider = StreamProvider.autoDispose<List<UndatedTaskEntry>>(
  (ref) => ref.watch(tasksRepositoryProvider).watchUndated(),
);
