import '../data/generated/models/push_change.dart';
import '../data/generated/models/push_result.dart';
import '../data/generated/models/pull_response.dart';
import '../data/generated/models/sync_entity.dart';
import '../data/generated/models/task_group_row.dart';
import '../data/local/database.dart';

/// Adaptador de una entidad sincronizable para el motor (research.md R9 y
/// data-model.md, "Aplicar filas del servidor").
abstract class SyncEntityAdapter<R extends Object> {
  const SyncEntityAdapter();

  SyncEntity get entity;

  List<R> pageRows(PullResponse page);
  R? resultRow(PushResult result);
  String idOf(R row);
  bool isDeleted(R row);
  Future<void> upsertLocal(AppDatabase db, R row);
  Future<void> deleteLocal(AppDatabase db, String id);
  Future<void> deleteAllNotPending(AppDatabase db);
  PushChange buildChange(SyncOutboxData entry);

  Future<void> applyPullPage(
    AppDatabase db,
    PullResponse page,
    Set<String> pendingIds,
  ) => throw UnimplementedError();

  Future<void> applyPushResult(
    AppDatabase db,
    String rowId,
    PushResult result,
  ) => throw UnimplementedError();
}

class TaskGroupAdapter extends SyncEntityAdapter<TaskGroupRow> {
  const TaskGroupAdapter();

  @override
  SyncEntity get entity => SyncEntity.taskGroup;

  @override
  List<TaskGroupRow> pageRows(PullResponse page) => throw UnimplementedError();
  @override
  TaskGroupRow? resultRow(PushResult result) => throw UnimplementedError();
  @override
  String idOf(TaskGroupRow row) => throw UnimplementedError();
  @override
  bool isDeleted(TaskGroupRow row) => throw UnimplementedError();
  @override
  Future<void> upsertLocal(AppDatabase db, TaskGroupRow row) =>
      throw UnimplementedError();
  @override
  Future<void> deleteLocal(AppDatabase db, String id) =>
      throw UnimplementedError();
  @override
  Future<void> deleteAllNotPending(AppDatabase db) =>
      throw UnimplementedError();
  @override
  PushChange buildChange(SyncOutboxData entry) => throw UnimplementedError();
}

/// Registro de adaptadores (la 003 añade los suyos).
const List<SyncEntityAdapter> defaultSyncAdapters = [TaskGroupAdapter()];
