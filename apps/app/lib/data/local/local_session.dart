import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';

/// Versión del esquema de sincronización de la app. Sube cuando cambia el
/// contrato (tabla nueva, campos nuevos): las filas sin cambios pendientes se
/// descargan de nuevo.
const int kSyncSchemaVersion = 1;

/// Ciclo de vida de la base local (data-model.md, "Ciclo de vida de la base
/// local").
class LocalSession {
  LocalSession(this._db, {this.schemaVersion = kSyncSchemaVersion});

  final AppDatabase _db;
  final int schemaVersion;

  /// Al iniciar o restaurar sesión: otro dueño borra todo; otra versión del
  /// esquema borra las filas sin cambios pendientes y vuelve el cursor a 0.
  Future<void> ensureOwner(String userId) => _db.transaction(() async {
    final estado = await (_db.select(
      _db.syncState,
    )..where((s) => s.id.equals(1))).getSingleOrNull();

    if (estado == null || estado.ownerUserId != userId) {
      await _borrarTodo();
      await _db
          .into(_db.syncState)
          .insert(
            SyncStateCompanion.insert(
              id: const Value(1),
              ownerUserId: Value(userId),
              schemaVersion: schemaVersion,
            ),
          );
      return;
    }

    if (estado.schemaVersion != schemaVersion) {
      // customUpdate (y no customStatement) avisa a los watch() de las filas
      // borradas.
      await _db.customUpdate(
        'DELETE FROM task_groups WHERE NOT EXISTS ('
        "SELECT 1 FROM sync_outbox o WHERE o.entity = 'taskGroup' "
        'AND o.row_id = task_groups.id)',
        updates: {_db.taskGroups},
        updateKind: UpdateKind.delete,
      );
      await (_db.update(_db.syncState)..where((s) => s.id.equals(1))).write(
        SyncStateCompanion(
          cursor: const Value(0),
          schemaVersion: Value(schemaVersion),
        ),
      );
    }
  });

  /// Al cerrar sesión: borra las tres tablas.
  Future<void> wipeAll() => _db.transaction(_borrarTodo);

  Future<void> _borrarTodo() async {
    await _db.delete(_db.taskGroups).go();
    await _db.delete(_db.syncOutbox).go();
    await _db.delete(_db.syncState).go();
  }
}

final localSessionProvider = Provider<LocalSession>(
  (ref) => LocalSession(ref.watch(appDatabaseProvider)),
);
