// Cuándo publica la app abierta (aislado principal; spec 006).
import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cross_isolate_lease.dart';
import '../../data/local/database.dart';
import '../auth/auth_providers.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/tasks_providers.dart';
import 'today_publisher.dart';
import 'today_surface.dart';

/// Espera que agrupa varios cambios seguidos en una sola publicación.
const kTodayDebounce = Duration(milliseconds: 500);

/// Widget y notificación: solo Android. Los tests la sustituyen.
final todaySurfaceProvider = Provider<TodaySurface>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const HomeWidgetTodaySurface()
      : TodaySurface.noop,
);

final todayPublisherProvider = Provider<TodayPublisher>(
  (ref) => TodayPublisher(
    db: ref.watch(appDatabaseProvider),
    surface: ref.watch(todaySurfaceProvider),
    lease: ref.watch(crossIsolateLeaseProvider),
    // Releído: una tarea de segundo plano pudo perder la sesión y borrarlo.
    readProfile: () => ref.read(profileCacheProvider).readFresh(),
    now: ref.watch(clockProvider),
    hiddenTaskIds: () => ref.read(pendingDeletionsProvider).tareas,
  ),
);

/// Publica al cambiar lo que se ve: tareas, excepciones, completados, grupos,
/// borrados pendientes, el día y la sesión. Lo vigila `TaskilloApp`. El cierre
/// de sesión, además, lo publica `SessionController` antes de vaciar la base.
final todayPublishingProvider = Provider<void>((ref) {
  // Sin widget (Windows) no se escucha nada ni se crea ningún temporizador.
  if (identical(ref.watch(todaySurfaceProvider), TodaySurface.noop)) return;
  final publicador = ref.watch(todayPublisherProvider);
  final db = ref.watch(appDatabaseProvider);

  Timer? espera;
  void pedir() {
    espera?.cancel();
    espera = Timer(kTodayDebounce, () => unawaited(publicador.publish()));
  }

  final cambios = db
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          db.tasks,
          db.taskExceptions,
          db.taskCompletions,
          db.taskGroups,
        ]),
      )
      .listen((_) => pedir());
  ref.onDispose(() {
    espera?.cancel();
    unawaited(cambios.cancel());
  });
  ref.listen(currentDayProvider, (_, _) => pedir());
  ref.listen(pendingDeletionsProvider, (_, _) => pedir());
  // La sesión publica al momento: también la zona horaria viaja en ella.
  ref.listen(sessionProvider, (_, sesion) {
    if (sesion is SessionLoading) return;
    espera?.cancel();
    unawaited(publicador.publish());
  }, fireImmediately: true);
});
