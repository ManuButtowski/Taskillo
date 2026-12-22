// Apoyo de los tests del completado social (spec 009, T015): base local con dueño, una tarea y un
// completado ya confirmado por el servidor, y las filas que devuelve la API.
import 'package:drift/drift.dart';
import 'package:taskillo/data/local/database.dart';

const tareaId = '0193a0a0-0000-7000-8000-00000000000a';
const completadoId = '0193a0a0-0000-7000-8000-00000000000c';

/// Base con dueño [owner] y generación [generation], la tarea «Correr» y el
/// completado [completadoId] en [version] (null = aún no subido).
Future<void> sembrar(
  AppDatabase db, {
  String owner = 'u1',
  String generation = 'g1',
  int? version = 1,
}) async {
  await db
      .into(db.syncState)
      .insert(
        SyncStateCompanion.insert(
          id: const Value(1),
          ownerUserId: Value(owner),
          schemaVersion: 6,
          generation: Value(generation),
        ),
      );
  await db
      .into(db.tasks)
      .insert(TasksCompanion.insert(id: tareaId, title: 'Correr'));
  await db
      .into(db.taskCompletions)
      .insert(
        TaskCompletionsCompanion.insert(
          id: completadoId,
          taskId: tareaId,
          occurrenceDate: '2026-12-17',
          completedAt: DateTime.utc(2026, 12, 17, 7).millisecondsSinceEpoch,
          version: Value(version),
        ),
      );
}

Future<LocalTaskCompletion> completado(AppDatabase db) => (db.select(
  db.taskCompletions,
)..where((c) => c.id.equals(completadoId))).getSingle();

/// Fila del servidor para el completado.
Map<String, Object?> filaServidor({
  int version = 2,
  String? comment,
  String? publishedAt,
  String? postId,
  bool hasPhoto = false,
}) => {
  'id': completadoId,
  'taskId': tareaId,
  'occurrenceDate': '2026-12-17',
  'completedAt': '2026-12-17T07:00:00.000Z',
  'pointsAwarded': 1,
  'cupDate': '2026-12-17',
  'comment': comment,
  'publishedAt': publishedAt,
  'postId': postId,
  'hasPhoto': hasPhoto,
  'createdAt': '2026-12-17T07:00:00.000Z',
  'updatedAt': '2026-12-17T08:00:00.000Z',
  'deletedAt': null,
  'version': version,
  'serverSeq': 50 + version,
};
