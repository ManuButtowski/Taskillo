import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../schedule/day_layout.dart';
import 'tasks_repository.dart';

/// Títulos de las tareas con las que se solaparía una tarea que el [day], a la
/// hora [start] (minutos desde las 00:00) y con [duration] minutos (FR-009 de la
/// 003, research R8).
///
/// Solo cuenta con fecha, hora y duración; las marcas (sin duración), la tarea
/// [excludeTaskId] (la que se edita) y las de [hiddenTaskIds] (borrado
/// pendiente con "Deshacer") no cuentan. Si la tarea cruza la medianoche, se
/// compara también su cola con lo que empieza el día siguiente. Es
/// informativo: un fallo al consultar devuelve la lista vacía y nunca impide
/// guardar.
///
/// Una repetición se compara por su primera fecha: quien llama pasa esa fecha
/// en [day].
Future<List<String>> overlappingTitles(
  TasksRepository repo, {
  required LocalDate? day,
  required int? start,
  required int? duration,
  Set<String> hiddenTaskIds = const {},
  String? excludeTaskId,
}) async {
  if (day == null || start == null || duration == null) return const [];
  try {
    final titulos = <String, String>{};
    Future<void> comparar(LocalDate d, int desde, int largo) async {
      final delDia = await repo
          .watchOccurrences(DateRange(d, d), mode: RangeMode.touches)
          .first;
      final porTramo = <DaySlice, String>{};
      final ids = <DaySlice, String>{};
      for (final o in delDia) {
        if (o.task.id == excludeTaskId || hiddenTaskIds.contains(o.task.id)) {
          continue;
        }
        final tramo = sliceForDay(o.occurrence, d);
        if (tramo == null) continue;
        porTramo[tramo] = o.task.title;
        ids[tramo] = o.task.id;
      }
      for (final s in overlapsWith(porTramo.keys.toList(), desde, largo)) {
        titulos[ids[s]!] = porTramo[s]!;
      }
    }

    await comparar(day, start, duration);
    final pasaDeMedianoche = start + duration - 1440;
    if (pasaDeMedianoche > 0) {
      await comparar(day.addDays(1), 0, pasaDeMedianoche);
    }
    return titulos.values.toList();
  } on Exception {
    return const [];
  }
}

/// "Se solapa con «A»", "«A» y «B»" o "«A», «B» y «C»".
String overlapText(List<String> titulos) {
  final q = [for (final t in titulos) '«$t»'];
  if (q.length == 1) return 'Se solapa con ${q.single}';
  return 'Se solapa con ${q.take(q.length - 1).join(', ')} y ${q.last}';
}
