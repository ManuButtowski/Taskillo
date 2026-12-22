import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../alarms/alarm_providers.dart';
import 'database.dart';

/// Versión del esquema de sincronización de la app. Sube cuando cambia el
/// contrato (tabla nueva, campos nuevos): las filas sin cambios pendientes se
/// descargan de nuevo. 4: copa y día de copas del completado (spec 007). 5:
/// privacidad del grupo para los amigos (spec 008). 6: parte social del
/// completado (spec 009).
const int kSyncSchemaVersion = 6;

/// Ciclo de vida de la base local (data-model.md, "Ciclo de vida de la base
/// local").
class LocalSession {
  LocalSession(
    this._db, {
    this.schemaVersion = kSyncSchemaVersion,
    this.cancelAlarms,
  });

  final AppDatabase _db;
  final int schemaVersion;

  /// Cancela todas las notificaciones y vacía las alarmas programadas (T019,
  /// research R9 punto 6). Se llama **antes** de borrar la base, para que, si
  /// falla, el borrado no se haga y se pueda reintentar: no deben sonar tareas de
  /// otra cuenta.
  final Future<void> Function()? cancelAlarms;

  static const _uuid = Uuid();

  /// Al iniciar o restaurar sesión: otro dueño borra todo; otra versión del
  /// esquema borra las filas sin cambios pendientes y vuelve el cursor a 0.
  /// Cada borrado deja una generación nueva (`sync_state.generation`), con la
  /// que el motor descarta lo que llegue de un ciclo anterior.
  Future<void> ensureOwner(String userId) async {
    final cancelar = cancelAlarms;
    if (cancelar != null) {
      final actual = await (_db.select(
        _db.syncState,
      )..where((s) => s.id.equals(1))).getSingleOrNull();
      if (actual == null || actual.ownerUserId != userId) await cancelar();
    }
    await _asegurarDueno(userId);
  }

  Future<void> _asegurarDueno(String userId) => _db.transaction(() async {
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
              generation: Value(_nuevaGeneracion()),
            ),
          );
      return;
    }

    if (estado.schemaVersion != schemaVersion) {
      // customUpdate (y no customStatement) avisa a los watch() de las filas
      // borradas. Las alarmas programadas no se tocan: el servicio de alarmas
      // reconcilia en la siguiente pasada.
      for (final (tabla, entidad) in <(TableInfo, String)>[
        (_db.taskGroups, 'taskGroup'),
        (_db.tasks, 'task'),
        (_db.taskExceptions, 'taskException'),
        (_db.taskCompletions, 'taskCompletion'),
      ]) {
        await _db.customUpdate(
          'DELETE FROM ${tabla.actualTableName} WHERE NOT EXISTS ('
          "SELECT 1 FROM sync_outbox o WHERE o.entity = '$entidad' "
          'AND o.row_id = ${tabla.actualTableName}.id)',
          updates: {tabla},
          updateKind: UpdateKind.delete,
        );
      }
      await (_db.update(_db.syncState)..where((s) => s.id.equals(1))).write(
        SyncStateCompanion(
          cursor: const Value(0),
          schemaVersion: Value(schemaVersion),
          generation: Value(_nuevaGeneracion()),
        ),
      );
      return;
    }

    if (estado.generation == null) {
      // Base migrada de la versión 1 del esquema drift.
      await (_db.update(_db.syncState)..where((s) => s.id.equals(1))).write(
        SyncStateCompanion(generation: Value(_nuevaGeneracion())),
      );
    }
  });

  /// Al cerrar sesión: vacía todas las tablas (también la generación).
  Future<void> wipeAll() async {
    await cancelAlarms?.call();
    await _db.transaction(_borrarTodo);
  }

  Future<void> _borrarTodo() async {
    await _db.delete(_db.taskGroups).go();
    await _db.delete(_db.tasks).go();
    await _db.delete(_db.taskExceptions).go();
    await _db.delete(_db.taskCompletions).go();
    await _db.delete(_db.scheduledAlarms).go();
    await _db.delete(_db.syncOutbox).go();
    await _db.delete(_db.syncState).go();
    await _db.delete(_db.pendingPhotos).go();
  }

  /// Aleatoria (UUID v4): no se repite entre borrados aunque el reloj cambie.
  static String _nuevaGeneracion() => _uuid.v4();
}

final localSessionProvider = Provider<LocalSession>(
  (ref) => LocalSession(
    ref.watch(appDatabaseProvider),
    cancelAlarms: () => ref.read(alarmServiceProvider).cancelAll(),
  ),
);
