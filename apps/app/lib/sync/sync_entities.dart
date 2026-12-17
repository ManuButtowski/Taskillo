import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/generated/models/push_change.dart';
import '../data/generated/models/push_result.dart';
import '../data/generated/models/pull_response.dart';
import '../data/generated/models/sync_entity.dart';
import '../data/generated/models/sync_op.dart';
import '../data/generated/models/task_completion_input.dart';
import '../data/generated/models/task_completion_row.dart';
import '../data/generated/models/task_exception_input.dart';
import '../data/generated/models/task_exception_row.dart';
import '../data/generated/models/task_group_input.dart';
import '../data/generated/models/task_group_row.dart';
import '../data/generated/models/task_input.dart';
import '../data/generated/models/task_row.dart';
import '../data/local/database.dart';
import '../domain/clock_time.dart';

/// Adaptador de una entidad sincronizable para el motor (research.md R9 y
/// data-model.md, "Aplicar filas del servidor"). El motor es genérico: solo
/// conoce las entidades por su adaptador ([defaultSyncAdapters]).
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
  ///
  /// Una fila con una `HH:MM` mal formada se descarta con un aviso a [log]
  /// (solo la entidad: ni id ni contenido) y no aborta la página: el cursor
  /// avanza y el resto de filas se aplica.
  Future<void> applyPullPage(
    AppDatabase db,
    PullResponse page,
    Set<String> pendingIds, {
    void Function(String message)? log,
  }) async {
    for (final row in pageRows(page)) {
      final id = idOf(row);
      if (pendingIds.contains(id)) continue;
      try {
        await _apply(db, id, row);
      } on FormatException {
        log?.call('sync: fila de ${entity.value} descartada (hora no válida)');
      }
    }
  }

  /// Aplica la fila de un resultado del `push`. El motor ya comprobó que la
  /// fila no tiene otras entradas en la cola.
  Future<void> applyPushResult(
    AppDatabase db,
    String rowId,
    PushResult result,
  ) => _apply(db, rowId, resultRow(result));

  /// Condición para [deleteAllNotPending]: la fila [id] no tiene entradas de
  /// esta entidad en la cola.
  Expression<bool> withoutPending(AppDatabase db, Expression<String> id) =>
      notExistsQuery(
        db.selectOnly(db.syncOutbox)
          ..addColumns([db.syncOutbox.seq])
          ..where(
            db.syncOutbox.entity.equals(entity.value) &
                db.syncOutbox.rowId.equalsExp(id),
          ),
      );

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
          isVisibleInWidget: Value(row.isVisibleInWidget),
          // Spec 008: la privacidad solo la escribe el servidor (pull o PATCH
          // /groups/{id}/privacy); el push del grupo no la lleva.
          isVisibleToFriends: Value(row.isVisibleToFriends),
          privateScheduleMode: Value(row.privateScheduleMode.toJson()),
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
      (db.delete(db.taskGroups)..where((g) => withoutPending(db, g.id))).go();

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

/// Adaptador de las tareas (`task`). Tipos locales de data-model.md: horas
/// `HH:MM` → minutos del día, `recurrenceDays` → JSON, `updatedAt` → ms UTC.
class TaskAdapter extends SyncEntityAdapter<TaskRow> {
  const TaskAdapter();

  @override
  SyncEntity get entity => SyncEntity.task;

  @override
  List<TaskRow> pageRows(PullResponse page) =>
      page.tasks.whereType<TaskRow>().toList();

  @override
  TaskRow? resultRow(PushResult result) => result.task;

  @override
  String idOf(TaskRow row) => row.id;

  @override
  bool isDeleted(TaskRow row) => row.deletedAt != null;

