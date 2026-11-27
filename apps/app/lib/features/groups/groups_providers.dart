import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../sync/outbox.dart';
import 'groups_repository.dart';

/// Aviso al motor de sincronización tras una escritura local. Por defecto no
/// hace nada: el motor (T012) lo sustituye con un `override`.
final onLocalChangeProvider = Provider<void Function()>((ref) => () {});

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
