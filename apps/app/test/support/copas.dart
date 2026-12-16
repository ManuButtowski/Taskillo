// Completados de prueba para las estadísticas (spec 007): filas de `task_completions` con copa
// confirmada o provisional, directamente en la base local en memoria.
import 'package:drift/drift.dart' show Value;
import 'package:taskillo/data/local/database.dart';

var _n = 0;

/// Un completado del día [dia] ("2026-12-15") de la tarea [taskId] (una
/// inventada si no se da): con [copas] copas confirmadas, o provisional
/// (`points_awarded` nulo) si [confirmado] es falso. Varias llamadas el mismo
/// día suman completados distintos.
Future<void> sembrarCompletado(
  AppDatabase db,
  String dia, {
  String? taskId,
  bool confirmado = true,
  int copas = 1,
}) {
  _n++;
  return db
      .into(db.taskCompletions)
      .insert(
        TaskCompletionsCompanion.insert(
          id: 'sembrado-$_n',
          taskId: taskId ?? 'tarea-sembrada-$_n',
          occurrenceDate: dia,
          completedAt: DateTime.utc(
            int.parse(dia.substring(0, 4)),
            int.parse(dia.substring(5, 7)),
            int.parse(dia.substring(8, 10)),
            9,
          ).millisecondsSinceEpoch,
          pointsAwarded: Value(confirmado ? copas : null),
          cupDate: Value(dia),
        ),
      );
}