  @override
  Future<void> upsertLocal(AppDatabase db, TaskRow row) => db
      .into(db.tasks)
      .insertOnConflictUpdate(
        TasksCompanion.insert(
          id: row.id,
          groupId: Value(row.groupId),
          title: row.title,
          notes: Value(row.notes),
          scheduledDate: Value(row.scheduledDate),
          startTime: Value(_minutes(row.startTime)),
          durationMinutes: Value(row.durationMinutes),
          alarmOffsetMinutes: Value(row.alarmOffsetMinutes),
          alarmTime: Value(_minutes(row.alarmTime)),
          recurrenceType: Value(row.recurrenceType?.value),
          recurrenceDays: Value(
            row.recurrenceDays == null ? null : jsonEncode(row.recurrenceDays),
          ),
          recurrenceStartDate: Value(row.recurrenceStartDate),
          recurrenceEndDate: Value(row.recurrenceEndDate),
          version: Value(row.version),
          serverSeq: Value(row.serverSeq),
          updatedAt: Value(row.updatedAt.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteLocal(AppDatabase db, String id) =>
      (db.delete(db.tasks)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> deleteAllNotPending(AppDatabase db) =>
      (db.delete(db.tasks)..where((t) => withoutPending(db, t.id))).go();

  @override
  PushChange buildChange(SyncOutboxData entry) {
    final op = SyncOp.fromJson(entry.op);
    return PushChange(
      changeId: entry.changeId,
      entity: entity,
      op: op,
      id: entry.rowId,
      baseVersion: entry.baseVersion,
      task: op == SyncOp.upsert ? TaskInput.fromJson(_payload(entry)) : null,
    );
  }
}

/// Adaptador de las excepciones (`taskException`): `newStartTime` `HH:MM` →
/// minutos del día.
class TaskExceptionAdapter extends SyncEntityAdapter<TaskExceptionRow> {
  const TaskExceptionAdapter();

  @override
  SyncEntity get entity => SyncEntity.taskException;

  @override
  List<TaskExceptionRow> pageRows(PullResponse page) =>
      page.taskExceptions.whereType<TaskExceptionRow>().toList();

  @override
  TaskExceptionRow? resultRow(PushResult result) => result.taskException;

  @override
  String idOf(TaskExceptionRow row) => row.id;

  @override
  bool isDeleted(TaskExceptionRow row) => row.deletedAt != null;

  @override
  Future<void> upsertLocal(AppDatabase db, TaskExceptionRow row) => db
      .into(db.taskExceptions)
      .insertOnConflictUpdate(
        TaskExceptionsCompanion.insert(
          id: row.id,
          taskId: row.taskId,
          occurrenceDate: row.occurrenceDate,
          kind: row.kind.value,
          newDate: Value(row.newDate),
          newStartTime: Value(_minutes(row.newStartTime)),
          newDurationMinutes: Value(row.newDurationMinutes),
          version: Value(row.version),
          serverSeq: Value(row.serverSeq),
          updatedAt: Value(row.updatedAt.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteLocal(AppDatabase db, String id) =>
      (db.delete(db.taskExceptions)..where((e) => e.id.equals(id))).go();

  @override
  Future<void> deleteAllNotPending(AppDatabase db) => (db.delete(
    db.taskExceptions,
  )..where((e) => withoutPending(db, e.id))).go();

  @override
  PushChange buildChange(SyncOutboxData entry) {
    final op = SyncOp.fromJson(entry.op);
    return PushChange(
      changeId: entry.changeId,
      entity: entity,
      op: op,
      id: entry.rowId,
      baseVersion: entry.baseVersion,
      taskException: op == SyncOp.upsert
          ? TaskExceptionInput.fromJson(_payload(entry))
          : null,
    );
  }
}

/// Adaptador de los completados (`taskCompletion`): `completedAt` → ms UTC; la
/// copa y el día de copas del servidor sustituyen a los provisionales.
class TaskCompletionAdapter extends SyncEntityAdapter<TaskCompletionRow> {
  const TaskCompletionAdapter();

  @override
  SyncEntity get entity => SyncEntity.taskCompletion;

  @override
  List<TaskCompletionRow> pageRows(PullResponse page) =>
      page.taskCompletions.whereType<TaskCompletionRow>().toList();

  @override
  TaskCompletionRow? resultRow(PushResult result) => result.taskCompletion;

  @override
  String idOf(TaskCompletionRow row) => row.id;

  @override
  bool isDeleted(TaskCompletionRow row) => row.deletedAt != null;

  @override
  Future<void> upsertLocal(AppDatabase db, TaskCompletionRow row) => db
      .into(db.taskCompletions)
      .insertOnConflictUpdate(
        TaskCompletionsCompanion.insert(
          id: row.id,
          taskId: row.taskId,
          occurrenceDate: row.occurrenceDate,
          completedAt: row.completedAt.millisecondsSinceEpoch,
          pointsAwarded: Value(row.pointsAwarded),
          cupDate: Value(row.cupDate),
          // Parte social (spec 009): la del servidor manda y apaga la
          // intención de publicar local.
          comment: Value(row.comment),
          publishedAt: Value(row.publishedAt?.millisecondsSinceEpoch),
          postId: Value(row.postId),
          hasPhoto: Value(row.hasPhoto),
          publishPending: const Value(false),
          version: Value(row.version),
          serverSeq: Value(row.serverSeq),
          updatedAt: Value(row.updatedAt.millisecondsSinceEpoch),
        ),
      );

  @override
  Future<void> deleteLocal(AppDatabase db, String id) =>
      (db.delete(db.taskCompletions)..where((c) => c.id.equals(id))).go();

  @override
  Future<void> deleteAllNotPending(AppDatabase db) => (db.delete(
    db.taskCompletions,
  )..where((c) => withoutPending(db, c.id))).go();

  @override
  PushChange buildChange(SyncOutboxData entry) {
    final op = SyncOp.fromJson(entry.op);
    return PushChange(
      changeId: entry.changeId,
      entity: entity,
      op: op,
      id: entry.rowId,
      baseVersion: entry.baseVersion,
      taskCompletion: op == SyncOp.upsert
          ? TaskCompletionInput.fromJson(_payload(entry))
          : null,
    );
  }
}

int? _minutes(String? hhmm) => hhmm == null ? null : parseClockTime(hhmm);

Map<String, Object?> _payload(SyncOutboxData entry) =>
    jsonDecode(entry.payload!) as Map<String, Object?>;

/// Registro de adaptadores del motor. El orden es el de aplicación de cada
/// página del `pull` (no hay claves foráneas locales).
const List<SyncEntityAdapter> defaultSyncAdapters = [
  TaskGroupAdapter(),
  TaskAdapter(),
  TaskExceptionAdapter(),
  TaskCompletionAdapter(),
];
