import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../sync/outbox.dart';
import '../../sync/sync_scheduler.dart';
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
