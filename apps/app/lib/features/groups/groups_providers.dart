import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../sync/outbox.dart';
import '../../sync/sync_scheduler.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/tasks_providers.dart';
import 'groups_repository.dart';

/// Aviso al programador de sincronización tras una escritura local (agrupa
/// 300 ms y acaba en `requestSync`). Se lee al avisar, no al construir: así el
/// repositorio no arrastra el programador ni el motor hasta que hay un cambio.
/// Sin sesión (programador sin `start`) no hace nada.
final onLocalChangeProvider = Provider<void Function()>(
  (ref) =>
      () => ref.read(syncSchedulerProvider).notifyLocalChange(),
);

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(outboxProvider),
    onLocalChange: ref.watch(onLocalChangeProvider),
  ),
);

/// Grupos en orden, siempre desde la base local.
final groupsProvider = StreamProvider<List<LocalTaskGroup>>(
  (ref) => ref.watch(groupsRepositoryProvider).watchAll(),
);

final _taskGroupsProvider =
    StreamProvider<List<({String id, String? groupId})>>(
      (ref) => ref.watch(tasksRepositoryProvider).watchTaskGroups(),
    );

/// Número de tareas de cada grupo (clave `null`: "Sin grupo"), de solo lectura
/// (T026). Sin las tareas que se están borrando con "Deshacer".
final groupTaskCountsProvider = Provider<AsyncValue<Map<String?, int>>>((ref) {
  final ocultas = ref.watch(pendingDeletionsProvider.select((s) => s.tareas));
  return ref.watch(_taskGroupsProvider).whenData((filas) {
    final cuenta = <String?, int>{};
    for (final f in filas) {
      if (ocultas.contains(f.id)) continue;
      cuenta[f.groupId] = (cuenta[f.groupId] ?? 0) + 1;
    }
    return cuenta;
  });
});

/// "N tareas" de una fila de Grupos: "Sin tareas", "1 tarea", "3 tareas".
String textoDeTareas(int n) => switch (n) {
  0 => 'Sin tareas',
  1 => '1 tarea',
  _ => '$n tareas',
};

/// Qué muestra el editor de Grupos en ventana amplia (lámina 14): un grupo, uno
/// nuevo o, sin elegir, el primero de la lista. Estado, no ruta.
sealed class GroupSelection {
  const GroupSelection();
}

class EditingGroup extends GroupSelection {
  const EditingGroup(this.id);
  final String id;

  @override
  bool operator ==(Object other) => other is EditingGroup && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class NewGroup extends GroupSelection {
  const NewGroup();

  @override
  bool operator ==(Object other) => other is NewGroup;

  @override
  int get hashCode => 0;
}

final selectedGroupProvider = NotifierProvider<SelectedGroup, GroupSelection?>(
  SelectedGroup.new,
);

class SelectedGroup extends Notifier<GroupSelection?> {
  @override
  GroupSelection? build() => null;

  void select(GroupSelection? seleccion) => state = seleccion;
}
