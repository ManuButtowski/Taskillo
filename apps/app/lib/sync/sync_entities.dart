import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/generated/models/push_change.dart';
import '../data/generated/models/push_result.dart';
import '../data/generated/models/pull_response.dart';
import '../data/generated/models/sync_entity.dart';
import '../data/generated/models/sync_op.dart';
import '../data/generated/models/task_group_input.dart';
import '../data/generated/models/task_group_row.dart';
import '../data/local/database.dart';

/// Adaptador de una entidad sincronizable para el motor (research.md R9 y
/// data-model.md, "Aplicar filas del servidor"). El motor es genérico: solo
/// conoce las entidades por su adaptador. La 003 añade los suyos al registro.
///
/// Todos los métodos se llaman **dentro** de una transacción del motor.
abstract class SyncEntityAdapter<R extends Object> {
  const SyncEntityAdapter();

  SyncEntity get entity;

  /// Filas de esta entidad en una página del `pull`.
  List<R> pageRows(PullResponse page);

  /// Fila final de un resultado del `push` (null = no existe en el servidor).
  R? resultRow(PushResult result);

  String idOf(R row);

  bool isDeleted(R row);

  /// Inserta o sustituye la fila local con los valores del servidor.
  Future<void> upsertLocal(AppDatabase db, R row);

  Future<void> deleteLocal(AppDatabase db, String id);

  /// Borra las filas locales que no tienen entradas en la cola (`410`).
  /// Usa la API de drift para que los `watch()` abiertos se refresquen.
  Future<void> deleteAllNotPending(AppDatabase db);

  /// Cambio del `push` para una entrada de la cola.
  PushChange buildChange(SyncOutboxData entry);

  /// Aplica las filas de la página salvo las de [pendingIds] (filas con
  /// entradas en la cola: el cambio local llegará después y ganará).
  Future<void> applyPullPage(
    AppDatabase db,
    PullResponse page,
    Set<String> pendingIds,
  ) async {
    for (final row in pageRows(page)) {
      final id = idOf(row);
      if (pendingIds.contains(id)) continue;
      await _apply(db, id, row);
    }
  }

  /// Aplica la fila de un resultado del `push`. El motor ya comprobó que la
  /// fila no tiene otras entradas en la cola.
  Future<void> applyPushResult(
    AppDatabase db,
    String rowId,
    PushResult result,
  ) => _apply(db, rowId, resultRow(result));

  Future<void> _apply(AppDatabase db, String id, R? row) =>
      row == null || isDeleted(row)
      ? deleteLocal(db, id)
      : upsertLocal(db, row);
}

/// Adaptador de los grupos (`taskGroup`).
class TaskGroupAdapter extends SyncEntityAdapter<TaskGroupRow> {
  const TaskGroupAdapter();

  @override
  SyncEntity get entity => SyncEntity.taskGroup;

  @override
  List<TaskGroupRow> pageRows(PullResponse page) =>
      page.taskGroups.whereType<TaskGroupRow>().toList();

  @override
  TaskGroupRow? resultRow(PushResult result) => result.taskGroup;

  @override
  String idOf(TaskGroupRow row) => row.id;

  @override
  bool isDeleted(TaskGroupRow row) => row.deletedAt != null;

  @override
  Future<void> upsertLocal(AppDatabase db, TaskGroupRow row) => db
      .into(db.taskGroups)
      .insertOnConflictUpdate(
        TaskGroupsCompanion.insert(
          id: row.id,
          name: row.name,
          colorHex: row.colorHex,
          icon: Value(row.icon),
          sortOrder: row.sortOrder,
          version: Value(row.version),
          serverSeq: Value(row.serverSeq),
          updatedAt: Value(row.updatedAt.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteLocal(AppDatabase db, String id) =>
      (db.delete(db.taskGroups)..where((g) => g.id.equals(id))).go();

  @override
  Future<void> deleteAllNotPending(AppDatabase db) =>
      (db.delete(db.taskGroups)..where(
            (g) => notExistsQuery(
              db.selectOnly(db.syncOutbox)
                ..addColumns([db.syncOutbox.seq])
                ..where(
                  db.syncOutbox.entity.equals(entity.value) &
                      db.syncOutbox.rowId.equalsExp(g.id),
                ),
            ),
          ))
          .go();

  @override
  PushChange buildChange(SyncOutboxData entry) {
    final op = SyncOp.fromJson(entry.op);
    return PushChange(
      changeId: entry.changeId,
      entity: entity,
      op: op,
      id: entry.rowId,
      baseVersion: entry.baseVersion,
      taskGroup: op == SyncOp.upsert
          ? TaskGroupInput.fromJson(
              jsonDecode(entry.payload!) as Map<String, Object?>,
            )
          : null,
    );
  }
}

/// Registro de adaptadores del motor.
const List<SyncEntityAdapter> defaultSyncAdapters = [TaskGroupAdapter()];
