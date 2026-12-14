// Encola desde Dart la sincronización en segundo plano (research R8 de la spec
// 006). Kotlin encola la misma tarea, con el mismo nombre, al recibir un aviso.
import 'package:workmanager/workmanager.dart';

/// Nombre único de la sincronización (`APPEND_OR_REPLACE`, red conectada).
const kSyncUniqueName = 'taskillo.sync';

/// Un ciclo de sincronización, reconciliar alarmas y publicar.
const kSyncTask = 'taskillo.sync.task';

abstract interface class SyncQueue {
  /// Pide un ciclo para ahora o para cuando haya red.
  Future<void> enqueue();
}

/// Plataformas sin segundo plano.
class NoopSyncQueue implements SyncQueue {
  const NoopSyncQueue();

  @override
  Future<void> enqueue() async {}
}

/// Android: `workmanager`.
class WorkmanagerSyncQueue implements SyncQueue {
  const WorkmanagerSyncQueue([this._workmanager]);

  final Workmanager? _workmanager;

  @override
  Future<void> enqueue() => (_workmanager ?? Workmanager()).registerOneOffTask(
    kSyncUniqueName,
    kSyncTask,
    constraints: Constraints(networkType: NetworkType.connected),
    // En el plugin, `append` es el `APPEND_OR_REPLACE` de Android: lo que llega
    // mientras corre un ciclo encola otro detrás.
    existingWorkPolicy: ExistingWorkPolicy.append,
    // Sin `expedited`: por debajo de Android 12 WorkManager exige al worker
    // `getForegroundInfoAsync`, que el plugin no implementa, y la tarea fallaría.
  );
}
