// Historial de completados (spec 009, T018; research R9; FR-003, FR-004): del más reciente al más
// antiguo, desde la base local (sin red), de 50 en 50. Un completado cuya tarea ya no está en la
// base es de una "Tarea borrada" y no tiene acciones.
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/data/local/database.dart';

import 'completion_marks.dart';

/// Tamaño de cada página del historial.
const kHistoryPage = 50;

/// Un completado del historial.
class HistoryEntry {
  const HistoryEntry({
    required this.completion,
    required this.task,
    required this.pendingPhoto,
  });

  final LocalTaskCompletion completion;

  /// `null` si la tarea ya no está en la base ("Tarea borrada").
  final LocalTask? task;

  /// Tiene una foto pendiente de subir.
  final bool pendingPhoto;

  bool get hasPhoto => completion.hasPhoto || pendingPhoto;
}

/// Página del historial: las filas y si hay más.
typedef HistoryPage = ({List<HistoryEntry> entries, bool hasMore});

/// Cuántos completados se enseñan (50, 100, …).
final historyLimitProvider = NotifierProvider.autoDispose<HistoryLimit, int>(
  HistoryLimit.new,
);

class HistoryLimit extends Notifier<int> {
  @override
  int build() => kHistoryPage;

  void more() => state = state + kHistoryPage;
}

final historyProvider = StreamProvider.autoDispose<HistoryPage>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final limite = ref.watch(historyLimitProvider);
  final fotos = ref.watch(pendingPhotoIdsProvider).value ?? const <String>{};
  final c = db.taskCompletions;
  final q =
      db.select(c).join([
          leftOuterJoin(db.tasks, db.tasks.id.equalsExp(c.taskId)),
        ])
        ..orderBy([OrderingTerm.desc(c.completedAt), OrderingTerm.desc(c.id)])
        ..limit(limite + 1);
  return q.watch().map((filas) {
    final entradas = [
      for (final f in filas.take(limite))
        HistoryEntry(
          completion: f.readTable(c),
          task: f.readTableOrNull(db.tasks),
          pendingPhoto: fotos.contains(f.readTable(c).id),
        ),
    ];
    return (entries: entradas, hasMore: filas.length > limite);
  });
});

/// Un completado por su id, con su tarea, para la hoja del completado.
final historyEntryProvider = StreamProvider.autoDispose
    .family<HistoryEntry?, String>((ref, id) {
      final db = ref.watch(appDatabaseProvider);
      final fotos =
          ref.watch(pendingPhotoIdsProvider).value ?? const <String>{};
      final c = db.taskCompletions;
      final q = db.select(c).join([
        leftOuterJoin(db.tasks, db.tasks.id.equalsExp(c.taskId)),
      ])..where(c.id.equals(id));
      return q.watchSingleOrNull().map(
        (f) => f == null
            ? null
            : HistoryEntry(
                completion: f.readTable(c),
                task: f.readTableOrNull(db.tasks),
                pendingPhoto: fotos.contains(id),
              ),
      );
    });
