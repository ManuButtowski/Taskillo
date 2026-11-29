import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alarms/time_zones.dart';
import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../../sync/outbox.dart';
import '../groups/groups_providers.dart';
import 'tasks_repository.dart';

/// Reloj de la app; se sustituye en los tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Cada cuánto se comprueba si ha cambiado el día (tras suspender el PC un
/// `Timer` largo se retrasa; uno corto no).
const intervaloCambioDeDia = Duration(seconds: 30);

/// Día actual en la zona del usuario. Cambia al pasar la medianoche con la app
/// abierta, y quien lo vigila (`todayProvider`) se reconstruye.
final currentDayProvider = NotifierProvider<CurrentDay, LocalDate>(
  CurrentDay.new,
);

class CurrentDay extends Notifier<LocalDate> {
  @override
  LocalDate build() {
    final zona = ref.watch(userTimeZoneProvider);
    final ahora = ref.watch(clockProvider);
    final timer = Timer.periodic(intervaloCambioDeDia, (_) {
      final hoy = localDateIn(zona, ahora());
      if (hoy != state) state = hoy;
    });
    ref.onDispose(timer.cancel);
    return localDateIn(zona, ahora());
  }
}

/// Fecha de hoy para las tareas (research R10): la de la zona horaria del
/// usuario, no la del reloj del dispositivo. Vigila [currentDayProvider], así
/// que al cambiar de día se reconstruye todo lo que depende de ella.
final todayProvider = Provider<LocalDate Function()>((ref) {
  ref.watch(currentDayProvider);
  final zona = ref.watch(userTimeZoneProvider);
  final ahora = ref.watch(clockProvider);
  return () => localDateIn(zona, ahora());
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
      // `touches`: también lo que empezó ayer y sigue en curso a las 00:30.
      .watchOccurrences(
        DateRange(hoy, hoy.addDays(diasProximas)),
        mode: RangeMode.touches,
      );
});

/// Bandeja "Sin fecha".
final undatedProvider = StreamProvider.autoDispose<List<UndatedTaskEntry>>(
  (ref) => ref.watch(tasksRepositoryProvider).watchUndated(),
);
